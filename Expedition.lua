local addonName, ns = ...

-- The only module that talks to Shortest Path.
local Expedition = {}
ns.Expedition = Expedition

local REQUIRED_FUNCTIONS =
	{ "NavigateRoute", "Cancel", "Ended", "Guidance", "EstimateWalks", "PlanRoute", "Journey", "Subscribe" }
local FRAME_MS = 2 -- of planning in a frame, leaving room under 3 ms for the step that crosses it
local AT_SPOT = 15 -- yards, where Shortest Path counts a stop as reached by default; backup spots are 60 apart
local STAY = 5 -- seconds at a spot before it has failed to discover its area
local CHECK_EVERY = 0.5 -- seconds

-- nil while idle, else { zone, tried, paused, plan, tour, unsent }. zone is absent until the player is outside an
-- instance. tried[key] is how many of an area's stops failed to discover it, main stop first.
-- plan is the tour being planned: { job, cancel, journey, loading, lost }. job is the coroutine, absent until it can
-- begin; cancel ends its last search; journey.key names the journey under way when the player asked; loading
-- and lost say what it waits for. tour is the latest one for Shortest Path, unsent while it can't take it.
-- Both are there while an area brought back is given its place.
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

-- Calls back with what to tell the player: a key of ns.Text, and the names the text takes.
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

-- A zone's undiscovered areas that aren't set aside, and whether the zone is charted.
local function areasToTour(zoneID)
	local found, charted = ns.Discovery.Undiscovered(zoneID)
	local areas = {}
	for _, area in ipairs(found) do
		if not ns.SetAside.Reason(zoneID, area.key) then
			areas[#areas + 1] = area
		end
	end
	return areas, charted
end

-- The areas of a tour that still belong in it, in its order, and whether the zone is charted.
local function remaining(zoneID, areas)
	local belongs, left = {}, {}
	local found, charted = areasToTour(zoneID)
	for _, area in ipairs(found) do
		belongs[area.key] = true
	end
	for _, area in ipairs(areas) do
		if belongs[area.key] then
			left[#left + 1] = area
		end
	end
	return left, charted
end

-- Why a zone that isn't charted has no area to tour, as a key of ns.Text.
local function nothingToTour(zoneID)
	return #ns.Discovery.Undiscovered(zoneID) > 0 and "allSetAside" or "nothing"
end

local function finish(charted)
	local zoneID = expedition.zone
	Expedition.Stop()
	tell(charted and "charted" or nothingToTour(zoneID), C_Map.GetMapInfo(zoneID).name)
end

-- The player's place in fractions of a zone's map, beyond 0 to 1 when they are outside it, or nil without a place.
-- The second answer is true when they are on another continent, where the place is made up.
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
		return { x = 0.5, y = 0.5 }, true -- another continent has no direction to come from
	end
	local north, west = spot:GetXY()
	local top, left = topLeft:GetXY()
	local bottom, right = bottomRight:GetXY()
	return { x = (west - left) / (right - left), y = (north - top) / (bottom - top) }
end

local function spotsTried(area)
	return expedition.tried[area.key] or 0
end

-- Where guidance leads in an area. The tour is still planned by main stops, the only ones with known walks.
local function spotIn(area)
	return area.stops[spotsTried(area) + 1]
end

local function isAtSpot()
	local place, elsewhere = positionIn(expedition.zone)
	if not place or elsewhere then
		return false
	end
	local spot, size = spotIn(expedition.tour[1]), ns.Zones[expedition.zone].size
	return ((place.x - spot[1]) * size[1]) ^ 2 + ((place.y - spot[2]) * size[2]) ^ 2 <= AT_SPOT ^ 2
end

local watch -- the ticker that looks for the player at the current spot, only there while they are guided to it
local leaveSpot

local function stopWatching()
	if watch then
		watch:Cancel()
		watch = nil
	end
end

-- Shortest Path never reports the arrival at a held stop.
local function watchSpot()
	local since
	watch = C_Timer.NewTicker(CHECK_EVERY, function()
		if blocked() or not isAtSpot() then
			since = nil
		elseif not since then
			since = GetTime()
		elseif GetTime() - since >= STAY then
			leaveSpot()
		end
	end)
end

-- Shortest Path refuses routes in combat and where it can't place the player.
local function send()
	stopWatching()
	local stops = {}
	for i, area in ipairs(expedition.tour) do
		local spot = spotIn(area)
		stops[i] = { map = expedition.zone, x = spot[1], y = spot[2], title = area.name, hold = true }
	end
	local sent = api().NavigateRoute(addonName, stops) == true
	if sent then
		watchSpot()
	end
	return sent
end

-- Gives the expedition the zone the player stands in, or answers why not: a key of ns.Text and a zone's name.
local function adoptZone()
	local zoneID, here = currentZone()
	if not here then
		return "noPlace"
	end
	if not zoneID or #areasToTour(zoneID) == 0 then
		return zoneID and nothingToTour(zoneID) or "nothing", C_Map.GetMapInfo(zoneID or here).name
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

local deadline
local function yieldWhenLate()
	if debugprofilestop() > deadline then
		coroutine.yield()
	end
end

-- What Shortest Path answers about the way from the player: request(from, answer) puts the question. A refusal answers
-- nil. Runs in the plan's coroutine.
local function ask(plan, start, request)
	local from, answered, result, failure = "player", false, nil, nil
	local function answer(...)
		answered, result, failure = true, ...
	end
	while not answered do
		local cancel, refusal = request(from, answer)
		plan.cancel = cancel
		if cancel then
			while not answered do
				coroutine.yield()
			end
		elseif refusal == "floor" and from == "player" then
			from = { map = expedition.zone, x = start.x, y = start.y }
		elseif refusal == "loading" then
			waitToLoad(plan)
		else
			return nil
		end
	end
	return result, failure
end

-- The yards Shortest Path walks from the player to an area's stop, or false. Runs in the plan's coroutine.
local function measure(plan, start, area)
	local costs = ask(plan, start, function(from, answer)
		return api().EstimateWalks(addonName, from, { { map = expedition.zone, x = area.x, y = area.y } }, answer)
	end)
	return costs and costs[1] or false
end

-- False only when Shortest Path knows no way there by any transport. Without the height it would take the straight line
-- for a walk. Runs in the plan's coroutine.
local function hasRoute(plan, start, area)
	local _, failure = ask(plan, start, function(from, answer)
		return api().PlanRoute(addonName, from, { map = expedition.zone, x = area.x, y = area.y, z = area.z }, answer)
	end)
	return failure ~= "unreachable"
end

-- Sets aside the areas that can't be reached, and answers whether there were any. When none can be, the trouble is
-- where the player stands, as on a roof, and no area is set aside. reachable[key] is what is known of an area so far.
-- Runs in the plan's coroutine.
local function setAsideUnreachable(plan, start, areas, reachable)
	local walk = ns.Planner.Walk(ns.Walks[expedition.zone])
	local function isReachable(area)
		for _, other in ipairs(areas) do
			local known = reachable[other.key]
			if known ~= nil and (other == area or known and walk(other, area) or not known and walk(area, other)) then
				return known
			end
		end
		return hasRoute(plan, start, area)
	end
	local unreachable = {}
	for _, area in ipairs(areas) do
		reachable[area.key] = isReachable(area)
		if not reachable[area.key] then
			unreachable[#unreachable + 1] = area
		end
	end
	if #unreachable == #areas then
		return false
	end
	for _, area in ipairs(unreachable) do
		ns.SetAside.Put(expedition.zone, area.key, "unreachable")
	end
	return #unreachable > 0
end

-- The order of the tour through the areas that can be reached. Runs in the plan's coroutine.
local function planTour(plan, start, areas)
	local zoneID, reachable = expedition.zone, {}
	while true do
		local order = ns.Planner.Order(start, areas, ns.Zones[zoneID].size, ns.Walks[zoneID], function(area)
			local yards = measure(plan, start, area)
			reachable[area.key] = yards and true or nil
			return yards
		end, yieldWhenLate)
		if not setAsideUnreachable(plan, start, order, reachable) then
			return order
		end
		areas = areasToTour(zoneID)
	end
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
	stopWatching()
	frame:Hide()
end

-- Sends the tour after a change, or has the frame send it once Shortest Path takes it.
local function sendChanged()
	expedition.unsent = not send() or nil
	frame:SetShown(expedition.plan ~= nil or expedition.unsent == true)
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

-- Moves guidance on from a spot that failed: to the area's next, or past the area.
function leaveSpot()
	noticeLoss()
	if not expedition.tour then
		return
	end
	local area = expedition.tour[1]
	local tried = spotsTried(area) + 1
	if tried < #area.stops then
		expedition.tried[area.key] = tried
		sendChanged()
	else
		ns.SetAside.Put(expedition.zone, area.key, "noDiscovery")
		tell("spotsFailed", area.name, C_Map.GetMapInfo(expedition.zone).name)
		Expedition.UpdateTour()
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
	local areas, charted = areasToTour(zoneID)
	if #areas == 0 then
		finish(charted)
		return false
	end
	plan.job = coroutine.create(function()
		local order = planTour(plan, start, areas)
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
		api().Cancel(addonName) -- the tour from before an area was brought back may still be guiding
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
	expedition = { tried = {} }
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

-- Drops the areas discovered or set aside since the tour was planned. When none are left the expedition ends.
function Expedition.UpdateTour()
	if not expedition then
		return
	end
	noticeLoss()
	changed()
	local tour, planning = expedition.tour, expedition.plan ~= nil
	if not expedition.zone or planning and not tour then
		return
	end
	local left, charted = remaining(expedition.zone, tour or areasToTour(expedition.zone))
	if #left == 0 then
		-- A plan being made looks at what is left when it is done.
		if planning then
			stopWatching()
		else
			finish(charted)
		end
	elseif tour and #left < #tour then
		expedition.tour = left
		sendChanged()
	end
end

-- The key of the area the player is being guided to, or nil.
function Expedition.CurrentArea()
	local tour = expedition and expedition.tour
	return tour and tour[1].key or nil
end

-- Does nothing once guidance has moved on from the area, as it can while a menu is open.
function Expedition.Skip(areaKey)
	if areaKey and areaKey == Expedition.CurrentArea() then
		ns.SetAside.Put(expedition.zone, areaKey, "skipped")
		Expedition.UpdateTour()
	end
end

-- The areas set aside in the expedition's zone, or without one in the zone the player stands in, by name:
-- { zone, key, name, reason } each, where reason is a key of ns.Text.
function Expedition.AreasSetAside()
	local zoneID = expedition and expedition.zone or currentZone()
	local areas = {}
	for _, area in ipairs(zoneID and ns.Discovery.Undiscovered(zoneID) or {}) do
		local reason = ns.SetAside.Reason(zoneID, area.key)
		if reason then
			areas[#areas + 1] = { zone = zoneID, key = area.key, name = area.name, reason = reason }
		end
	end
	table.sort(areas, function(a, b)
		return a.name < b.name
	end)
	return areas
end

-- Takes one of AreasSetAside. The tour is planned again to place it, while the player is guided along the old one.
function Expedition.BringBack(area)
	ns.SetAside.BringBack(area.zone, area.key)
	if not expedition or expedition.zone ~= area.zone then
		return
	end
	expedition.tried[area.key] = nil
	if expedition.paused then
		return
	end
	noticeLoss()
	if expedition.paused then
		changed()
	elseif expedition.plan then
		interrupt(expedition.plan)
	else
		startPlanning()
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
