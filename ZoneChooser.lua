local _, ns = ...

-- Which zone an expedition goes to next.
local ZoneChooser = {}
ns.ZoneChooser = ZoneChooser

local NEAREST = 3 -- stops of a zone to ask the travel time to; each takes a frame

-- Why the player isn't sent to a zone, as a key of what Choose counts, or nil.
local function barrier(zone, allowAboveLevel, allowEnemyTerritory)
	if not allowAboveLevel and (not zone.level or zone.level > UnitLevel("player")) then
		return "aboveLevel"
	elseif not allowEnemyTerritory and zone.faction and zone.faction ~= UnitFactionGroup("player") then
		return "enemyTerritory"
	end
end

-- The few areas nearest to a place on their zone's map, by straight line.
local function nearest(areas, place, size)
	local yards = {}
	for _, area in ipairs(areas) do
		yards[area] = ((area.x - place.x) * size[1]) ^ 2 + ((area.y - place.y) * size[2]) ^ 2
	end
	table.sort(areas, function(a, b)
		return yards[a] < yards[b]
	end)
	return { unpack(areas, 1, NEAREST) }
end

-- The next zone and the area in it that is quickest to reach. With no zone left, nil, nil and how many areas remain
-- for which reason: { aboveLevel, enemyTerritory, setAside, noRoute }.
-- passed[zoneID] is true for a zone found to have no route. placeIn(zoneID): the player's place on a zone's map, and
-- true when they are on another continent. travelTime(zoneID, area): the seconds to an area, or nil without a route;
-- it waits for the next frame itself. pause(): the same for looking at a zone, called before each.
function ZoneChooser.Choose(passed, placeIn, travelTime, pause)
	local left = { aboveLevel = 0, enemyTerritory = 0, setAside = 0, noRoute = 0 }
	local saved = ns.Saved()
	-- Read once, so that a change while choosing doesn't hold for only some of the zones.
	local allowAboveLevel, allowEnemyTerritory = saved.allowAboveLevel, saved.allowEnemyTerritory
	local continentFirst = saved.continentFirst
	local first, later = {}, {} -- later: the zones that only count when none of the first can be reached
	for zoneID, zone in pairs(ns.Zones) do
		pause()
		local areas, setAside = ns.SetAside.Tourable(zoneID)
		left.setAside = left.setAside + setAside
		local reason, count = barrier(zone, allowAboveLevel, allowEnemyTerritory), #areas
		if reason then
			left[reason] = left[reason] + count
		elseif passed[zoneID] then
			left.noRoute = left.noRoute + count
		elseif count > 0 then
			local place, elsewhere = placeIn(zoneID)
			local group = continentFirst and elsewhere and later or first
			group[#group + 1] = { id = zoneID, areas = areas, place = place, size = zone.size }
		end
	end
	for _, group in ipairs({ first, later }) do
		local bestZone, bestArea, bestTime
		for _, candidate in ipairs(group) do
			local reached = false
			for _, area in ipairs(nearest(candidate.areas, candidate.place, candidate.size)) do
				local seconds = travelTime(candidate.id, area)
				if seconds then
					reached = true
					if not bestTime or seconds < bestTime then
						bestZone, bestArea, bestTime = candidate.id, area, seconds
					end
				end
			end
			if not reached then
				left.noRoute = left.noRoute + #candidate.areas
			end
		end
		if bestZone then
			return bestZone, bestArea
		end
	end
	return nil, nil, left
end
