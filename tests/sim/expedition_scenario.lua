-- luacheck: globals scenario
-- Starting and stopping an expedition with /uncharted, against a stand-in for Shortest Path's public API.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("expedition", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

local function expectTitles(sim, expected)
	local got = table.concat(Client.titles(sim), ", ")
	assert(got == expected, ("stops sent: %s; expected: %s"):format(got, expected))
end

scenario("starting sends one held stop per undiscovered area, nearest next", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	expectTitles(sim, "Gebiet 1442, Gebiet 246, Gebiet 1444, Gebiet 1958, Gebiet 247, Gebiet 1959, Gebiet 1957")
	local route = sim.G.ShortestPathStandIn.route
	assert(route.owner == "UnchartedForever", route.owner)
	for _, stop in ipairs(route.stops) do
		assert(stop.hold == true and stop.map == Client.SEARING_GORGE, stop.title .. " is held in the zone")
	end
end)

scenario("areas this character discovered are left out, even a pixel or two off", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	explored[1] = Client.overlay(250, 170, 512, 384) -- The Cauldron
	explored[2] = Client.overlay(86, 28, 512, 512) -- Firewatch Ridge, off by 1 and 2
	explored[3] = Client.overlay(548, 407, 320, 256) -- Tanner Camp, off by 3, so another overlay
	sim:login()
	sim:slash("/uncharted")
	expectTitles(sim, "Gebiet 1444, Gebiet 1958, Gebiet 247, Gebiet 1959, Gebiet 1957")
end)

scenario("the same command stops the expedition", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	sim:slash("/uncharted")
	assert(sim.G.ShortestPathStandIn.route == nil, "the journey is cancelled")
	sim:slash("/uncharted")
	assert(#Client.titles(sim) == 7, "it starts again")
end)

scenario("the addon menu starts and stops too", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:input(sim.G.UnchartedForever_OnAddonCompartmentClick)
	assert(#Client.titles(sim) == 7, "the menu starts it")
	sim:input(sim.G.UnchartedForever_OnAddonCompartmentClick)
	assert(sim.G.ShortestPathStandIn.route == nil, "the menu stops it")
end)

scenario("stopping leaves another addon's journey alone", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	sim:runAs(
		"OtherAddon",
		[[
		ShortestPathForever.API.NavigateRoute("OtherAddon", { { map = 1427, x = 0.5, y = 0.5, title = "Theirs" } })
	]]
	)
	sim:slash("/uncharted")
	expectTitles(sim, "Theirs")
end)

scenario("nothing starts until the player asks", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:event("ZONE_CHANGED_NEW_AREA")
	sim:event("MAP_EXPLORATION_UPDATED")
	sim:advance(5)
	assert(sim.G.ShortestPathStandIn.route == nil, "no journey after login")
end)

scenario("starting in a cave with its own map tours the zone around it", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim.world.maps[9999] = { name = "Höhle", parent = Client.SEARING_GORGE, mapType = 5 }
	sim.world.player.map = 9999
	sim.impl["C_Map.GetPlayerMapPosition"] = function(map)
		return map == Client.SEARING_GORGE and sim.G.CreateVector2D(0.38, 0.30) or nil
	end
	sim:login()
	sim:slash("/uncharted")
	assert(#Client.titles(sim) == 7, "the zone's areas are toured")
end)
