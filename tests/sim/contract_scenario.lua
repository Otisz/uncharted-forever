-- luacheck: globals scenario
-- The one scenario with the real Shortest Path Forever, to catch a stand-in that has drifted from it.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("contract", scenario)
local WITH_THE_REAL_SHORTEST_PATH = {
	addons = {
		{ os.getenv("FOREVER_CORE") or "../forever-core", "ForeverCore" },
		{ os.getenv("SHORTEST_PATH_FOREVER") or "../shortest-path-forever", "ShortestPathForever" },
	},
}

-- Searing Gorge's edges in the world, in yards: Shortest Path measures there, not on the map.
local NORTH, SOUTH, WEST, EAST = -6100, -7587, -323, -2554

local function world(x, y)
	return NORTH + (SOUTH - NORTH) * y, WEST + (EAST - WEST) * x
end

local function standAt(sim, x, y)
	local player = sim.world.player
	player.x, player.y, player.instance = x, y, 0
	player.worldY, player.worldX = world(x, y) -- the simulator's names for UnitPosition's first and second answer
end

scenario("a route is accepted and held, and a discovery moves it on", WITH_THE_REAL_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim.impl["C_Map.GetWorldPosFromMapPos"] = function(_, position)
		return 0, sim.G.CreateVector2D(world(position:GetXY()))
	end
	sim.impl["C_Map.GetMapPosFromWorldPos"] = function(_, position)
		local north, west = position:GetXY()
		local x, y = (west - WEST) / (EAST - WEST), (north - NORTH) / (SOUTH - NORTH)
		return Client.SEARING_GORGE, sim.G.CreateVector2D(x, y)
	end
	standAt(sim, 0.38, 0.30)
	sim:login()
	sim:advance(1)
	local API = sim.G.ShortestPathForever.API

	local function expectGoal(title, when)
		local journey, reason = API.Journey()
		assert(journey, when .. ": no journey: " .. tostring(reason))
		assert(journey.owner == "UnchartedForever", when .. ": owned by " .. tostring(journey.owner))
		assert(journey.goal.title == title, when .. ": heading to " .. journey.goal.title)
	end

	sim:slash("/uncharted")
	sim:advance(5)
	expectGoal("Gebiet 1442", "started")
	standAt(sim, 0.2495, 0.3595)
	sim:advance(5)
	expectGoal("Gebiet 1442", "standing on the stop")
	Client.discover(sim, explored, { 85, 30, 512, 512 })
	sim:advance(2)
	expectGoal("Gebiet 246", "discovered")
	Client.discover(sim, explored, { 250, 170, 512, 384 })
	sim:advance(2)
	expectGoal("Gebiet 1957", "discovered again, after a route of our own replaced the first")
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7", "after two discoveries")
	sim:slash("/uncharted")
	sim:advance(1)
	assert(not API.Active(), "stopping cancels the journey")
	Client.expectTracker(sim, nil, "stopped")
	sim:slash("/uncharted")
	sim:advance(5)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7", "started again")
	sim:slash("/path clear")
	sim:advance(1)
	assert(not API.Active(), "the player cleared the journey")
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7 | Paused", "cleared in Shortest Path")
	Client.choose(sim, "Resume")
	sim:advance(5)
	expectGoal("Gebiet 1957", "resumed")
	Client.takeOver(sim)
	sim:advance(5)
	assert(API.Journey().owner == "OtherAddon", "the other journey goes on")
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7 | Paused", "taken over")
end)
