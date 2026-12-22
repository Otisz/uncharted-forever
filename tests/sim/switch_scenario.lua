-- luacheck: globals scenario
-- An expedition keeps to its zone while the player is elsewhere, and switches only when they ask.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("switch", scenario)

local STEPPES, BADLANDS, STORMWIND = 1428, 1418, 1453
local TWO = { { 0.3, 0.5 }, { 0.5, 0.5 } }
local ONLY_CAPITAL = { { 0.3, 0.5, faction = "Alliance" } }
local AROUND = { [STEPPES] = { stops = TWO }, [BADLANDS] = { stops = ONLY_CAPITAL } }
local CHART = "Chart this zone instead"
local HOME = "Expedition | Sengende Schlucht 0/2"

-- Guided through Searing Gorge from its west end, as a Horde character.
local function startGuided(sim)
	local explored = Client.setUp(sim)
	local player = sim.world.player
	player.x, player.y, player.faction = 0.1, 0.5, "Horde"
	sim.world.maps[STORMWIND] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	return explored
end

local function goTo(sim, map, x)
	local player = sim.world.player
	player.map, player.x = map, x or player.x
	sim:event("ZONE_CHANGED_NEW_AREA")
	sim:advance(1)
end

local function offered(sim)
	local row = Client.openMenu(sim)[CHART]
	sim:pressEscape()
	return row ~= nil
end

scenario("leaving the zone changes neither the tour nor the section", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	local sent = sim.G.ShortestPathStandIn.sent
	goTo(sim, STEPPES)
	sim:event("PLAYER_ENTERING_WORLD") -- as after a Hearthstone
	sim:event("MAP_EXPLORATION_UPDATED")
	sim:advance(10)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
	assert(sim.G.ShortestPathStandIn.sent == sent, "no other route is sent")
	Client.expectTracker(sim, HOME, "in another zone")
end)

scenario("only another zone with areas to tour is offered", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	assert(not offered(sim), "not in the expedition's own zone")
	goTo(sim, STEPPES)
	assert(offered(sim), "in a zone with undiscovered areas")
	goTo(sim, BADLANDS)
	assert(not offered(sim), "not where every area is set aside")
	goTo(sim, STORMWIND)
	assert(not offered(sim), "not in a city without areas")
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function(map)
		return map == STEPPES and { Client.overlay(10, 0, 9, 9), Client.overlay(20, 0, 9, 9) } or nil
	end
	goTo(sim, STEPPES)
	assert(not offered(sim), "not in a charted zone")
end)

-- From the west end 1 comes first, from the east end 2.
scenario("choosing it tours that zone from where the player stands", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	goTo(sim, STEPPES, 0.7)
	Client.choose(sim, CHART)
	assert(not sim.G.ShortestPathStandIn.route, "the old tour ends at once")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142802, Gebiet 142801")
	assert(sim.G.ShortestPathStandIn.route.stops[1].map == STEPPES, "the stops are on that zone's map")
	Client.expectTracker(sim, "Expedition | Zone 1428 0/2", "switched")
	assert(#sim.chat == 0, "the player chose the zone, so no line names it")
	assert(not offered(sim), "it is the expedition's own zone now")
	goTo(sim, Client.SEARING_GORGE)
	assert(offered(sim), "the way back is offered")
end)

scenario("choosing it while paused takes guidance back", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	Client.takeOver(sim)
	goTo(sim, STEPPES)
	Client.choose(sim, CHART)
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142801, Gebiet 142802")
	Client.expectTracker(sim, "Expedition | Zone 1428 0/2", "switched while paused")
end)

scenario("chosen in combat it is planned when combat ends", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	goTo(sim, STEPPES)
	sim:enterCombat()
	Client.choose(sim, CHART)
	sim:advance(1)
	assert(not sim.G.ShortestPathStandIn.route, "nothing is sent in combat")
	Client.expectTracker(sim, "Expedition | Zone 1428 0/2", "in combat, where the column takes no new line")
	assert(#sim.chat == 1 and sim.chat[1]:find("when combat ends", 1, true), "so one chat line says why")
	sim:leaveCombat()
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142801, Gebiet 142802")
end)

scenario("chosen while a tour is planned it replaces that plan", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	Client.choose(sim, "Pause")
	sim.world.player.map = STEPPES
	Client.choose(sim, "Resume")
	Client.choose(sim, CHART)
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142801, Gebiet 142802")
	assert(sim.G.ShortestPathStandIn.route.stops[1].map == STEPPES, "in the zone chosen last")
end)

scenario("chosen after flying on it does nothing", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	goTo(sim, STEPPES)
	local row = Client.openMenu(sim)[CHART]
	sim.world.player.map = BADLANDS
	sim:click(row)
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
end)

scenario("inside a dungeon it is not offered", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	sim.world.maps[242] = { name = "Schwarzfelstiefen", parent = STEPPES, mapType = 4 }
	sim.impl["IsInInstance"] = function()
		return true, "party"
	end
	goTo(sim, 242)
	assert(not offered(sim), "a dungeon lies in the zone but is not part of it")
end)

scenario("with journeys turned off choosing it says so", Client.scripted(TWO, nil, AROUND), function(sim)
	startGuided(sim)
	goTo(sim, STEPPES)
	sim.G.ShortestPathStandIn.TurnJourneysOff()
	sim:advance(1)
	Client.choose(sim, CHART)
	sim:advance(3)
	assert(#sim.chat == 1 and sim.chat[1]:find("Journeys are off", 1, true), "one line says why")
	Client.expectTracker(sim, HOME .. " | Paused", "not switched")
end)
