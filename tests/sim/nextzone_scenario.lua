-- luacheck: globals scenario
-- Where an expedition goes when a tour has no stops left.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("nextzone", scenario)

local STEPPES, BADLANDS, DUROTAR, HYJAL, STORMWIND = 1428, 1418, 1411, 2482, 1453
local ONE = { { 0.3, 0.5 } }
local TWO = { { 0.3, 0.5 }, { 0.5, 0.5 } }
local ONLY_AREA = { 10, 0, 9, 9 }

-- Seconds to each zone, none to one left out.
local function travelTimes(seconds)
	return function(map)
		return seconds[map]
	end
end

-- A level 40 Horde character in Searing Gorge.
local function logIn(sim, standIn)
	local explored = Client.setUp(sim)
	local player = sim.world.player
	player.x, player.y, player.level, player.faction = 0.1, 0.5, 40, "Horde"
	sim.G.ShortestPathStandIn = standIn
	sim:login()
	sim:advance(3)
	return explored
end

-- Starts, and discovers the one area of Searing Gorge. The zones after standIn are on another continent.
local function chartZone(sim, standIn, ...)
	local explored = logIn(sim, standIn)
	if ... then
		Client.putOverseas(sim, ...)
	end
	Client.start(sim)
	Client.discover(sim, explored, ONLY_AREA)
	sim:advance(3)
	return explored
end

local function expectChat(sim, ...)
	local got = {}
	for i, line in ipairs(sim.chat) do
		got[i] = line:gsub("^|cffffd100Uncharted Forever:|r ", "")
	end
	local all, expected = table.concat(got, "\n"), table.concat({ ... }, "\n")
	assert(all == expected, ("chat:\n%s\nexpected:\n%s"):format(all, expected))
end

local TWO_AHEAD = { [STEPPES] = { stops = ONE, level = 1 }, [BADLANDS] = { stops = ONE, level = 1 } }

scenario(
	"the zone quickest to reach comes next, and one line names it",
	Client.scripted(ONE, nil, TWO_AHEAD),
	function(sim)
		chartZone(sim, { travel = travelTimes({ [STEPPES] = 300, [BADLANDS] = 200 }) })
		Client.expectTitles(sim, "Gebiet 141801")
		assert(sim.G.ShortestPathStandIn.route.stops[1].map == BADLANDS, "the stop is on that zone's map")
		Client.expectTracker(sim, "Expedition | Zone 1418 0/1", "guided to the next zone")
		expectChat(sim, "Next zone: Zone 1418.")
	end
)

for name, barred in pairs({
	["above the character's level"] = { stops = ONE, level = 41 },
	["with no known level"] = { stops = ONE },
	["of the enemy faction"] = { stops = ONE, level = 1, faction = "Alliance" },
}) do
	local zones = { [HYJAL] = barred, [BADLANDS] = { stops = ONE, level = 40, faction = "Horde" } }
	scenario("a zone " .. name .. " is left out, however near", Client.scripted(ONE, nil, zones), function(sim)
		chartZone(sim, { travel = travelTimes({ [HYJAL] = 10, [BADLANDS] = 900 }) })
		Client.expectTitles(sim, "Gebiet 141801")
	end)
end

local DANGER_NEARBY = { [HYJAL] = { stops = ONE, faction = "Alliance" }, [BADLANDS] = { stops = ONE, level = 1 } }

scenario(
	"the zone the player stands in comes first, whatever it is",
	Client.scripted(ONE, nil, DANGER_NEARBY),
	function(sim)
		local explored = logIn(sim)
		Client.start(sim)
		sim.world.player.map = HYJAL
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 248201")
		expectChat(sim, "Next zone: Zone 2482.")
	end
)

scenario("starting in a capital goes straight to the next zone", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	logIn(sim, { travel = travelTimes({ [STEPPES] = 100, [BADLANDS] = 200 }) })
	sim.world.maps[STORMWIND] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	sim.world.player.map = STORMWIND
	Client.start(sim)
	Client.expectTitles(sim, "Gebiet 142801")
	expectChat(sim, "Next zone: Zone 1428.")
end)

scenario(
	"starting in a charted zone goes straight to the next zone",
	Client.scripted(ONE, nil, TWO_AHEAD),
	function(sim)
		local explored = logIn(sim, { travel = travelTimes({ [BADLANDS] = 200 }) })
		Client.discover(sim, explored, ONLY_AREA)
		Client.start(sim)
		Client.expectTitles(sim, "Gebiet 141801")
		expectChat(sim, "Next zone: Zone 1418.")
	end
)

-- Shortest Path's estimate leaves the ground at either end out, so only planning the tour shows some zones cut off.
scenario("a zone found to have no way in is passed over this once", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	local cutOff = true
	local explored = chartZone(sim, {
		travel = travelTimes({ [STEPPES] = 100, [BADLANDS] = 200 }),
		noRoute = function(target)
			return cutOff and target.map == STEPPES
		end,
	})
	Client.expectTitles(sim, "Gebiet 141801")
	expectChat(sim, "Next zone: Zone 1418.")
	cutOff = false
	explored.badlands = { Client.overlay(10, 0, 9, 9) }
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function(map)
		return map == Client.SEARING_GORGE and explored or map == BADLANDS and explored.badlands or nil
	end
	sim:event("MAP_EXPLORATION_UPDATED")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142801")
end)

local THREE = { { 0.3, 0.5 }, { 0.5, 0.5 }, { 0.7, 0.5 } }
local ALL_REASONS = {
	[DUROTAR] = { stops = THREE, level = 1, faction = "Alliance" },
	[HYJAL] = { stops = { { 0.3, 0.5 }, { 0.5, 0.5, faction = "Alliance" }, { 0.7, 0.5 } } },
	[STEPPES] = { stops = ONE, level = 1 },
}

scenario(
	"with no eligible zone left one summary says what remains",
	Client.scripted(ONE, nil, ALL_REASONS),
	function(sim)
		chartZone(sim, { travel = travelTimes({}) })
		assert(not sim.G.ShortestPathStandIn.route, "the journey ends")
		Client.expectTracker(sim, nil, "over")
		expectChat(
			sim,
			"Your expedition is over. Areas left to discover: "
				.. "2 above your level, 3 in enemy territory, 1 set aside, 1 with no route."
		)
	end
)

scenario("the summary leaves out reasons that keep no area", Client.scripted(ONE), function(sim)
	logIn(sim)
	Client.start(sim)
	Client.choose(sim, "Skip this area")
	sim:advance(1)
	expectChat(sim, "Your expedition is over. Areas left to discover: 1 set aside.")
end)

scenario("with every area discovered the summary says so", Client.scripted(ONE), function(sim)
	chartZone(sim)
	expectChat(sim, "Your expedition is over: there are no areas left to guide you to.")
end)

-- The player at the west end is guided to the east first, where the flight lands.
local FOUR = { { 0.2, 0.5 }, { 0.4, 0.5 }, { 0.6, 0.5 }, { 0.9, 0.5 } }
local FOUR_WALKS = { { 0, 200, 400, 700 }, { 200, 0, 200, 500 }, { 400, 200, 0, 300 }, { 700, 500, 300, 0 } }
local BY_AIR = { [STEPPES] = { stops = FOUR, walks = FOUR_WALKS, level = 1 }, [BADLANDS] = { stops = ONE, level = 1 } }

scenario("the tour of a zone far off starts where it is entered", Client.scripted(ONE, nil, BY_AIR), function(sim)
	chartZone(sim, {
		travel = function(map, x)
			return map == BADLANDS and 500 or x == 0.6 and 400 or 600
		end,
	})
	Client.expectTitles(sim, "Gebiet 142803, Gebiet 142804, Gebiet 142802, Gebiet 142801")
	for _, search in ipairs(sim.G.ShortestPathStandIn.measured) do
		assert(search.target.map == Client.SEARING_GORGE, "no walk is searched to a zone far off")
	end
end)

local function chartAndChoose(sim, standIn)
	local explored = logIn(sim, standIn)
	Client.start(sim)
	sim:advance(1)
	Client.discover(sim, explored, ONLY_AREA)
	return explored
end

scenario("combat holds the choice, made again from where it ends", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	local seconds = { [STEPPES] = 100, [BADLANDS] = 200 }
	chartAndChoose(sim, { travel = travelTimes(seconds) })
	sim:enterCombat()
	sim:advance(2)
	assert(not sim.G.ShortestPathStandIn.route, "nothing is sent in combat")
	Client.expectTracker(sim, "Expedition | Waiting for combat to end", "in combat")
	seconds[STEPPES] = 300
	sim:leaveCombat()
	sim:advance(2)
	Client.expectTitles(sim, "Gebiet 141801")
end)

scenario("the choice can be paused and resumed", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	chartAndChoose(sim, { loading = false })
	sim.G.ShortestPathStandIn.loading = true
	sim:advance(1)
	Client.choose(sim, "Pause")
	sim.G.ShortestPathStandIn.loading = false
	sim:advance(3)
	assert(not sim.G.ShortestPathStandIn.route, "nothing is sent while paused")
	Client.expectTracker(sim, "Expedition | Paused", "paused")
	Client.choose(sim, "Resume")
	sim:advance(3)
	assert(#Client.titles(sim) == 1, "it goes on")
	assert(#sim.chat == 1, "and names the zone once")
end)

scenario(
	"a journey started during the choice pauses the expedition",
	Client.scripted(ONE, nil, TWO_AHEAD),
	function(sim)
		chartAndChoose(sim)
		Client.takeOver(sim)
		sim:advance(3)
		Client.expectTitles(sim, "Theirs")
		assert(#sim.chat == 1 and sim.chat[1]:find("Another journey", 1, true), "one line says why")
	end
)

scenario("on a taxi travel times count from the place below", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	chartZone(sim, {
		travel = travelTimes({ [STEPPES] = 100, [BADLANDS] = 50 }),
		refuseEstimate = function(from)
			return from == "player" and "unavailable"
		end,
	})
	Client.expectTitles(sim, "Gebiet 141801")
	local from = sim.G.ShortestPathStandIn.estimated[1].from
	assert(from == Client.SEARING_GORGE, "from the player's place on the map")
end)

scenario("an area brought back during the choice is toured first", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	logIn(sim)
	Client.start(sim)
	sim:advance(1)
	Client.choose(sim, "Skip this area")
	sim.G.ShortestPathStandIn.loading = true
	sim:advance(1)
	sim:click(assert(Client.openBringBack(sim)["Gebiet 1 (skipped)"], "it is listed"))
	sim.G.ShortestPathStandIn.loading = false
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1")
end)

scenario(
	"a zone discovered in combat while an area rejoins is left cleanly",
	Client.scripted(TWO, nil, TWO_AHEAD),
	function(sim)
		local explored = logIn(sim)
		Client.start(sim)
		sim:advance(1)
		Client.choose(sim, "Skip this area")
		sim:enterCombat()
		sim:click(assert(Client.openBringBack(sim)["Gebiet 1 (skipped)"], "it is listed"))
		Client.discover(sim, explored, { 20, 0, 9, 9 })
		Client.discover(sim, explored, ONLY_AREA)
		sim:leaveCombat()
		sim.G.ShortestPathStandIn.loading = true
		sim:advance(0.5)
		sim.G.ShortestPathStandIn.loading = false
		sim:advance(0.1)
		assert(not sim.G.ShortestPathStandIn.route, "the old journey ends")
		assert(not Client.openMenu(sim)["Skip this area"], "there is no area to skip")
		sim:event("MAP_EXPLORATION_UPDATED")
		sim:advance(3)
		assert(sim.G.ShortestPathStandIn.route.stops[1].map ~= Client.SEARING_GORGE, "the next zone is toured")
	end
)

scenario("a zone with no way in is passed over after a pause too", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	chartAndChoose(sim, {
		travel = travelTimes({ [STEPPES] = 100, [BADLANDS] = 200 }),
		noRoute = function(target)
			return target.map == STEPPES
		end,
	})
	for _ = 1, 300 do
		local planning = sim.G.ShortestPathStandIn.planning
		if planning and planning.target.map == STEPPES then
			break
		end
		sim:advance(0.01)
	end
	Client.choose(sim, "Pause")
	Client.choose(sim, "Resume")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 141801")
end)

scenario(
	"resuming on the way to a zone still starts where it is entered",
	Client.scripted(ONE, nil, BY_AIR),
	function(sim)
		chartZone(sim, {
			travel = function(map, x)
				return map == BADLANDS and 500 or x == 0.6 and 400 or 600
			end,
		})
		Client.choose(sim, "Pause")
		Client.choose(sim, "Resume")
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 142803, Gebiet 142804, Gebiet 142802, Gebiet 142801")
		Client.choose(sim, "Pause")
		sim.world.player.map, sim.world.player.x = STEPPES, 0.1
		Client.choose(sim, "Resume")
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 142801, Gebiet 142802, Gebiet 142803, Gebiet 142804")
	end
)

scenario("on a taxi a zone with no way in is passed over", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	local function onTaxi(from)
		return from == "player" and "unavailable"
	end
	chartZone(sim, {
		travel = travelTimes({ [STEPPES] = 100, [BADLANDS] = 200 }),
		refuseEstimate = onTaxi,
		refuseWalk = onTaxi,
		noRoute = function(target)
			return target.map == STEPPES
		end,
	})
	Client.expectTitles(sim, "Gebiet 141801")
end)

local OVERSEAS_QUICKER = { [STEPPES] = 10, [BADLANDS] = 900 }

scenario("another continent waits until this one has no zone left", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	chartZone(sim, { travel = travelTimes(OVERSEAS_QUICKER) }, STEPPES)
	Client.expectTitles(sim, "Gebiet 141801")
	Client.choose(sim, "Skip this area")
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 142801")
	expectChat(sim, "Next zone: Zone 1418.", "Next zone: Zone 1428.")
end)

for name, case in pairs({
	["has no route"] = { { stops = ONE, level = 1 }, { travel = travelTimes({ [STEPPES] = 10 }) } },
	["turns out to have no way in"] = {
		{ stops = ONE, level = 1 },
		{
			travel = travelTimes(OVERSEAS_QUICKER),
			noRoute = function(target)
				return target.map == BADLANDS
			end,
		},
	},
	["is above the character's level"] = { { stops = ONE, level = 41 }, { travel = travelTimes(OVERSEAS_QUICKER) } },
}) do
	local here, standIn = unpack(case)
	local zones = { [STEPPES] = { stops = ONE, level = 1 }, [BADLANDS] = here }
	scenario(
		"a zone that " .. name .. " does not keep the player on its continent",
		Client.scripted(ONE, nil, zones),
		function(sim)
			chartZone(sim, standIn, STEPPES)
			Client.expectTitles(sim, "Gebiet 142801")
		end
	)
end

-- The player's Hearthstone or teleport lands while the travel times are asked for.
local function arriveWhileChoosing(sim, map, overseas)
	sim.world.maps[STORMWIND] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	chartZone(sim, {
		travel = function(zone)
			sim.world.player.map = map
			return zone == BADLANDS and 10 or 900
		end,
	}, map, overseas)
end

scenario(
	"the continent is the one the player is on when the choice ends",
	Client.scripted(ONE, nil, TWO_AHEAD),
	function(sim)
		arriveWhileChoosing(sim, STORMWIND, STEPPES)
		Client.expectTitles(sim, "Gebiet 142801")
		expectChat(sim, "Next zone: Zone 1428.")
	end
)

scenario(
	"a zone the player arrives in during the choice comes first",
	Client.scripted(ONE, nil, DANGER_NEARBY),
	function(sim)
		arriveWhileChoosing(sim, HYJAL)
		Client.expectTitles(sim, "Gebiet 248201")
		expectChat(sim, "Next zone: Zone 2482.")
	end
)

scenario("the choice waits while the player's place is unknown", Client.scripted(ONE, nil, TWO_AHEAD), function(sim)
	local explored = logIn(sim, { travel = travelTimes(OVERSEAS_QUICKER) })
	Client.putOverseas(sim, STEPPES)
	Client.start(sim)
	local lost = false
	local exploredIn, placeOn =
		sim.impl["C_MapExplorationInfo.GetExploredMapTextures"], sim.impl["C_Map.GetPlayerMapPosition"]
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function(map)
		lost = lost or map ~= Client.SEARING_GORGE -- once the choice has begun
		return exploredIn(map)
	end
	sim.impl["C_Map.GetPlayerMapPosition"] = function(...)
		if not lost then
			return placeOn(...)
		end
	end
	Client.discover(sim, explored, ONLY_AREA)
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Waiting for your place on the map", "without a place")
	sim.impl["C_Map.GetPlayerMapPosition"] = placeOn
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 141801")
end)
