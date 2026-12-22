-- Print the shipped area data with its corrections applied, one tab-separated record a line, for check_areas.py.
local ns = {}
assert(loadfile("Data/Areas.lua"))("UnchartedForever", ns)
local loadWalks = loadfile("Data/Walks.lua") -- absent until the generator's first run
if loadWalks then
	loadWalks("UnchartedForever", ns)
end
assert(loadfile("Data/Corrections.lua"))("UnchartedForever", ns)
print(("build\t%s"):format(ns.AreaBuild))
for id, zone in pairs(ns.Zones) do
	for key, area in pairs(zone.areas) do
		local stops = {}
		for i, stop in ipairs(area.stops) do
			stops[i] = stop[1] .. "," .. stop[2]
		end
		print(("area\t%d\t%s\t%s\t%s"):format(id, key, table.concat(stops, " "), area.unusable or ""))
	end
end
for id, walks in pairs(ns.Walks or {}) do
	for i, row in ipairs(walks) do
		for j, yards in ipairs(row) do
			if i ~= j then
				print(("walk\t%d\t%s\t%s\t%s"):format(id, walks.areas[i], walks.areas[j], tostring(yards)))
			end
		end
	end
end
for id, areas in pairs(ns.Corrections) do
	for key in pairs(areas) do
		print(("correction\t%d\t%s"):format(id, key))
	end
end
