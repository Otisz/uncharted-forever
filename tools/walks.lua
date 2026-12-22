-- Read "x y" world points on stdin and print, one line for each, the yards Shortest Path Forever walks from it to
-- every point in turn, "-" where there is no way on foot.
-- Run from its checkout: luajit walks.lua MAP < points
local map = tonumber(arg[1])
local ns = {}
for _, file in ipairs({ "Routing/PathGrid.lua", "Routing/Path.lua", "Routing/PathJobs.lua" }) do
	assert(loadfile(file))("ShortestPathForever", ns)
end
assert(loadfile("tools/load_nav.lua"))(map)
-- As in reach.lua: its own limits make a search across a continent decode the same ground repeatedly.
ns.Path.graphKB, ns.Path.cacheKB, ns.Path.clusters = 262144, 524288, 4096

local points = {}
for line in io.lines() do
	local x, y = line:match("(%S+) (%S+)")
	points[#points + 1] = { map = map, x = tonumber(x), y = tonumber(y) }
end
for _, from in ipairs(points) do
	local costs = ns.Path.FindManySync(map, from, points)
	local line = {}
	for i = 1, #points do
		line[i] = costs[i] and ("%.0f"):format(costs[i]) or "-"
	end
	print(table.concat(line, " "))
end
