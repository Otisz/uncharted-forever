local addonName, ns = ...

-- The only module that talks to Shortest Path.
local Expedition = {}
ns.Expedition = Expedition

local REQUIRED_FUNCTIONS = { "NavigateRoute", "Cancel", "Ended", "Guidance", "EstimateWalks", "Journey", "Subscribe" }
local FRAME_MS = 2 -- of planning in a frame, leaving room under 3 ms for the step that crosses it

-- nil while idle, else { zone, paused, plan, tour, unsent }. zone is absent until the player is outside an instance.
-- plan is the tour being planned: { job, cancel, journey, loading, lost }. job is the coroutine, absent until it can
-- begin; cancel ends its last walking search; journey.key names the journey under way when the player asked; loading
-- and lost say what it waits for. tour is the latest one for Shortest Path, unsent while it can't take it.
local expedition
local tell, changed = function() end, function() end

local function api()
	return ShortestPathForever and ShortestPathForever.API
end

-- "missing" or "outdated" when Shortest Path can't guide an expedition, else nil.
function Expedition.Problem()
	local shortestPath = api()
	if not shortestPath then
		return C_AddOns.IsAddOnLoaded("ShortestPathForever") and "outdated" or "missing"
	end
	for _, name in ipairs(REQUIRED_FUNCTIONS) do
		if type(shortestPath[name]) ~= "function" then
			return "outdated"
		end
	end
	if not ns.Tracker.IsSupported() then
		return "outdated"
	end
end

-- Calls back with what to tell the player: a key of ns.Text, and the zone's name where the text takes one.
function Expedition.OnNews(callback)
	tell = callback
end

function Expedition.IsRunning()
	return expedition ~= nil
end

function Expedition.IsPaused()
	return expedition ~= nil and expedition.paused == true
end

-- Why nothing can be planned or sent now, as a key of ns.Text, or nil. Shortest Path searches no walks and takes no
-- route in combat, and guides a dead player to their corpse.
local function blocked()
	return IsInInstance() and "waitingInstance"
		or InCombatLockdown() and "waitingCombat"
		or UnitIsDeadOrGhost("player") and "waitingAlive"
		or nil
end

-- What keeps the expedition from continuing for now, as a key of ns.Text, or nil.
local function waitingFor()
	local plan, block = expedition.plan, blocked()
	if block == "waitingInstance" or block and (plan or expedition.unsent) then
		return block
	elseif plan and plan.loading then
		return "waitingLoading"
	elseif plan and plan.lost then
		return "waitingPlace"
	end
end

-- What the player can be shown of the expedition, or nil without one: { zone, discovered, total, state }. state is a
-- key of ns.Text, absent while guiding. The first three are absent until the expedition has a zone.
function Expedition.Status()
	if not expedition then
		return nil
	end
	local status = { state = expedition.paused and "paused" or waitingFor() or expedition.plan and "planning" or nil }
	if expedition.zone then
		status.zone = C_Map.GetMapInfo(expedition.zone).name
		status.discovered, status.total = ns.Discovery.Progress(expedition.zone)
	end
	return status
end

local function journeysOff()
	local _, reason = api().Guidance()
	return reason == "disabled"
end

-- The zone the player stands in: a cave can have a map of its own inside the zone's.
local function currentZone()
	local here = C_Map.GetBestMapForUnit("player")
	local mapID = here
	while mapID and not ns.Zones[mapID] do
		local info = C_Map.GetMapInfo(mapID)
		mapID = info and info.parentMapID
	end
	return mapID, here
end

-- Shortest Path refuses routes in combat and where it can't place the player.
local function send()
	local stops = {}
	for i, area in ipairs(expedition.tour) do
		stops[i] = { map = expedition.zone, x = area.x, y = area.y, title = area.name, hold = true }
	end
	return api().NavigateRoute(addonName, stops) == true
end

-- The areas of a tour that are still undiscovered, in its order, and whether the zone is charted.
local function remaining(zoneID, areas)
	local undiscovered, left = {}, {}
	local found, charted = ns.Discovery.Undiscovered(zoneID)
	for _, area in ipairs(found) do
		undiscovered[area.key] = true
	end
	for _, area in ipairs(areas) do
		if undiscovered[area.key] then
			left[#left + 1] = area
		end
	end
	return left, charted
end

local function finish(charted)
	local zoneID = expedition.zone
	Expedition.Stop()
	tell(charted and "charted" or "nothing", C_Map.GetMapInfo(zoneID).name)
end

-- The player's place in fractions of a zone's map, beyond 0 to 1 when they are outside it, or nil without a place.
local function positionIn(zoneID)
	local position = C_Map.GetPlayerMapPosition(zoneID, "player")
	if position then
		local x, y = position:GetXY()
		return { x = x, y = y }
	end
	local here = C_Map.GetBestMapForUnit("player")
	position = here and C_Map.GetPlayerMapPosition(here, "player")
	if not position then
		return nil
	end
	local continent, spot = C_Map.GetWorldPosFromMapPos(here, position)
	local zoneContinent, topLeft = C_Map.GetWorldPosFromMapPos(zoneID, CreateVector2D(0, 0))
	local _, bottomRight = C_Map.GetWorldPosFromMapPos(zoneID, CreateVector2D(1, 1))
	if not (spot and topLeft and bottomRight) or continent ~= zoneContinent then
		return { x = 0.5, y = 0.5 } -- another continent has no direction to come from
	end
	local north, west = spot:GetXY()
	local top, left = topLeft:GetXY()
	local bottom, right = bottomRight:GetXY()
	return { x = (west - left) / (right - left), y = (north - top) / (bottom - top) }
end

-- Gives the expedition the zone the player stands in, or answers why not: a key of ns.Text and a zone's name.
local function adoptZone()
	local zoneID, here = currentZone()
	if not here then
		return "noPlace"
	end
	if not zoneID or #ns.Discovery.Undiscovered(zoneID) == 0 then
		return "nothing", C_Map.GetMapInfo(zoneID or here).name
	end
	if not positionIn(zoneID) then
		return "noPlace"
	end
	expedition.zone = zoneID
end

-- What tells the journey under way from another, or nil without one. The second answer is true while it can't be told.
-- An owner's journey stays the same one at its next stop, where its goal changes.
local function journeyKey()
	local journey, reason = api().Journey()
	local goal = journey and journey.goal
	return goal and (journey.owner or table.concat({ goal.map, goal.x, goal.y }, ":")), reason == "loading"
end

-- Runs in the plan's coroutine.
local function waitToLoad(plan)
	plan.loading = true
	coroutine.yield()
	plan.loading = false
end

local function currentJourney(plan)
	local key, loading = journeyKey()
	while loading do
		waitToLoad(plan)
		key, loading = journeyKey()
	end
	return key
end

-- The yards Shortest Path walks from the player to an area's stop, or false. Runs in the plan's coroutine.
local function measure(plan, start, area)
	local from, yards = "player", nil
	local function answer(costs)
		yards = costs[1]
	end
	while yards == nil do
		local targets = { { map = expedition.zone, x = area.x, y = area.y } }
		local cancel, refusal = api().EstimateWalks(addonName, from, targets, answer)
		plan.cancel = cancel
		if cancel then
			while yards == nil do
				coroutine.yield()
			end
		elseif refusal == "floor" and from == "player" then
			from = { map = expedition.zone, x = start.x, y = start.y }
		elseif refusal == "loading" then
			waitToLoad(plan)
		else
			return false
		end
	end
	return yards
end

local function interrupt(plan)
	if plan.cancel then
		plan.cancel()
	end
	plan.job, plan.cancel, plan.loading, plan.lost = nil, nil, nil, nil
end

local frame = CreateFrame("Frame")
frame:Hide()

-- Ends planning and forgets the tour, which leaves nothing for the frame to do.
local function dropTour()
	if expedition.plan then
		interrupt(expedition.plan)
	end
	expedition.plan, expedition.tour, expedition.unsent = nil, nil, nil
	frame:Hide()
end

local function pause()
	dropTour()
	expedition.paused = true
end

-- Shortest Path forgets how a journey ended when its owner sends another, so a reason here means guidance was lost.
local function noticeLoss()
	if expedition and expedition.tour and api().Ended(addonName) then
		pause()
	end
end

-- Calls back whenever Status may answer something else. Needs a Shortest Path without a Problem.
function Expedition.OnChange(callback)
	changed = callback
	api().Subscribe(function(changes)
		if changes.stop then
			noticeLoss()
			callback()
		end
	end)
end

local deadline
local function yieldWhenLate()
	if debugprofilestop() > deadline then
		coroutine.yield()
	end
end

-- False when the plan can't begin, which may have ended the expedition.
local function begin(plan)
	if not plan.journey then
		local key, loading = journeyKey()
		plan.loading = loading
		if loading then
			return false
		end
		plan.journey = { key = key }
	end
	if not expedition.zone then
		local problem, name = adoptZone()
		if problem and problem ~= "noPlace" then
			Expedition.Stop()
			tell(problem, name)
			return false
		end
	end
	local zoneID = expedition.zone
	local start = zoneID and positionIn(zoneID)
	plan.lost = not start
	if not start then
		return false
	end
	local areas, charted = ns.Discovery.Undiscovered(zoneID)
	if #areas == 0 then
		finish(charted)
		return false
	end
	plan.job = coroutine.create(function()
		local order = ns.Planner.Order(start, areas, ns.Zones[zoneID].size, ns.Walks[zoneID], function(area)
			return measure(plan, start, area)
		end, yieldWhenLate)
		local journey = currentJourney(plan)
		return order, journey ~= nil and journey ~= plan.journey.key
	end)
	return true
end

local function guide(order)
	local left, charted = remaining(expedition.zone, order)
	if #left == 0 then
		finish(charted)
		return
	end
	dropTour()
	expedition.tour = left
	if not send() then
		pause()
		tell(journeysOff() and "journeysOff" or "refused")
	end
end

local function continuePlan(plan)
	deadline = debugprofilestop() + FRAME_MS
	if not plan.job and not begin(plan) then
		return
	end
	local job = plan.job
	local ok, order, overtaken = coroutine.resume(job)
	if not ok then
		Expedition.Stop()
		error(order, 0)
	elseif coroutine.status(job) == "dead" then
		if overtaken then
			pause()
			tell("overtaken")
		else
			guide(order)
		end
		changed()
	end
end

local shownWait

-- Shown while there is a tour to plan or to send.
frame:SetScript("OnUpdate", function()
	noticeLoss()
	local plan = expedition.plan
	if blocked() then
		-- The player may be elsewhere afterwards, so the plan begins again.
		if plan then
			interrupt(plan)
		end
	elseif plan then
		continuePlan(plan)
	elseif expedition.unsent and send() then
		expedition.unsent = nil
		frame:Hide()
	end
	local wait = expedition and waitingFor()
	if wait ~= shownWait then
		shownWait = wait
		changed()
	end
end)

frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function()
	changed()
end)

local function startPlanning()
	expedition.paused, shownWait = nil, nil
	expedition.plan = {}
	-- Before any wait, so that a journey started during it counts as another. A dead player's is the run to the corpse.
	local key, loading = journeyKey()
	if not loading and not UnitIsDeadOrGhost("player") then
		expedition.plan.journey = { key = key }
	end
	frame:Show()
	changed()
end

-- The tour is planned over the next frames, so what stops it can be told after this returns.
function Expedition.Start()
	local problem = Expedition.Problem()
	if problem then
		return tell(problem)
	end
	if journeysOff() then
		return tell("journeysOff")
	end
	expedition = {}
	if not IsInInstance() then
		local name
		problem, name = adoptZone()
		if problem then
			expedition = nil
			return tell(problem, name)
		end
	end
	startPlanning()
	-- The tracker column lays nothing out in combat, so the section can't say this.
	if InCombatLockdown() then
		tell(IsInInstance() and "startsAfterInstance" or "startsAfterCombat")
	end
end

function Expedition.Pause()
	if not expedition or expedition.paused then
		return
	end
	pause()
	api().Cancel(addonName)
	changed()
end

function Expedition.Resume()
	if not Expedition.IsPaused() then
		return
	end
	if journeysOff() then
		return tell("journeysOff")
	end
	startPlanning()
end

-- Drops the areas discovered since the tour was planned. When none are left the expedition ends.
function Expedition.DropDiscovered()
	if not expedition then
		return
	end
	noticeLoss()
	changed()
	-- A plan still being made looks at what is left when it is done.
	if expedition.plan or not expedition.zone then
		return
	end
	local tour = expedition.tour
	local left, charted = remaining(expedition.zone, tour or ns.Discovery.Undiscovered(expedition.zone))
	if #left == 0 then
		finish(charted)
	elseif tour and #left < #tour then
		expedition.tour = left
		expedition.unsent = not send() or nil
		frame:SetShown(expedition.unsent == true)
	end
end

function Expedition.Stop()
	if expedition then
		dropTour()
		expedition = nil
	end
	api().Cancel(addonName)
	changed()
end
