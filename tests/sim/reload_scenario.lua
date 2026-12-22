-- luacheck: globals scenario ADDON
-- What is left of an expedition after a reload or a relog.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("reload", scenario)
local TWO_STOPS = { { 0.3, 0.5 }, { 0.44, 0.5 } }

-- At the west end of Searing Gorge, from where 1 comes first.
local function prepare(sim)
	local explored = Client.setUp(sim)
	sim.world.player.x, sim.world.player.y = 0.1, 0.5
	return explored
end

-- At the east end, from where 2 comes first.
local function prepareEast(sim)
	prepare(sim)
	sim.world.player.x = 0.6
end

local function startGuided(sim)
	local explored = prepare(sim)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
	sim:advance(1)
	return explored
end

scenario("an active expedition resumes with a fresh tour", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	local reloaded = Client.reload(sim, prepareEast)
	reloaded:advance(3)
	Client.expectTitles(reloaded, "Gebiet 2, Gebiet 1")
	Client.expectTracker(reloaded, "Expedition | Sengende Schlucht 0/2", "resumed")
	assert(#reloaded.chat == 0, "nothing needs saying")
	reloaded:expectNoErrors(ADDON)
end)

scenario("a paused expedition stays paused until the player resumes it", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	Client.choose(sim, "Pause")
	local reloaded = Client.reload(sim, prepareEast)
	reloaded:advance(5)
	assert(not reloaded.G.ShortestPathStandIn.route, "no journey starts")
	Client.expectTracker(reloaded, "Expedition | Sengende Schlucht 0/2 | Paused", "after the reload")
	Client.choose(reloaded, "Resume")
	reloaded:advance(3)
	Client.expectTitles(reloaded, "Gebiet 2, Gebiet 1")
end)

local function theirs()
	return { owner = "OtherAddon", stops = { { map = Client.SEARING_GORGE, title = "Theirs" } } }
end

scenario("a journey already running at login pauses it", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	local reloaded = Client.reload(sim, function(new)
		prepareEast(new)
		new.G.ShortestPathStandIn = { route = theirs() }
	end)
	reloaded:advance(3)
	Client.expectTitles(reloaded, "Theirs")
	Client.expectTracker(reloaded, "Expedition | Sengende Schlucht 0/2 | Paused", "with a journey running")
	assert(#reloaded.chat == 1 and reloaded.chat[1]:find("Another journey", 1, true), "one line says why")
end)

scenario("it waits for Shortest Path to load", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	local reloaded = Client.reload(sim, function(new)
		prepareEast(new)
		new.G.ShortestPathStandIn = { loading = true }
	end)
	reloaded:advance(3)
	assert(not reloaded.G.ShortestPathStandIn.route, "no journey while loading")
	Client.expectTracker(
		reloaded,
		"Expedition | Sengende Schlucht 0/2 | Waiting for Shortest Path Forever",
		"while loading"
	)
	reloaded.G.ShortestPathStandIn.loading = false
	reloaded:advance(3)
	Client.expectTitles(reloaded, "Gebiet 2, Gebiet 1")
end)

scenario("a journey found once Shortest Path has loaded pauses it", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	local reloaded = Client.reload(sim, function(new)
		prepareEast(new)
		new.G.ShortestPathStandIn = { loading = true, route = theirs() }
	end)
	reloaded:advance(1)
	reloaded.G.ShortestPathStandIn.loading = false
	reloaded:advance(3)
	Client.expectTitles(reloaded, "Theirs")
	Client.expectTracker(reloaded, "Expedition | Sengende Schlucht 0/2 | Paused", "with a journey running")
end)

scenario("a stopped expedition stays stopped", Client.scripted(TWO_STOPS), function(sim)
	startGuided(sim)
	sim:slash("/uncharted")
	local reloaded = Client.reload(sim, prepareEast)
	reloaded:advance(5)
	assert(not reloaded.G.ShortestPathStandIn.route, "no journey starts")
	Client.expectTracker(reloaded, nil, "after stopping")
end)

scenario("a character without one gets none", Client.scripted(TWO_STOPS), function(sim)
	prepare(sim)
	sim:login()
	sim:advance(5)
	assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
	Client.expectTracker(sim, nil, "at the first login")
end)

for name, saved in pairs({
	["that is no table"] = "?",
	["with an unknown state"] = { state = {}, zone = Client.SEARING_GORGE },
	["with an unknown zone"] = { state = "active", zone = 1 },
	["with a damaged zone"] = { state = "paused", zone = {} },
}) do
	scenario("a saved expedition " .. name .. " reads as none", Client.scripted(TWO_STOPS), function(sim)
		prepare(sim)
		sim:login({ savedVariables = { UnchartedForeverCharDB = { expedition = saved } } })
		sim:advance(3)
		assert(not sim.G.ShortestPathStandIn.route, "no journey starts")
		Client.expectTracker(sim, nil, "with a damaged file")
		Client.start(sim)
		Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
		sim:expectNoErrors(ADDON)
	end)
end

local STEPPES = 1428
local AHEAD = { [STEPPES] = { stops = TWO_STOPS, level = 1 } }

-- The first area of the Steppes is quickest to reach, though the second is nearer the middle of the map, where a plan
-- without a known direction starts.
local function westFirst()
	return {
		travel = function(_, x)
			return 100 * x
		end,
	}
end

local function prepareAhead(sim)
	sim.G.ShortestPathStandIn = westFirst()
	return prepare(sim)
end

scenario(
	"on the way to the next zone it still enters where that is quickest",
	Client.scripted({ { 0.3, 0.5 } }, nil, AHEAD),
	function(sim)
		local explored = prepareAhead(sim)
		sim:login()
		sim:advance(3)
		Client.start(sim)
		Client.discover(sim, explored, { 10, 0, 9, 9 })
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 142801, Gebiet 142802")
		local reloaded = Client.reload(sim, prepareAhead)
		reloaded:advance(3)
		Client.expectTitles(reloaded, "Gebiet 142801, Gebiet 142802")
		assert(#reloaded.chat == 0, "the zone was named before the reload")
	end
)

scenario(
	"a next zone chosen but not yet named is named after the reload",
	Client.scripted({ { 0.3, 0.5 } }, nil, AHEAD),
	function(sim)
		local explored = prepareAhead(sim)
		sim:login()
		sim:advance(3)
		Client.start(sim)
		Client.discover(sim, explored, { 10, 0, 9, 9 })
		local planned = sim.G.ShortestPathStandIn.planned
		for _ = 1, 300 do
			if planned[#planned].target.map == STEPPES then
				break
			end
			sim:advance(0.01)
		end
		assert(planned[#planned].target.map == STEPPES, "the zone is chosen and its tour being planned")
		assert(#sim.chat == 0, "it is not named yet")
		local reloaded = Client.reload(sim, prepareAhead)
		reloaded:advance(3)
		assert(#reloaded.chat == 1 and reloaded.chat[1]:find("Next zone: Zone 1428", 1, true), "one line names it")
	end
)
