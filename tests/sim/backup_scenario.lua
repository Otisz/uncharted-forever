-- luacheck: globals scenario
-- What happens when the player reaches a stop and nothing is discovered.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("backup", scenario)

-- From the player's place at the west end the tour goes 1, 2.
local TWO_AREAS = { { 0.3, 0.5, backups = { { 0.3, 0.6 }, { 0.3, 0.7 } } }, { 0.7, 0.5 } }

local function standAt(sim, x, y)
	sim.world.player.x, sim.world.player.y = x, y
end

local function startGuided(sim)
	local explored = Client.setUp(sim)
	standAt(sim, 0.1, 0.5)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	return explored
end

local function expectSpot(sim, title, x, y)
	local stop = assert(sim.G.ShortestPathStandIn.route, "a journey is under way").stops[1]
	assert(
		stop.title == title and stop.x == x and stop.y == y,
		("guided to %s at %g, %g"):format(stop.title, stop.x, stop.y)
	)
end

scenario("staying at a spot without a discovery moves guidance to the next", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	standAt(sim, 0.305, 0.5)
	sim:advance(2)
	expectSpot(sim, "Gebiet 1", 0.3, 0.5)
	sim:advance(6)
	expectSpot(sim, "Gebiet 1", 0.3, 0.6)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
	assert(#sim.chat == 0, "nothing needs saying")
	sim:advance(20)
	expectSpot(sim, "Gebiet 1", 0.3, 0.6)
end)

scenario("every spot failing sets the area aside and names it", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	for _, y in ipairs({ 0.5, 0.6 }) do
		standAt(sim, 0.3, y)
		sim:advance(7)
	end
	assert(#sim.chat == 0, "nothing is said while a spot is left")
	standAt(sim, 0.3, 0.7)
	sim:advance(7)
	Client.expectTitles(sim, "Gebiet 2")
	assert(#sim.chat == 1, "one line says so")
	assert(sim.chat[1]:find("Gebiet 1", 1, true) and sim.chat[1]:find("Sengende Schlucht", 1, true), sim.chat[1])
	assert(Client.openBringBack(sim)["Gebiet 1 (no discovery there)"], "the menu gives the reason")
end)

scenario("passing through a spot does not move guidance on", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	for _ = 1, 3 do
		standAt(sim, 0.3, 0.5)
		sim:advance(3)
		standAt(sim, 0.33, 0.5) -- 30 yards off
		sim:advance(1)
	end
	sim:advance(4)
	expectSpot(sim, "Gebiet 1", 0.3, 0.5)
end)

scenario("a discovery at a backup spot completes the stop", Client.scripted(TWO_AREAS), function(sim)
	local explored = startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:advance(7)
	Client.discover(sim, explored, { 10, 0, 9, 9 })
	expectSpot(sim, "Gebiet 2", 0.7, 0.5)
	Client.expectTitles(sim, "Gebiet 2")
	assert(#sim.chat == 0, "nothing needs saying")
end)

scenario("an area brought back starts again from its main spot", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:advance(7)
	expectSpot(sim, "Gebiet 1", 0.3, 0.6)
	Client.choose(sim, "Skip this area")
	sim:click(Client.openBringBack(sim)["Gebiet 1 (skipped)"])
	sim:advance(2)
	expectSpot(sim, "Gebiet 1", 0.3, 0.5)
end)

scenario("an area brought back while paused starts from its main spot too", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:advance(7)
	Client.choose(sim, "Skip this area")
	Client.choose(sim, "Pause")
	sim:click(Client.openBringBack(sim)["Gebiet 1 (skipped)"])
	Client.choose(sim, "Resume")
	sim:advance(2)
	expectSpot(sim, "Gebiet 1", 0.3, 0.5)
end)

scenario("spots tried in vain are not tried again after a pause", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:advance(7)
	Client.choose(sim, "Pause")
	Client.choose(sim, "Resume")
	sim:advance(2)
	expectSpot(sim, "Gebiet 1", 0.3, 0.6)
end)

scenario("the last area's spots all failing ends the tour", Client.scripted({ { 0.3, 0.5 } }), function(sim)
	startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:advance(7)
	assert(not sim.G.ShortestPathStandIn.route, "the journey ends")
	assert(#sim.chat == 2, "the area is named, then the zone")
	assert(sim.chat[1]:find("Gebiet 1", 1, true), sim.chat[1])
	assert(sim.chat[2]:find("in Sengende Schlucht are set aside", 1, true), sim.chat[2])
end)

scenario("time at a spot in combat or dead does not count", Client.scripted(TWO_AREAS), function(sim)
	startGuided(sim)
	standAt(sim, 0.3, 0.5)
	sim:enterCombat()
	sim:advance(7)
	sim.impl.UnitIsDeadOrGhost = function()
		return true
	end
	sim:leaveCombat()
	sim:advance(7)
	sim.impl.UnitIsDeadOrGhost = function()
		return false
	end
	sim:advance(3)
	expectSpot(sim, "Gebiet 1", 0.3, 0.5)
	sim:advance(4)
	expectSpot(sim, "Gebiet 1", 0.3, 0.6)
end)

-- Counts calls because a check left running costs frame time but shows nothing to the player.
scenario("the player's place is only looked up while guided to a stop", Client.scripted(TWO_AREAS), function(sim)
	local lookups = 0
	startGuided(sim)
	sim.impl["C_Map.GetPlayerMapPosition"] = function()
		if debug.traceback():find("UnchartedForever/", 1, true) then -- the client's minimap asks too
			lookups = lookups + 1
		end
		return sim.G.CreateVector2D(0.1, 0.5)
	end
	local function during(seconds)
		lookups = 0
		sim:advance(seconds)
		return lookups
	end
	assert(during(2) > 0, "guided, it is checked")
	Client.choose(sim, "Pause")
	assert(during(2) == 0, "not while paused")
	Client.choose(sim, "Resume")
	sim:advance(2)
	assert(during(2) > 0, "resumed, it is checked again")
	sim.G.ShortestPathStandIn.Clear()
	sim:advance(1)
	assert(during(2) == 0, "not after guidance is lost")
	sim:slash("/uncharted")
	assert(during(2) == 0, "not once stopped")
end)

-- The map place made up for another continent is the middle of the zone.
scenario("another continent is never at a spot", Client.scripted({ { 0.5, 0.5 }, { 0.7, 0.5 } }), function(sim)
	startGuided(sim)
	sim.world.maps[1411] = { name = "Durotar", parent = 1414, mapType = 3 }
	sim.world.player.map = 1411
	sim.impl["C_Map.GetPlayerMapPosition"] = function(map)
		return map == 1411 and sim.G.CreateVector2D(0.5, 0.5) or nil
	end
	sim.impl["C_Map.GetWorldPosFromMapPos"] = function(map, position)
		local x, y = position:GetXY()
		return map == 1411 and 1 or 0, sim.G.CreateVector2D(-1000 * y, -1000 * x)
	end
	sim:advance(7)
	expectSpot(sim, "Gebiet 1", 0.5, 0.5)
end)

scenario(
	"an area failing while another rejoins is named once",
	Client.scripted({ { 0.3, 0.5 }, { 0.7, 0.5 } }),
	function(sim)
		startGuided(sim)
		Client.choose(sim, "Skip this area")
		sim.G.ShortestPathStandIn.loading = true
		sim:click(Client.openBringBack(sim)["Gebiet 1 (skipped)"])
		standAt(sim, 0.7, 0.5)
		sim:advance(13)
		assert(#sim.chat == 1 and sim.chat[1]:find("Gebiet 2", 1, true), "one line names it")
		sim.G.ShortestPathStandIn.loading = false
		sim:advance(2)
		Client.expectTitles(sim, "Gebiet 1")
	end
)
