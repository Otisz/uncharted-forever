local _, ns = ...

local Planner = {}
ns.Planner = Planner

local ASPECT = 1.5 -- every zone map is half as wide again as it is high

local function distance(a, b)
	return math.sqrt(((a.x - b.x) * ASPECT) ^ 2 + (a.y - b.y) ^ 2)
end

-- Always on to the nearest stop left, in a straight line.
function Planner.Order(start, stops)
	local left, order, here = { unpack(stops) }, {}, start
	while #left > 0 do
		local nearest = 1
		for i = 2, #left do
			if distance(here, left[i]) < distance(here, left[nearest]) then
				nearest = i
			end
		end
		here = table.remove(left, nearest)
		order[#order + 1] = here
	end
	return order
end
