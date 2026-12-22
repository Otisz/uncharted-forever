-- Print Shortest Path Forever's walking grid for one map: a header line "x0 y0 cellSize", then one line per
-- row of cells along x. Run from the Shortest Path Forever checkout: luajit ground.lua MAP
-- 0 blocked, 1 ground, 2 water, 3 ground with another surface above or below it. Only a cell's base surface counts: a
-- stop has no height, and without one Shortest Path never stands on the others.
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
print(("%.17g %.17g %.17g"):format(st.x0, st.y0, st.cs))
for tileX = 0, st.GX / C - 1 do
	local rows = {}
	for i = 1, C do
		rows[i] = {}
	end
	for tileY = 0, st.ny - 1 do
		local k = tileX * st.ny + tileY
		local values = ns.PathGrid.grid(st, k)
		for x = 0, C - 1 do
			for y = 0, C - 1 do
				local cell = x * C + y
				local value = values and values[cell + 1] or 0
				if value == 1 and st.at[k][-(cell + 1)] then
					value = 3
				end
				rows[x + 1][tileY * C + y + 1] = value
			end
		end
	end
	for i = 1, C do
		print(table.concat(rows[i]))
	end
end
