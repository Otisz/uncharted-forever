-- luacheck: globals scenario
-- When an expedition waits, and that it continues by itself.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("waiting", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }
local TWO_STOPS = { { 0.3, 0.5 }, { 0.44, 0.5 } }
local ZONE = "Expedition | Sengende Schlucht 0/7"
local FIREWATCH_RIDGE = { 85, 30, 512, 512 } -- 1442, the first stop
local THE_CAULDRON = { 250, 170, 512, 384 } -- 246, the second

local function setUp(sim)
	local explored = Client.setUp(sim)
	sim.impl.IsInInstance = function()
		return sim.world.inDungeon == true, sim.world.inDungeon and "party" or "none"
	end
	sim:login()
	sim:advance(3)
	sim.impl.UnitIsDeadOrGhost = function()
		return sim.world.dead == true
	end
	return explored
end

local function startGuided(sim)
	local explored = setUp(sim)
	Client.start(sim)
	sim:advance(1)
	return explored
end

local function enterDungeon(sim)
	sim.world.inDungeon, sim.world.player.map = true, nil
	sim:event("PLAYER_ENTERING_WORLD", false, false)
end

local function leaveDungeon(sim, map)
	sim.world.inDungeon, sim.world.player.map = false, map
	sim:event("PLAYER_ENTERING_WORLD", false, false)
end

local function expectNoRoute(sim, when)
	assert(not sim.G.ShortestPathStandIn.route, "no journey " .. when)
end

scenario("discoveries in combat are sent once, when it ends", WITH_SHORTEST_PATH, function(sim)
	local explored = startGuided(sim)
	local before = sim.G.ShortestPathStandIn.sent
	sim:enterCombat()
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	Client.discover(sim, explored, THE_CAULDRON)
	sim:advance(2)
	assert(#Client.titles(sim) == 7, "the route is left as it was in combat")
	sim:leaveCombat()
	sim:advance(1)
	Client.expectTitles(sim, "Gebiet 1957, Gebiet 1444, Gebiet 1958, Gebiet 247, Gebiet 1959")
	assert(sim.G.ShortestPathStandIn.sent == before + 1, "only the latest route is sent")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario("a held route is dropped when guidance is lost", WITH_SHORTEST_PATH, function(sim)
	local explored = startGuided(sim)
	sim:enterCombat()
	Client.discover(sim, explored, FIREWATCH_RIDGE)
	sim.G.ShortestPathStandIn.Clear()
	sim:leaveCombat()
	sim:advance(3)
	expectNoRoute(sim, "after the fight")
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 1/7 | Paused", "cleared in combat")
end)

scenario("another addon first in line after combat keeps guidance", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim:runAs(
		"OtherAddon",
		[[
		local frame = CreateFrame("Frame")
		frame:RegisterEvent("PLAYER_REGEN_ENABLED")
		frame:SetScript("OnEvent", function()
			ShortestPathForever.API.NavigateRoute("OtherAddon", { { map = 1427, x = 0.5, y = 0.5, title = "Theirs" } })
		end)
	]]
	)
	sim:enterCombat()
	sim:slash("/uncharted")
	sim:leaveCombat()
	sim:advance(3)
	Client.expectTitles(sim, "Theirs")
	Client.expectTracker(sim, ZONE .. " | Paused", "overtaken")
end)

scenario("starting in combat says so and continues after it", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim:enterCombat()
	sim:slash("/uncharted")
	assert(#sim.chat == 1 and sim.chat[1]:find("when combat ends", 1, true), "one line, as the column can't draw")
	sim:advance(3)
	expectNoRoute(sim, "in combat")
	sim:leaveCombat()
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour is sent")
	Client.expectTracker(sim, ZONE, "guided")
end)

scenario("the section says when combat holds planning", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	Client.startSearching(sim)
	sim:advance(0.03)
	sim:enterCombat()
	Client.expectTracker(sim, ZONE .. " | Waiting for combat to end", "in combat")
	sim:leaveCombat()
	sim:advance(3)
	Client.expectTracker(sim, ZONE, "guided")
end)

scenario("resuming in combat waits for it to end", WITH_SHORTEST_PATH, function(sim)
	startGuided(sim)
	Client.choose(sim, "Pause")
	sim:advance(1)
	sim:enterCombat()
	Client.choose(sim, "Resume")
	sim:advance(1)
	Client.expectTracker(sim, ZONE .. " | Waiting for combat to end", "resumed in combat")
	sim:leaveCombat()
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour is sent")
end)

scenario("starting in a dungeon waits until the player leaves", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	enterDungeon(sim)
	sim:slash("/uncharted")
	sim:advance(3)
	expectNoRoute(sim, "in the dungeon")
	Client.expectTracker(sim, "Expedition | Waiting until you leave the instance", "in the dungeon")
	leaveDungeon(sim, nil) -- the client can take a moment to place the player
	sim:advance(1)
	expectNoRoute(sim, "without a place on the map")
	sim.world.player.map = Client.SEARING_GORGE
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the zone outside is toured")
	Client.expectTracker(sim, ZONE, "guided")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario("leaving the dungeon where nothing is left to discover ends it", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	enterDungeon(sim)
	sim:slash("/uncharted")
	sim.world.maps[1453] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	leaveDungeon(sim, 1453)
	sim:advance(1)
	assert(#sim.chat == 1 and sim.chat[1]:find("to guide you to in Sturmwind", 1, true), "one line says why")
	Client.expectTracker(sim, nil, "ended")
end)

scenario("an expedition waiting in a dungeon can be paused and stopped", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	enterDungeon(sim)
	sim:slash("/uncharted")
	sim:advance(1)
	Client.choose(sim, "Pause")
	leaveDungeon(sim, Client.SEARING_GORGE)
	sim:advance(3)
	expectNoRoute(sim, "while paused")
	Client.expectTracker(sim, "Expedition | Paused", "paused before it had a zone")
	Client.choose(sim, "Stop")
	sim:advance(1)
	Client.expectTracker(sim, nil, "stopped")
end)

scenario("the section says a tour waits while the player is in a dungeon", WITH_SHORTEST_PATH, function(sim)
	startGuided(sim)
	local sent = sim.G.ShortestPathStandIn.route
	enterDungeon(sim)
	sim:advance(1)
	Client.expectTracker(sim, ZONE .. " | Waiting until you leave the instance", "in the dungeon")
	leaveDungeon(sim, Client.SEARING_GORGE)
	sim:advance(1)
	Client.expectTracker(sim, ZONE, "outside")
	assert(sim.G.ShortestPathStandIn.route == sent, "the tour is the same")
end)

scenario("starting while Shortest Path is loading waits for it", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim.G.ShortestPathStandIn.loading = true
	sim:slash("/uncharted")
	sim:advance(2)
	expectNoRoute(sim, "while loading")
	Client.expectTracker(sim, ZONE .. " | Waiting for Shortest Path Forever", "while loading")
	sim.G.ShortestPathStandIn.loading = false
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour is sent once it has loaded")
	Client.expectTracker(sim, ZONE, "guided")
end)

scenario("another journey ending meanwhile does not pause it", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	Client.takeOver(sim)
	Client.startSearching(sim)
	sim.G.ShortestPathStandIn.Clear()
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour is sent")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario("dying while it waits does not pause it", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim:enterCombat()
	sim:slash("/uncharted")
	sim.world.dead = true
	sim:leaveCombat()
	sim:advance(3)
	expectNoRoute(sim, "while dead")
	Client.expectTracker(sim, ZONE .. " | Waiting until you are alive", "dead")
	sim.world.dead = false
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour is sent")
	Client.expectTracker(sim, ZONE, "alive again")
end)

scenario("another addon's journey reaching its next stop is no takeover", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim:runAs(
		"OtherAddon",
		[[
		ShortestPathForever.API.NavigateRoute("OtherAddon", {
			{ map = 1427, x = 0.5, y = 0.5, title = "Theirs" }, { map = 1427, x = 0.6, y = 0.5, title = "Next" },
		})
	]]
	)
	Client.startSearching(sim)
	sim.G.ShortestPathStandIn.Advance()
	sim:advance(3)
	assert(#Client.titles(sim) == 7, "the tour replaces it, as the player asked")
end)

scenario("starting in a dungeon fight names what it waits for", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	enterDungeon(sim)
	sim:enterCombat()
	sim:slash("/uncharted")
	assert(#sim.chat == 1 and sim.chat[1]:find("when you leave the instance", 1, true), "one line says so")
end)

scenario("resuming while Shortest Path still loads says so again", WITH_SHORTEST_PATH, function(sim)
	setUp(sim)
	sim.G.ShortestPathStandIn.loading = true
	sim:slash("/uncharted")
	sim:advance(1)
	Client.choose(sim, "Pause")
	sim:advance(1)
	Client.choose(sim, "Resume")
	sim:advance(1)
	Client.expectTracker(sim, ZONE .. " | Waiting for Shortest Path Forever", "resumed")
end)

-- From the west end 1 comes first, from the east end 2.
scenario("a player who walks on while it loads is planned for from there", Client.scripted(TWO_STOPS), function(sim)
	setUp(sim)
	sim.world.player.x, sim.world.player.y = 0.1, 0.5
	sim.G.ShortestPathStandIn.loading = true
	sim:slash("/uncharted")
	sim:advance(1)
	sim.world.player.x = 0.6
	sim.G.ShortestPathStandIn.loading = false
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 2, Gebiet 1")
end)
