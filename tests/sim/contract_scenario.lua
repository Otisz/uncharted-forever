-- luacheck: globals scenario
-- A tour with the real Shortest Path Forever and its walking maps.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("contract", scenario)

scenario("a route is accepted and held, and a discovery moves it on", { addons = Client.realAddons }, function(sim)
	local explored = Client.setUp(sim)
	local standAt = Client.enterWorld(sim, Client.SEARING_GORGE_IN_THE_WORLD)
	standAt(0.38, 0.30)
	sim:login()
	sim:advance(1)

	local function expectGoal(title, when)
		local journey = Client.awaitJourney(sim)
		assert(journey.goal.title == title, when .. ": heading to " .. journey.goal.title)
	end

	sim:slash("/uncharted")
	expectGoal("Gebiet 1442", "started")
	standAt(0.2495, 0.3595)
	sim:advance(5)
	expectGoal("Gebiet 1442", "standing on the stop")
	Client.discover(sim, explored, { 85, 30, 512, 512 })
	expectGoal("Gebiet 246", "discovered")
	Client.discover(sim, explored, { 250, 170, 512, 384 })
	expectGoal("Gebiet 1957", "discovered again, after a route of our own replaced the first")
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7", "after two discoveries")
	sim:slash("/uncharted")
	sim:advance(1)
	assert(not sim.G.ShortestPathForever.API.Active(), "stopping cancels the journey")
	Client.expectTracker(sim, nil, "stopped")
end)
