-- luacheck: globals scenario
-- How the player brings areas back that were set aside.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("bringback", scenario)

-- From the player's place at the west end the tour goes 1, 2, 3.
local IN_A_ROW = { { 0.3, 0.5 }, { 0.5, 0.5 }, { 0.7, 0.5 } }
local FIRST, SECOND, THIRD = { 10, 0, 9, 9 }, { 20, 0, 9, 9 }, { 30, 0, 9, 9 }

local function startGuided(sim)
	local explored = Client.setUp(sim)
	sim.world.player.x, sim.world.player.y = 0.1, 0.5
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	return explored
end

local function bringBack(sim, text)
	sim:click(assert(assert(Client.openBringBack(sim), "areas can be brought back")[text], "the menu lists " .. text))
end

scenario("an area brought back rejoins the tour", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	assert(not Client.openBringBack(sim), "there is nothing to bring back yet")
	Client.choose(sim, "Skip this area")
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	bringBack(sim, "Gebiet 1 (skipped)")
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
	assert(not Client.openBringBack(sim), "it is no longer listed")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario("an area brought back in combat rejoins after it", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.choose(sim, "Skip this area")
	sim:enterCombat()
	bringBack(sim, "Gebiet 1 (skipped)")
	sim:advance(1)
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	sim:leaveCombat()
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
end)

scenario("an area brought back while paused waits for the player to resume", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.choose(sim, "Skip this area")
	Client.choose(sim, "Pause")
	bringBack(sim, "Gebiet 1 (skipped)")
	sim:advance(3)
	assert(not sim.G.ShortestPathStandIn.route, "it stays paused")
	Client.choose(sim, "Resume")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
end)

scenario("clearing the route while an area rejoins pauses the expedition", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.choose(sim, "Skip this area")
	bringBack(sim, "Gebiet 1 (skipped)")
	sim.G.ShortestPathStandIn.Clear()
	sim:advance(3)
	assert(not sim.G.ShortestPathStandIn.route, "the route stays cleared")
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 0/3 | Paused", "cleared")
end)

scenario("discovering an area set aside takes it off the list", Client.scripted(IN_A_ROW), function(sim)
	local explored = startGuided(sim)
	Client.choose(sim, "Skip this area")
	Client.choose(sim, "Skip this area")
	Client.discover(sim, explored, FIRST)
	local rows = Client.openBringBack(sim)
	assert(rows["Gebiet 2 (skipped)"] and not rows["Gebiet 1 (skipped)"], "only the undiscovered one is listed")
	Client.expectTitles(sim, "Gebiet 3")
	Client.discover(sim, explored, SECOND)
	assert(not Client.openBringBack(sim), "then there is none")
	Client.discover(sim, explored, THIRD)
	assert(sim.chat[1]:find("is charted", 1, true), sim.chat[1])
end)

scenario("without an expedition the addon menu brings areas back", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	for _ = 1, 3 do
		Client.choose(sim, "Skip this area")
	end
	assert(not sim.G.ShortestPathStandIn.route, "the expedition is over")
	sim:input(sim.G.UnchartedForever_OnAddonCompartmentClick, "UnchartedForever", "RightButton")
	local rows = Client.menuRows(sim.G.ForeverCoreContextMenu)
	sim:click(assert(rows["Gebiet 2 (skipped)"], "the menu lists what is set aside here"))
	sim:advance(1)
	assert(not sim.G.ShortestPathStandIn.route, "bringing one back starts nothing")
	sim:input(sim.G.UnchartedForever_OnAddonCompartmentClick, "UnchartedForever", "LeftButton")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 2")
end)

scenario("while an area rejoins, guidance still moves on from the current one", Client.scripted(IN_A_ROW), function(sim)
	local explored = startGuided(sim)
	Client.choose(sim, "Skip this area")
	bringBack(sim, "Gebiet 1 (skipped)")
	sim.G.ShortestPathStandIn.loading = true
	sim:advance(1)
	sim.G.ShortestPathStandIn.loading = false
	Client.discover(sim, explored, SECOND)
	Client.expectTitles(sim, "Gebiet 3")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 3")
end)

scenario("while an area rejoins, the current one can still be skipped", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	Client.choose(sim, "Skip this area")
	bringBack(sim, "Gebiet 1 (skipped)")
	Client.choose(sim, "Skip this area")
	Client.expectTitles(sim, "Gebiet 3")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 3")
end)

scenario("a right-click with nothing set aside says so and stops nothing", Client.scripted(IN_A_ROW), function(sim)
	startGuided(sim)
	sim:input(sim.G.UnchartedForever_OnAddonCompartmentClick, "UnchartedForever", "RightButton")
	assert(#sim.chat == 1 and sim.chat[1]:find("No area is set aside", 1, true), "one line says so")
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
end)
