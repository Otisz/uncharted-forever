local _, ns = ...

local Discovery = {}
ns.Discovery = Discovery

local TOLERANCE = 2 -- pixels; the client can place an overlay slightly off its generated offset

-- The offset alone tells a zone's overlays apart: no two are this close.
local function isExplored(key, explored)
	local x, y = key:match("^(%d+):(%d+):")
	for _, overlay in ipairs(explored) do
		if math.abs(overlay.offsetX - x) <= TOLERANCE and math.abs(overlay.offsetY - y) <= TOLERANCE then
			return true
		end
	end
	return false
end

-- The areas of a zone the current character has not discovered, as { name, x, y } at their main stop.
-- An area with no usable stop is left out: there is nowhere to guide the player to.
function Discovery.Undiscovered(zoneID)
	local explored = C_MapExplorationInfo.GetExploredMapTextures(zoneID) or {}
	local found = {}
	for key, area in pairs(ns.Zones[zoneID].areas) do
		local stop = area.stops[1]
		if stop and not isExplored(key, explored) then
			found[#found + 1] = { name = C_Map.GetAreaInfo(area.ids[1]), x = stop[1], y = stop[2] }
		end
	end
	return found
end
