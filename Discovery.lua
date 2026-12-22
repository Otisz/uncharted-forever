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

-- The areas of a zone the current character has not discovered, as { key, name, x, y, z, stops } at their main stop,
-- where stops are all of the area's in the generated form.
-- An area with no usable stop is left out, as there is nowhere to guide the player to, but keeps the second answer,
-- whether the zone is charted, false.
function Discovery.Undiscovered(zoneID)
	local explored = C_MapExplorationInfo.GetExploredMapTextures(zoneID) or {}
	local found, charted = {}, true
	for key, area in pairs(ns.Zones[zoneID].areas) do
		local stop = area.stops[1]
		if not isExplored(key, explored) then
			charted = false
			if stop then
				local name = C_Map.GetAreaInfo(area.ids[1])
				found[#found + 1] =
					{ key = key, name = name, x = stop[1], y = stop[2], z = stop[3], stops = area.stops }
			end
		end
	end
	return found, charted
end

-- How many of a zone's areas the current character has discovered, and how many there are.
function Discovery.Progress(zoneID)
	local explored = C_MapExplorationInfo.GetExploredMapTextures(zoneID) or {}
	local discovered, total = 0, 0
	for key in pairs(ns.Zones[zoneID].areas) do
		total = total + 1
		if isExplored(key, explored) then
			discovered = discovered + 1
		end
	end
	return discovered, total
end

-- Calls back whenever the client says the character's map changed, which may be without a new discovery.
function Discovery.OnExploration(callback)
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("MAP_EXPLORATION_UPDATED")
	frame:SetScript("OnEvent", function()
		callback()
	end)
end
