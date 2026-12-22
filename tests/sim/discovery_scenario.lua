-- luacheck: globals scenario
-- What discoveries do to an expedition under way, against a stand-in for Shortest Path's public API.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("discovery", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

local FIREWATCH_RIDGE = { 85, 30, 512, 512 } -- 1442, the first stop from where the player starts
local TANNER_CAMP = { 545, 407, 320, 256 } -- 1958
local EVERY_AREA_BUT_FIREWATCH_RIDGE = {
	{ 250, 170, 512, 384 },
	{ 494, 300, 320, 256 },
	{ 247, 388, 384, 280 },
	{ 77, 366, 288, 256 },
	{ 422, 8, 512, 384 },
	TANNER_CAMP,
}

scenario("discovering the current area moves guidance to the next stop", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	Client.expectTitles(sim, "Gebiet 246, Gebiet 1444, Gebiet 1958, Gebiet 247, Gebiet 1959, Gebiet 1957")
	for _, stop in ipairs(sim.G.ShortestPathStandIn.route.stops) do
		assert(stop.hold == true and stop.map == Client.SEARING_GORGE, stop.title .. " is still held in the zone")
	end
end)

scenario("an area discovered early drops out and the rest keep their order", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	sim.world.player.x, sim.world.player.y = 0.72, 0.21 -- beside 1959, so planning again would reorder
	Client.discover(sim, explored, TANNER_CAMP)
	Client.expectTitles(sim, "Gebiet 1442, Gebiet 246, Gebiet 1444, Gebiet 247, Gebiet 1959, Gebiet 1957")
end)

scenario("reaching a stop without discovering its area does not move guidance on", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	local sent = sim.G.ShortestPathStandIn.route
	sim.world.player.x, sim.world.player.y = 0.2495, 0.3595
	sim:event("MAP_EXPLORATION_UPDATED")
	sim:advance(5)
	assert(sim.G.ShortestPathStandIn.route == sent, "the route is left as it was")
end)

scenario("the last discovery ends the expedition and says the zone is charted", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	for i, area in ipairs(EVERY_AREA_BUT_FIREWATCH_RIDGE) do
		explored[i] = Client.overlay(unpack(area))
	end
	sim:login()
	sim:slash("/uncharted")
	Client.expectTitles(sim, "Gebiet 1442")
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	assert(sim.G.ShortestPathStandIn.route == nil, "the journey ends")
	assert(#sim.chat == 1 and sim.chat[1]:find("Sengende Schlucht is charted", 1, true), "one line names the zone")
	sim:event("MAP_EXPLORATION_UPDATED")
	assert(#sim.chat == 1, "it is said once")
	sim:slash("/uncharted")
	assert(sim.chat[2]:find("no undiscovered areas", 1, true), "the command starts afresh")
end)

scenario("a discovery takes nothing back from another addon's journey", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	Client.takeOver(sim)
	Client.discover(sim, explored, TANNER_CAMP)
	Client.expectTitles(sim, "Theirs")
end)

scenario("a discovery after the player cleared the journey starts nothing", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	sim.G.ShortestPathStandIn.Clear()
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	assert(sim.G.ShortestPathStandIn.route == nil, "the journey stays cleared")
end)

scenario("the expedition still stops with one command after a discovery", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	Client.discover(sim, explored, TANNER_CAMP)
	Client.expectTitles(sim, "Gebiet 246, Gebiet 1444, Gebiet 247, Gebiet 1959, Gebiet 1957")
	sim:slash("/uncharted")
	assert(sim.G.ShortestPathStandIn.route == nil, "the journey is cancelled")
end)

scenario("discoveries in another zone leave the tour alone and count there later", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	local moonglade, there = 1450, {}
	sim.world.maps[moonglade] = { name = "Mondlichtung", parent = 1414, mapType = 3 }
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function(map)
		return map == Client.SEARING_GORGE and explored or map == moonglade and there or nil
	end
	sim:login()
	sim:slash("/uncharted")
	local sent = sim.G.ShortestPathStandIn.route
	sim.world.player.map = moonglade
	Client.discover(sim, there, { 244, 89, 576, 512 })
	assert(sim.G.ShortestPathStandIn.route == sent, "Searing Gorge's tour goes on")
	sim:slash("/uncharted")
	sim:slash("/uncharted")
	assert(sim.G.ShortestPathStandIn.route == nil, "Moonglade has nothing left to tour")
	assert(sim.chat[#sim.chat]:find("no undiscovered areas to guide you to in Mondlichtung", 1, true), "and it says so")
end)

scenario("a discovery Shortest Path refuses to act on is sent with the next one", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:slash("/uncharted")
	sim:enterCombat()
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	sim:leaveCombat()
	sim:event("MAP_EXPLORATION_UPDATED")
	Client.expectTitles(sim, "Gebiet 246, Gebiet 1444, Gebiet 1958, Gebiet 247, Gebiet 1959, Gebiet 1957")
end)

scenario("a zone keeping an area no stop can discover is not called charted", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	local azshara, explored = 1447, {}
	sim.world.maps[azshara] = { name = "Azshara", parent = 1414, mapType = 3 }
	sim.world.player.map = azshara
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function()
		return explored
	end
	sim:login()
	sim:slash("/uncharted")
	for key in io.open("Data/Areas.lua"):read("*a"):match("%[1447%] = (%b{})"):gmatch('%["([%d:]+)"%]') do
		if key ~= "250:106:256:288" then -- Timbermaw Hold
			local x, y, width, height = key:match("(%d+):(%d+):(%d+):(%d+)")
			explored[#explored + 1] = Client.overlay(tonumber(x), tonumber(y), tonumber(width), tonumber(height))
		end
	end
	sim:event("MAP_EXPLORATION_UPDATED")
	assert(sim.G.ShortestPathStandIn.route == nil, "the journey ends")
	assert(#sim.chat == 1, "one line says so")
	assert(not sim.chat[1]:find("is charted", 1, true), sim.chat[1])
	assert(sim.chat[1]:find("in Azshara", 1, true), sim.chat[1])
end)
