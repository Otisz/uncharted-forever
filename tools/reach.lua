-- Read "x y" world points on stdin and print 1 for each that Shortest Path Forever can walk or swim to from any
-- flight master on the map, else 0. Run from its checkout: luajit reach.lua MAP < points
local map = tonumber(arg[1])
local ns = {}
for _, file in ipairs({ "Data/Taxi.lua", "Routing/PathGrid.lua", "Routing/Path.lua", "Routing/PathJobs.lua" }) do
	assert(loadfile(file))("ShortestPathForever", ns)
end
assert(loadfile("tools/load_nav.lua"))(map)
-- Its own limits are sized for one journey; searching a whole continent within them decodes everything repeatedly.
ns.Path.graphKB, ns.Path.cacheKB, ns.Path.clusters = 262144, 524288, 4096

local targets, reached = {}, {}
for line in io.lines() do
	local x, y = line:match("(%S+) (%S+)")
	targets[#targets + 1] = { map = map, x = tonumber(x), y = tonumber(y) }
end
local first = #targets
local ids = {}
for id, node in pairs(ns.TaxiNodes) do
	if node.map == map then
		ids[#ids + 1] = id
	end
end
table.sort(ids)
for i, id in ipairs(ids) do
	targets[first + i] = ns.TaxiNodes[id]
end
-- A flight master an earlier search reached stands on the same ground, so only the others start a search of their own.
for i, id in ipairs(ids) do
	if not reached[first + i] then
		local costs = ns.Path.FindManySync(map, ns.TaxiNodes[id], targets)
		for target = 1, #targets do
			reached[target] = reached[target] or costs[target]
		end
	end
end
for target = 1, first do
	print(reached[target] and 1 or 0)
end
