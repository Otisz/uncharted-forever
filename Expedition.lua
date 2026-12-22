local addonName, ns = ...

-- The only module that talks to Shortest Path.
local Expedition = {}
ns.Expedition = Expedition

local REQUIRED_FUNCTIONS = { "NavigateRoute", "Cancel", "Ended", "Guidance", "EstimateWalks", "Journey", "Subscribe" }
local FRAME_MS = 2 -- of planning in a frame, leaving room under 3 ms for the step that crosses it

local running = false
-- The tour being planned: { zone, areas, job, cancel, journey }. job is the coroutine, absent until it can begin.
-- cancel ends its last walking search. journey.key names the journey under way when the player asked.
local planning
local tell, changed = function() end, function() end
local tourZone, tour -- the tour Shortest Path last accepted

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

-- An expedition the player cleared in Shortest Path is over. One that another journey replaced is not: starting again
-- there would take guidance from that journey when the player meant to stop.
function Expedition.IsRunning()
	return planning ~= nil or running and api().Ended(addonName) ~= "cleared"
end

-- What the player can be shown of the expedition, or nil without one: { zone, discovered, total, planning }.
function Expedition.Status()
	if not Expedition.IsRunning() then
		return nil
	end
	local zoneID = planning and planning.zone or tourZone
	local discovered, total = ns.Discovery.Progress(zoneID)
	return {
		zone = C_Map.GetMapInfo(zoneID).name,
		discovered = discovered,
		total = total,
		planning = planning ~= nil,
	}
end

-- Calls back whenever Status may answer something else. Needs a Shortest Path without a Problem.
function Expedition.OnChange(callback)
	changed = callback
	-- The player clearing the journey ends the expedition too, and only Shortest Path sees that.
	api().Subscribe(function(changes)
		if changes.stop then
			callback()
		end
	end)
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

local function send(zoneID, areas)
	local stops = {}
	for i, area in ipairs(areas) do
		stops[i] = { map = zoneID, x = area.x, y = area.y, title = area.name, hold = true }
	end
	if api().NavigateRoute(addonName, stops) ~= true then
		return false
	end
	tourZone, tour = zoneID, areas
	return true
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

local function finish(zoneID, charted)
	Expedition.Stop()
	tell(charted and "charted" or "nothing", C_Map.GetMapInfo(zoneID).name)
end

local function positionIn(zoneID)
	local position = C_Map.GetPlayerMapPosition(zoneID, "player")
	if position then
		local x, y = position:GetXY()
		return { x = x, y = y }
	end
end

-- What tells the journey under way from another, or nil without one. Runs in a planning coroutine.
local function currentJourney()
	local journey, reason = api().Journey()
	while reason == "loading" do
		coroutine.yield()
		journey, reason = api().Journey()
	end
	local goal = journey and journey.goal
	return goal and table.concat({ journey.owner or "", goal.map, goal.x, goal.y }, ":")
end

-- The yards Shortest Path walks from the player to an area's stop, or false. Runs in the plan's coroutine.
local function measure(plan, start, area)
	local from, yards = "player", nil
	local function answer(costs)
		yards = costs[1]
	end
	while yards == nil do
		local targets = { { map = plan.zone, x = area.x, y = area.y } }
		local cancel, refusal = api().EstimateWalks(addonName, from, targets, answer)
		plan.cancel = cancel
		if cancel then
			while yards == nil do
				coroutine.yield()
			end
		elseif refusal == "floor" and from == "player" then
			from = { map = plan.zone, x = start.x, y = start.y }
		elseif refusal == "loading" then
			coroutine.yield()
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
	plan.job, plan.cancel = nil, nil
end

local deadline
local function pause()
	if debugprofilestop() > deadline then
		coroutine.yield()
	end
end

local function begin(plan, start)
	plan.job = coroutine.create(function()
		plan.journey = plan.journey or { key = currentJourney() }
		local zone = ns.Zones[plan.zone]
		local order = ns.Planner.Order(start, plan.areas, zone.size, ns.Walks[plan.zone], function(area)
			return measure(plan, start, area)
		end, pause)
		return order, currentJourney() ~= plan.journey.key
	end)
end

local function guide(zoneID, order)
	local left, charted = remaining(zoneID, order)
	if #left == 0 then
		finish(zoneID, charted)
		return
	end
	running = send(zoneID, left)
	if not running then
		tell(journeysOff() and "journeysOff" or "refused")
	end
end

local frame = CreateFrame("Frame")
frame:Hide()
frame:SetScript("OnUpdate", function()
	local plan = planning
	-- Shortest Path searches no walks and takes no route in combat, and a fight moves the player, so the plan begins
	-- again after it.
	if InCombatLockdown() then
		interrupt(plan)
		return
	end
	deadline = debugprofilestop() + FRAME_MS
	if not plan.job then
		local start = positionIn(plan.zone)
		if not start then
			Expedition.Stop()
			tell("noPlace")
			return
		end
		begin(plan, start)
	end
	local job = plan.job
	local ok, order, overtaken = coroutine.resume(job)
	if not ok then
		Expedition.Stop()
		error(order, 0)
	elseif coroutine.status(job) == "dead" then
		planning = nil
		frame:Hide()
		if overtaken then
			tell("overtaken", C_Map.GetMapInfo(plan.zone).name)
		else
			guide(plan.zone, order)
		end
		changed()
	end
end)

-- The tour is planned over the next frames, so what stops it can be told after this returns.
function Expedition.Start()
	local problem = Expedition.Problem()
	if problem then
		return tell(problem)
	end
	if journeysOff() then
		return tell("journeysOff")
	end
	if InCombatLockdown() then
		return tell("refused")
	end
	local zoneID, here = currentZone()
	if not here then
		return tell("noPlace")
	end
	local areas = zoneID and ns.Discovery.Undiscovered(zoneID) or {}
	if #areas == 0 then
		return tell("nothing", C_Map.GetMapInfo(zoneID or here).name)
	end
	if not positionIn(zoneID) then
		return tell("noPlace")
	end
	planning = { zone = zoneID, areas = areas }
	frame:Show()
	changed()
end

-- Drops the areas discovered since the tour was sent. When none are left the expedition ends.
function Expedition.DropDiscovered()
	if not Expedition.IsRunning() then
		return
	end
	changed()
	-- A plan still being made looks at what is left when it is done.
	if planning then
		return
	end
	local left, charted = remaining(tourZone, tour)
	if #left == 0 then
		finish(tourZone, charted)
	-- Shortest Path forgets how a journey ended when its owner sends another, so a reason here means guidance was lost.
	elseif #left < #tour and not api().Ended(addonName) then
		send(tourZone, left)
	end
end

function Expedition.Stop()
	if planning then
		interrupt(planning)
		planning = nil
		frame:Hide()
	end
	running = false
	api().Cancel(addonName)
	changed()
end
