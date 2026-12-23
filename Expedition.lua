local addonName, ns = ...

-- The only module that talks to Shortest Path.
local Expedition = {}
ns.Expedition = Expedition

local REQUIRED_FUNCTIONS =
	{ "NavigateRoute", "Cancel", "Ended", "Guidance", "Estimate", "EstimateWalks", "PlanRoute", "Journey", "Subscribe" }
local FRAME_MS = 2 -- of planning in a frame, leaving room under 3 ms for the step that crosses it
local AT_SPOT = 15 -- yards, where Shortest Path counts a stop as reached by default; backup spots are 60 apart
local STAY = 5 -- seconds at a spot before it has failed to discover its area
local CHECK_EVERY = 0.5 -- seconds
local MIDDLE = { x = 0.5, y = 0.5 } -- of a map, for a player whose direction is unknown

-- nil while idle, else { zone, entry, tried, moved, paused, plan, tour, unsent }. zone is absent until the player is
-- outside an instance, and while the next one is chosen. entry is the area quickest to reach in a zone chosen by travel
-- time, until a plan is made inside it. tried[key] is how many of an area's stops failed to discover it, main stop
-- first. moved is true until the player is told of a zone they didn't start in.
-- plan is the tour being planned: { job, cancel, journey, loading, lost, passed }. job is the coroutine, absent until
-- it can begin; cancel ends its last search; journey.key names the journey under way when the player asked; loading
-- and lost say what it waits for; passed[zoneID] is true for a zone no way was found to. tour is the latest one for
-- Shortest Path, unsent while it can't take it. Both are there while an area brought back is given its place.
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

-- Calls back with what to tell the player: a key of ns.Text, and the names the text takes. "over" comes with what
-- ZoneChooser counts as left.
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
	local planning = expedition.plan and (expedition.zone and "planning" or "choosing") or nil
	local status = { state = expedition.paused and "paused" or waitingFor() or planning }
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

local function parentOf(mapID)
	local info = C_Map.GetMapInfo(mapID)
	return info and info.parentMapID
end

-- The zone the player stands in: a cave can have a map of its own inside the zone's.
local function currentZone()
	local mapID = C_Map.GetBestMapForUnit("player")
	while mapID and not ns.Zones[mapID] do
		mapID = parentOf(mapID)
	end
	return mapID
end

-- Where the player is, as { map, x, y } on the smallest map that can place them, or nil.
local function playerPlace()
	local mapID = C_Map.GetBestMapForUnit("player")
	while mapID do
		local position = C_Map.GetPlayerMapPosition(mapID, "player")
		if position then
			local x, y = position:GetXY()
			return { map = mapID, x = x, y = y }
		end
		mapID = parentOf(mapID)
	end
end

-- The areas of a tour that still belong in it, in its order.
local function remaining(zoneID, areas)
	local belongs, left = {}, {}
	for _, area in ipairs(ns.SetAside.Tourable(zoneID)) do
		belongs[area.key] = true
	end
	for _, area in ipairs(areas) do
		if belongs[area.key] then
			left[#left + 1] = area
		end
	end
	return left
end

local function leaveZone()
	expedition.zone, expedition.entry, expedition.tried, expedition.moved = nil, nil, {}, true
end

-- The player's place in fractions of a zone's map, beyond 0 to 1 when they are outside it, or nil without a place.
-- The second answer is true when they are on another continent, where the place is made up.
local function positionIn(zoneID)
	local position = C_Map.GetPlayerMapPosition(zoneID, "player")
	if position then
		local x, y = position:GetXY()
		return { x = x, y = y }
	end
	local here = playerPlace()
	if not here then
		return nil
	end
	local continent, spot = C_Map.GetWorldPosFromMapPos(here.map, CreateVector2D(here.x, here.y))
	local zoneContinent, topLeft = C_Map.GetWorldPosFromMapPos(zoneID, CreateVector2D(0, 0))
	local _, bottomRight = C_Map.GetWorldPosFromMapPos(zoneID, CreateVector2D(1, 1))
	if not (spot and topLeft and bottomRight) or continent ~= zoneContinent then
		return MIDDLE, true -- another continent has no direction to come from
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

-- The zone the player stands in, or nil while it has no areas to tour. A dungeon's map can lie inside a zone's.
local function tourableZone()
	local zoneID = not IsInInstance() and currentZone()
	return zoneID and #ns.SetAside.Tourable(zoneID) > 0 and zoneID or nil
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
local function ask(plan, request)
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
		elseif (refusal == "floor" or refusal == "unavailable") and from == "player" then -- the last as on a taxi
			from = playerPlace()
			if not from then
				return nil
			end
		elseif refusal == "loading" then
			waitToLoad(plan)
		else
			return nil
		end
	end
	return result, failure
end

-- The yards Shortest Path walks from the player to an area's stop, or false. Runs in the plan's coroutine.
local function measure(plan, area)
	local costs = ask(plan, function(from, answer)
		return api().EstimateWalks(addonName, from, { { map = expedition.zone, x = area.x, y = area.y } }, answer)
	end)
	return costs and costs[1] or false
end

-- False only when Shortest Path knows no way there by any transport. Without the height it would take the straight line
-- for a walk. Runs in the plan's coroutine.
local function hasRoute(plan, area)
	local _, failure = ask(plan, function(from, answer)
		return api().PlanRoute(addonName, from, { map = expedition.zone, x = area.x, y = area.y, z = area.z }, answer)
	end)
	return failure ~= "unreachable"
end

-- The seconds to an area by any transport, or nil without a route. Runs in the plan's coroutine.
local function travelTime(plan, zoneID, area)
	while true do
		coroutine.yield() -- Shortest Path plans the whole way inside the call, so each has a frame of its own
		plan.lost = false
		local seconds, refusal = api().Estimate("player", nil, nil, zoneID, area.x, area.y)
		if refusal == "unavailable" then -- as on a taxi
			local here = playerPlace()
			plan.lost = not here
			if here then
				seconds, refusal = api().Estimate(here.map, here.x, here.y, zoneID, area.x, area.y)
			end
		end
		if refusal == "loading" then
			waitToLoad(plan)
		elseif not plan.lost then
			return seconds
		end
	end
end

-- Sets aside the areas that can't be reached, and answers whether there were any. When none can be, no area is set
-- aside and the second answer is true: the trouble is where the player stands, as on a roof, or the whole zone.
-- reachable[key] is what is known of an area so far. Runs in the plan's coroutine.
local function setAsideUnreachable(plan, areas, reachable)
	local walk = ns.Planner.Walk(ns.Walks[expedition.zone])
	local function isReachable(area)
		for _, other in ipairs(areas) do
			local known = reachable[other.key]
			if known ~= nil and (other == area or known and walk(other, area) or not known and walk(area, other)) then
				return known
			end
		end
		return hasRoute(plan, area)
	end
	local unreachable = {}
	for _, area in ipairs(areas) do
		reachable[area.key] = isReachable(area)
		if not reachable[area.key] then
			unreachable[#unreachable + 1] = area
		end
	end
	if #unreachable == #areas then
		return false, true
	end
	for _, area in ipairs(unreachable) do
		ns.SetAside.Put(expedition.zone, area.key, "unreachable")
	end
	return #unreachable > 0, false
end

-- The order of the tour through the areas that can be reached, and whether none can. Runs in the plan's coroutine.
local function planTour(plan)
	local zoneID, entry, reachable = expedition.zone, expedition.entry, {}
	local start, walk = entry or positionIn(zoneID), ns.Planner.Walk(ns.Walks[zoneID])
	local function yardsTo(area)
		if entry then
			return walk(entry, area) or false
		end
		local yards = measure(plan, area)
		reachable[area.key] = yards and true or nil
		return yards
	end
	while true do
		-- A zone chosen by travel time is entered at its quickest area, however the player gets there.
		local areas, first = {}, nil
		for _, area in ipairs(ns.SetAside.Tourable(zoneID)) do
			if entry and area.key == entry.key then
				first = area
			else
				areas[#areas + 1] = area
			end
		end
		local order = ns.Planner.Order(start, areas, ns.Zones[zoneID].size, ns.Walks[zoneID], yardsTo, yieldWhenLate)
		if first then
			table.insert(order, 1, first)
		end
		local dropped, stranded = setAsideUnreachable(plan, order, reachable)
		if not dropped then
			return order, stranded
		end
	end
end

-- The player's place, once they have one. Runs in the plan's coroutine.
local function awaitPlace(plan)
	local here = playerPlace()
	while not here do
		plan.lost = true
		coroutine.yield()
		here = playerPlace()
	end
	plan.lost = false
	return here
end

local function continentOf(place)
	return (C_Map.GetWorldPosFromMapPos(place.map, CreateVector2D(place.x, place.y)))
end

-- What ZoneChooser answers, and whether the player changed continents meanwhile, as by a teleport, so that it no longer
-- holds. Runs in the plan's coroutine.
local function chooseZone(plan)
	local continent = continentOf(awaitPlace(plan))
	local zoneID, entry, leftByReason = ns.ZoneChooser.Choose(plan.passed, function(zoneID)
		awaitPlace(plan)
		return positionIn(zoneID)
	end, function(zoneID, area)
		return travelTime(plan, zoneID, area)
	end, coroutine.yield)
	return zoneID, entry, leftByReason, continentOf(awaitPlace(plan)) ~= continent
end

-- The order of the tour in the expedition's zone, or in the next one when it has none. Without an eligible zone nil,
-- and what ZoneChooser counts as left. Runs in the plan's coroutine.
local function planAhead(plan)
	while true do
		while not expedition.zone do
			local zoneID, entry, leftByReason, moved = chooseZone(plan)
			if moved then
				zoneID, entry = tourableZone(), nil
			elseif not zoneID then
				return nil, leftByReason
			end
			expedition.zone, expedition.moved, expedition.entry = zoneID, true, entry
			changed()
		end
		local order, stranded = planTour(plan)
		if not (stranded and expedition.entry) then
			return order
		end
		plan.passed[expedition.zone] = true
		leaveZone()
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

-- Kept up to date for the next Restore. The tour is left out, as it is planned again.
local function save()
	local saved = {}
	if expedition then
		saved.state = expedition.paused and "paused" or "active"
		saved.zone = expedition.zone
		saved.entry = expedition.entry and expedition.entry.key
		saved.moved = expedition.moved
	end
	ns.Saved().expedition = saved
end

-- Calls back whenever Status may answer something else, and from then on saves the expedition as well. Needs a Shortest
-- Path without a Problem.
function Expedition.OnChange(callback)
	changed = function()
		save()
		callback()
	end
	api().Subscribe(function(changes)
		if changes.stop then
			noticeLoss()
			changed()
		end
	end)
end

local startPlanning

-- Looks for the next zone once the tour has no stops left.
local function moveOn()
	dropTour()
	leaveZone()
	api().Cancel(addonName)
	startPlanning()
end

-- False when the plan can't begin yet.
local function begin(plan)
	if not plan.journey then
		local key, loading = journeyKey()
		plan.loading = loading
		if loading then
			return false
		end
		plan.journey = { key = key }
	end
	plan.lost = not playerPlace()
	if plan.lost then
		return false
	end
	if expedition.zone and #ns.SetAside.Tourable(expedition.zone) == 0 then
		moveOn()
		expedition.plan.journey = plan.journey
		return false
	end
	if not expedition.zone then
		expedition.zone = tourableZone()
	elseif expedition.zone == currentZone() then
		expedition.entry = nil
	end
	plan.job = coroutine.create(function()
		local order, leftByReason = planAhead(plan)
		local journey = currentJourney(plan)
		return order, leftByReason, journey ~= nil and journey ~= plan.journey.key
	end)
	return true
end

local function guide(order)
	local left = remaining(expedition.zone, order)
	if #left == 0 then
		moveOn()
		return
	end
	dropTour()
	expedition.tour = left
	if not send() then
		pause()
		api().Cancel(addonName) -- the tour from before an area was brought back may still be guiding
		tell(journeysOff() and "journeysOff" or "refused")
	elseif expedition.moved then
		expedition.moved = nil
		tell("nextZone", C_Map.GetMapInfo(expedition.zone).name)
	end
end

local function continuePlan(plan)
	deadline = debugprofilestop() + FRAME_MS
	if not plan.job and not begin(plan) then
		return
	end
	local job = plan.job
	local ok, order, leftByReason, overtaken = coroutine.resume(job)
	if not ok then
		Expedition.Stop()
		error(order, 0)
	elseif coroutine.status(job) == "dead" then
		if not order then
			Expedition.Stop()
			tell("over", leftByReason)
		elseif overtaken then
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

function startPlanning()
	expedition.paused, shownWait = nil, nil
	expedition.plan = { passed = {} }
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
	if not IsInInstance() and not playerPlace() then
		return tell("noPlace")
	end
	expedition = { zone = tourableZone(), tried = {} }
	startPlanning()
	-- The tracker column lays nothing out in combat, so the section can't say this.
	if InCombatLockdown() then
		tell(IsInInstance() and "startsAfterInstance" or "startsAfterCombat")
	end
end

-- Takes up the expedition from before a reload or relog, if there was one. Needs OnChange.
function Expedition.Restore()
	local saved = ns.Saved().expedition
	local known = saved.zone == nil or ns.Zones[saved.zone] ~= nil
	if not known or saved.state ~= "active" and saved.state ~= "paused" then
		return
	end
	expedition = { zone = saved.zone, tried = {}, paused = saved.state == "paused" or nil, moved = saved.moved == true }
	for _, area in ipairs(saved.zone and ns.SetAside.Tourable(saved.zone) or {}) do
		if area.key == saved.entry then
			expedition.entry = area
		end
	end
	if expedition.paused then
		changed()
	else
		startPlanning()
		expedition.plan.journey = {} -- the player asked for nothing yet, so even a journey already under way is another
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

-- The zone the player could switch the expedition to by ChartInstead, or nil.
function Expedition.OtherZone()
	local zoneID = expedition and tourableZone()
	return zoneID and zoneID ~= expedition.zone and zoneID or nil
end

-- Does nothing once the player has left the zone, as they can while a menu is open.
function Expedition.ChartInstead(zoneID)
	if not zoneID or zoneID ~= Expedition.OtherZone() then
		return
	end
	if journeysOff() then
		return tell("journeysOff")
	end
	dropTour()
	expedition = { zone = zoneID, tried = {} }
	api().Cancel(addonName)
	startPlanning()
	if InCombatLockdown() then -- as when starting
		tell("switchesAfterCombat")
	end
end

-- Drops the areas discovered or set aside since the tour was planned. When none are left the expedition moves on.
function Expedition.UpdateTour()
	if not expedition then
		return
	end
	noticeLoss()
	changed()
	local tour = expedition.tour
	if not tour then
		return
	end
	local left = remaining(expedition.zone, tour)
	if #left == 0 then
		-- A plan being made looks at what is left when it is done.
		if expedition.plan then
			stopWatching()
		else
			moveOn()
		end
	elseif #left < #tour then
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
	if not expedition or expedition.zone and expedition.zone ~= area.zone then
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
