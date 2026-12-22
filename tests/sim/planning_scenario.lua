-- luacheck: globals scenario
-- The order a tour is planned in, against a stand-in for Shortest Path's public API.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("planning", scenario)

local function standAt(sim, x, y)
	sim.world.player.x, sim.world.player.y = x, y
end

-- The searches started so far, as the index of the stop each one went to.
local function measured(sim, stops)
	local indexes = {}
	for i, search in ipairs(sim.G.ShortestPathStandIn.measured) do
		for index, stop in ipairs(stops) do
			if search.target.x == stop[1] and search.target.y == stop[2] then
				indexes[i] = index
			end
		end
	end
	return table.concat(indexes, ", ")
end

-- On one line, with the player at 0.5: nearest next goes 3, 2, 1, 4 for 750 yards, and this order takes 650.
local ON_A_LINE = { { 0.3, 0.5 }, { 0.44, 0.5 }, { 0.55, 0.5 }, { 0.75, 0.5 } }
local LINE_ORDER = "Gebiet 2, Gebiet 1, Gebiet 3, Gebiet 4"

scenario("the tour is the shortest way round, not nearest next", Client.scripted(ON_A_LINE), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.5, 0.5)
	sim:login()
	Client.start(sim)
	Client.expectTitles(sim, LINE_ORDER)
end)

-- 1 and 2 face each other across a river that is only crossed far to the east, by 3 and 4.
local RIVER = { { 0.3, 0.45 }, { 0.3, 0.55 }, { 0.5, 0.45 }, { 0.5, 0.55 } }
local RIVER_WALKS = {
	{ 0, 500, 200, 300 },
	{ 500, 0, 300, 200 },
	{ 200, 300, 0, 100 },
	{ 300, 200, 100, 0 },
}

scenario("areas close by but far on foot are kept apart", Client.scripted(RIVER, RIVER_WALKS), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.1, 0.44)
	sim.G.ShortestPathStandIn = {
		walk = function(target)
			return target.y == 0.45 and 210 or 900
		end,
	}
	sim:login()
	Client.start(sim)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 3, Gebiet 4, Gebiet 2")
end)

-- Walked the other way round, each of these takes far longer.
local ONE_WAY = { { 0.5, 0.4 }, { 0.5, 0.6 }, { 0.6, 0.5 } }
local ONE_WAY_WALKS = { { 0, 900, 200 }, { 400, 0, 900 }, { 900, 250, 0 } }

scenario("a walk counts in the direction it is made", Client.scripted(ONE_WAY, ONE_WAY_WALKS), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.4, 0.5)
	sim:login()
	Client.start(sim)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 3, Gebiet 2")
end)

-- From the player at 0.5 the way to 1 is a long one round, which only measuring it shows.
local EITHER_SIDE = { { 0.4, 0.5 }, { 0.62, 0.5 }, { 0.7, 0.6 } }

scenario("only stops the plan visits first are measured", Client.scripted(EITHER_SIDE), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.5, 0.5)
	sim.G.ShortestPathStandIn = {
		walk = function(target)
			return target.x == 0.4 and 800 or target.x == 0.62 and 120 or 224
		end,
	}
	sim:login()
	Client.start(sim)
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3, Gebiet 1")
	assert(measured(sim, EITHER_SIDE) == "1, 2", "measured: " .. measured(sim, EITHER_SIDE))
	assert(sim.G.ShortestPathStandIn.measured[1].from == "player", "from where the player stands, floor included")
end)

local NO_WALKS = { { 0, false, false, false }, { false, 0, false, false }, { false, false, 0, false }, {} }
NO_WALKS[4] = { false, false, false, 0 }

scenario(
	"without a walk the straight line counts and no area drops out",
	Client.scripted(ON_A_LINE, NO_WALKS),
	function(sim)
		Client.setUp(sim)
		standAt(sim, 0.5, 0.5)
		sim:login()
		Client.start(sim)
		Client.expectTitles(sim, LINE_ORDER)
	end
)

scenario("on an unknown floor the walk is measured from the map point", Client.scripted(ON_A_LINE), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.5, 0.5)
	sim.G.ShortestPathStandIn = {
		refuseWalk = function(from)
			return from == "player" and "floor"
		end,
	}
	sim:login()
	Client.start(sim)
	local from = sim.G.ShortestPathStandIn.measured[1].from
	assert(from.map == Client.SEARING_GORGE and from.x == 0.5 and from.y == 0.5, "from the player's place on the map")
end)

scenario("a refused walk leaves the straight line", Client.scripted(ON_A_LINE), function(sim)
	Client.setUp(sim)
	standAt(sim, 0.5, 0.5)
	sim.G.ShortestPathStandIn = {
		refuseWalk = function()
			return "unavailable"
		end,
	}
	sim:login()
	Client.start(sim)
	Client.expectTitles(sim, LINE_ORDER)
end)
