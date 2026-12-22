local addonName, ns = ...

-- The only module that talks to Shortest Path.
local Expedition = {}
ns.Expedition = Expedition

local REQUIRED_FUNCTIONS = { "NavigateRoute", "Cancel", "Ended", "Guidance" }

local running = false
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
end

-- An expedition the player cleared in Shortest Path is over. One that another journey replaced is not: starting again
-- there would take guidance from that journey when the player meant to stop.
function Expedition.IsRunning()
	return running and api().Ended(addonName) ~= "cleared"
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

-- Starts guiding, or returns why it can't: a key of ns.Text, and the zone's name where the text takes one.
function Expedition.Start()
	local problem = Expedition.Problem()
	if problem then
		return problem
	end
	local _, reason = api().Guidance()
	if reason == "disabled" then
		return "journeysOff"
	end
	local zoneID, here = currentZone()
	if not here then
		return "noPlace"
	end
	local areas = zoneID and ns.Discovery.Undiscovered(zoneID) or {}
	if #areas == 0 then
		return "nothing", C_Map.GetMapInfo(zoneID or here).name
	end
	local position = C_Map.GetPlayerMapPosition(zoneID, "player")
	if not position then
		return "noPlace"
	end
	local x, y = position:GetXY()
	running = send(zoneID, ns.Planner.Order({ x = x, y = y }, areas))
	return not running and "refused" or nil
end

-- Drops the areas discovered since the tour was sent. When none are left the expedition ends, and this returns what to
-- say as Start does.
function Expedition.DropDiscovered()
	if not Expedition.IsRunning() then
		return
	end
	local undiscovered, left = {}, {}
	local areas, charted = ns.Discovery.Undiscovered(tourZone)
	for _, area in ipairs(areas) do
		undiscovered[area.key] = true
	end
	for _, area in ipairs(tour) do
		if undiscovered[area.key] then
			left[#left + 1] = area
		end
	end
	if #left == 0 then
		Expedition.Stop()
		return charted and "charted" or "nothing", C_Map.GetMapInfo(tourZone).name
	end
	-- Shortest Path forgets how a journey ended when its owner sends another, so a reason here means guidance was lost.
	if #left < #tour and not api().Ended(addonName) then
		send(tourZone, left)
	end
end

function Expedition.Stop()
	running = false
	api().Cancel(addonName)
end
