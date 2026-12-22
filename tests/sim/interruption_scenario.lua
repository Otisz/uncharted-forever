-- luacheck: globals scenario
-- What stops, holds or changes the planning of a tour.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("interruption", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }
local TWO_STOPS = { { 0.3, 0.5 }, { 0.44, 0.5 } }

scenario("planning waits while Shortest Path is loading", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	local loading = true
	sim.G.ShortestPathStandIn = {
		refuseWalk = function()
			return loading and "loading"
		end,
	}
	sim:login()
	sim:slash("/uncharted")
	sim:advance(2)
	assert(not sim.G.ShortestPathStandIn.route, "nothing is sent yet")
	loading = false
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "the tour is sent once it has loaded")
end)

-- Types /uncharted and stops the clock while the first walk is being searched.
local function startSearching(sim)
	sim.G.SlashCmdList.UNCHARTEDFOREVER()
	for _ = 1, 100 do
		if sim.G.ShortestPathStandIn.searching then
			return
		end
		sim:advance(0.01)
	end
	error("no walk was searched")
end

scenario("stopping while planning cancels the search and nothing starts", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	startSearching(sim)
	sim:slash("/uncharted")
	assert(not sim.G.ShortestPathStandIn.searching, "the search is cancelled")
	local searches = #sim.G.ShortestPathStandIn.measured
	sim:advance(5)
	assert(#sim.G.ShortestPathStandIn.measured == searches, "no other search starts")
	assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
	assert(#sim.chat == 0, "nothing is said")
	Client.start(sim)
	assert(#Client.titles(sim) == 7, "it can start again")
end)

scenario("planning again after a cleared journey can be stopped too", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	Client.start(sim)
	sim.G.ShortestPathStandIn.Clear()
	startSearching(sim)
	sim:slash("/uncharted")
	sim:advance(5)
	assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
end)

scenario("planning interrupted by combat finishes after it", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	startSearching(sim)
	sim:enterCombat()
	sim:advance(5)
	assert(not sim.G.ShortestPathStandIn.route, "nothing is sent in combat")
	sim:leaveCombat()
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "the tour is sent after it")
	assert(#sim.chat == 0, "and nothing needs saying")
end)

scenario("combat before the first search holds planning too", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:input(sim.G.SlashCmdList.UNCHARTEDFOREVER)
	sim:enterCombat()
	sim:advance(5)
	assert(#sim.G.ShortestPathStandIn.measured == 0, "no search starts in combat")
	sim:leaveCombat()
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "the tour is sent after it")
end)

scenario("an area discovered while planning is left out", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	startSearching(sim)
	Client.discover(sim, explored, { 545, 407, 320, 256 }) -- 1958
	sim:advance(2)
	local titles = table.concat(Client.titles(sim), ", ")
	assert(#Client.titles(sim) == 6 and not titles:find("1958", 1, true), titles)
end)

scenario("discovering the last area while planning ends the expedition", Client.scripted(TWO_STOPS), function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	startSearching(sim)
	for i = 1, #TWO_STOPS do
		explored[i] = Client.overlay(i * 10, 0, 9, 9)
	end
	sim:advance(2)
	assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
	assert(#sim.chat == 1 and sim.chat[1]:find("is charted", 1, true), "one line says why")
end)

scenario("turning Journeys off while planning is explained", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	startSearching(sim)
	sim.G.ShortestPathStandIn.TurnJourneysOff()
	sim:advance(2)
	assert(#sim.chat == 1 and sim.chat[1]:find("Enable journeys", 1, true), "one line says how to fix it")
	assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
end)

-- From the west end 1 comes first, from the east end 2.
for _, moment in ipairs({ "before", "during" }) do
	local title = "a fight " .. moment .. " the first search that moves the player moves the tour's start"
	scenario(title, Client.scripted(TWO_STOPS), function(sim)
		Client.setUp(sim)
		sim.world.player.x, sim.world.player.y = 0.1, 0.5
		sim:login()
		if moment == "before" then
			sim:input(sim.G.SlashCmdList.UNCHARTEDFOREVER)
		else
			startSearching(sim)
		end
		sim:enterCombat()
		sim.world.player.x = 0.6
		sim:leaveCombat()
		sim:advance(2)
		Client.expectTitles(sim, "Gebiet 2, Gebiet 1")
	end)
end

scenario("a journey started while planning is left alone", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	startSearching(sim)
	Client.takeOver(sim)
	sim:advance(2)
	Client.expectTitles(sim, "Theirs")
	assert(#sim.chat == 1 and sim.chat[1]:find("Another journey", 1, true), "one line says why")
	sim:slash("/uncharted")
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "asking again takes over")
end)

scenario("a journey under way before the player asked is replaced", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	Client.takeOver(sim)
	sim:slash("/uncharted")
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "the tour takes over")
end)
