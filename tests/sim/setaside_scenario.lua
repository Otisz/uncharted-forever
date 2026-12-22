-- luacheck: globals scenario
-- Areas the player skips.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("setaside", scenario)

-- From the player's place at the west end the tour goes 1, 2, 3.
local IN_A_ROW = { { 0.3, 0.5 }, { 0.5, 0.5 }, { 0.7, 0.5 } }
local FIRST, SECOND, THIRD = { 10, 0, 9, 9 }, { 20, 0, 9, 9 }, { 30, 0, 9, 9 }

local function logIn(sim)
	local explored = Client.setUp(sim)
	sim.world.player.x, sim.world.player.y = 0.1, 0.5
	sim:login()
	sim:advance(3)
	return explored
end

local function startGuided(sim)
	local explored = logIn(sim)
	Client.start(sim)
	sim:advance(1)
	return explored
end

scenario("skipping the current area moves guidance on", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
	Client.choose(sim, "Skip this area")
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 0/3", "it stays undiscovered")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario(
	"an area discovered with the menu open is not skipped in the next one's place",
	Client.scripted(IN_A_ROW),
	function(sim)
		local explored = startGuided(sim)
		local skip = Client.openMenu(sim)["Skip this area"]
		Client.discover(sim, explored, FIRST)
		sim:click(skip)
		Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	end
)

scenario("an area skipped in combat is passed over after it", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	sim:enterCombat()
	Client.choose(sim, "Skip this area")
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
	sim:leaveCombat()
	sim:advance(1)
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
end)

scenario("there is no area to skip while paused", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.choose(sim, "Pause")
	assert(not Client.openMenu(sim)["Skip this area"], "the menu leaves it out")
end)

scenario(
	"a zone with only skipped areas left ends its tour without being called charted",
	Client.scripted(IN_A_ROW),
	function(sim)
		local explored = startGuided(sim)
		Client.choose(sim, "Skip this area")
		Client.discover(sim, explored, SECOND)
		Client.discover(sim, explored, THIRD)
		sim:advance(1)
		assert(not sim.G.ShortestPathStandIn.route, "the journey ends")
		Client.expectTracker(sim, nil, "with nothing left to tour")
		assert(#sim.chat == 1, "one line says so")
		assert(sim.chat[1]:find("in Sengende Schlucht are set aside", 1, true), sim.chat[1])
		sim:slash("/uncharted")
		assert(not sim.G.ShortestPathStandIn.route, "starting again finds nothing to tour")
		assert(sim.chat[2]:find("in Sengende Schlucht are set aside", 1, true), sim.chat[2])
	end
)
