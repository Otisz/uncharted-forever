-- Read "x y" world points on stdin and print the height of the ground Shortest Path Forever stands each on, in yards.
-- Only for places with one surface, as every stop is. Run from its checkout: luajit heights.lua MAP < points
local map = tonumber(arg[1])
local ns = {}
for _, file in ipairs({ "Routing/PathGrid.lua", "Routing/Path.lua" }) do
	assert(loadfile(file))("ShortestPathForever", ns)
end
assert(loadfile("tools/load_nav.lua"))(map)
ns.Path.cacheKB = math.huge
ns.Path.clusters = math.huge

local st = ns.PathGrid.State(map)
local C = st.C
for line in io.lines() do
	local x, y = line:match("(%S+) (%S+)")
	local i, j = math.floor((x - st.x0) / st.cs), math.floor((y - st.y0) / st.cs)
	local cluster = math.floor(i / C) * st.ny + math.floor(j / C)
	assert(ns.PathGrid.grid(st, cluster), "no ground there")
	print(("%.1f"):format(st.z[cluster][(i % C) * C + j % C + 1]))
end
