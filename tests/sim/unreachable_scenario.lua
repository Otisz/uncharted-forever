-- luacheck: globals scenario
-- Areas Shortest Path has no way to, on foot or by any transport.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("unreachable", scenario)

-- From the player's place at the west end the tour goes 1, 2, 3. On foot 1 and 2 belong together and 3 is cut off.
local IN_A_ROW = { { 0.3, 0.5 }, { 0.5, 0.5 }, { 0.7, 0.5 } }
local THIRD_CUT_OFF = { { 0, 200, false }, { 200, 0, false }, { false, false, 0 } }

local function walk(target)
	return target.x < 0.7 and (target.x - 0.1) * 1000
end

local function noRouteTo(x)
	return function(target)
		return target.x == x
	end
end

local function start(sim, standIn)
	local explored = Client.setUp(sim)
	sim.world.player.x, sim.world.player.y = 0.1, 0.5
	sim.G.ShortestPathStandIn = standIn
	sim:login()
	sim:advance(3)
	sim:slash("/uncharted")
	sim:advance(2)
	return explored
end

scenario("an area with no route by any transport is set aside", Client.scripted(IN_A_ROW, THIRD_CUT_OFF), function(sim)
	start(sim, { walk = walk, noRoute = noRouteTo(0.7) })
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
	assert(Client.openBringBack(sim)["Gebiet 3 (no way there)"], "the menu gives the reason")
end)

scenario("an area only transport leads to stays in the tour", Client.scripted(IN_A_ROW, THIRD_CUT_OFF), function(sim)
	start(sim, { walk = walk })
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
	local planned = sim.G.ShortestPathStandIn.planned
	assert(#planned == 1 and planned[1].target.x == 0.7, "only the area no walk leads to needs asking")
end)

scenario("the first area unreachable leaves the rest their shortest tour", Client.scripted(IN_A_ROW), function(sim)
	start(sim, { noRoute = noRouteTo(0.3) })
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
end)

scenario("a refused question sets nothing aside", Client.scripted(IN_A_ROW), function(sim)
	start(sim, {
		noRoute = noRouteTo(0.3),
		refuseWalk = function()
			return "unavailable"
		end,
	})
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
end)

scenario("on an unknown floor the way is looked for from the map point", Client.scripted(IN_A_ROW), function(sim)
	start(sim, {
		noRoute = noRouteTo(0.3),
		refuseWalk = function(from)
			return from == "player" and "floor"
		end,
	})
	Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
end)

-- As from a rooftop the walking maps have no way down from.
local TOGETHER = { { 0, 200, 400 }, { 200, 0, 200 }, { 400, 200, 0 } }

scenario("when nothing can be reached from here no area is to blame", Client.scripted(IN_A_ROW, TOGETHER), function(sim)
	start(sim, {
		noRoute = function()
			return true
		end,
	})
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
	assert(not Client.openBringBack(sim), "nothing is set aside")
	assert(#sim.G.ShortestPathStandIn.planned == 1, "areas a walk apart are asked about once")
end)

scenario("an area brought back is tried again", Client.scripted(IN_A_ROW, THIRD_CUT_OFF), function(sim)
	start(sim, { walk = walk, noRoute = noRouteTo(0.7) })
	local function bringBack()
		sim:click(assert(Client.openBringBack(sim)["Gebiet 3 (no way there)"], "it is set aside"))
		sim:advance(3)
	end
	bringBack()
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2")
	sim.G.ShortestPathStandIn.noRoute = nil
	bringBack()
	Client.expectTitles(sim, "Gebiet 1, Gebiet 2, Gebiet 3")
end)

scenario("one area left that a walk leads to is toured", Client.scripted({ { 0.3, 0.5 } }), function(sim)
	start(sim, { walk = walk, noRoute = noRouteTo(0.7) })
	Client.expectTitles(sim, "Gebiet 1")
end)

scenario("stopping while a way is looked for leaves nothing behind", Client.scripted({ { 0.3, 0.5 } }), function(sim)
	Client.setUp(sim)
	sim:login()
	sim:advance(3)
	sim.G.SlashCmdList.UNCHARTEDFOREVER()
	for _ = 1, 100 do
		if not sim.G.ShortestPathStandIn.planning then
			sim:advance(0.01)
		end
	end
	assert(sim.G.ShortestPathStandIn.planning, "the question is under way")
	sim.G.SlashCmdList.UNCHARTEDFOREVER()
	assert(not sim.G.ShortestPathStandIn.planning, "it is cancelled")
	sim:advance(3)
	assert(not sim.G.ShortestPathStandIn.route, "nothing starts")
end)
