-- luacheck: globals scenario
-- What the player is told when an expedition can't start.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("messages", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

-- Runs /uncharted and expects exactly one chat line holding `text`, and no journey.
local function expectRefusal(sim, text)
	local before = #sim.chat
	sim:slash("/uncharted")
	assert(#sim.chat == before + 1, ("%d chat lines, not one"):format(#sim.chat - before))
	local line = sim.chat[#sim.chat]
	assert(line:find(text, 1, true), line)
	local standIn = sim.G.ShortestPathStandIn
	assert(not (standIn and standIn.route), "no journey starts")
end

scenario("a zone with nothing to discover says so", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	local moonglade = 1450
	sim.world.maps[moonglade] = { name = "Mondlichtung", parent = 1414, mapType = 3 }
	sim.world.player.map = moonglade
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function()
		return { Client.overlay(244, 89, 576, 512) }
	end
	sim:login()
	expectRefusal(sim, "no undiscovered areas to guide you to in Mondlichtung")
end)

scenario("a city, which has no areas, says there is nothing to discover", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim.world.maps[1453] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	sim.world.player.map = 1453
	sim:login()
	expectRefusal(sim, "no undiscovered areas to guide you to in Sturmwind")
end)

scenario("a place with no map says it can't start there", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim.world.player.map = nil
	sim:login()
	expectRefusal(sim, "can't start an expedition here")
end)

scenario("without Shortest Path the player is told what to install", function(sim)
	Client.setUp(sim)
	sim:login()
	assert(#sim.chat == 1 and sim.chat[1]:find("Install Shortest Path Forever", 1, true), "one line at login")
	expectRefusal(sim, "Install Shortest Path Forever")
end)

local FUNCTIONS = { "NavigateRoute", "Cancel", "Ended", "Guidance", "EstimateWalks", "Journey", "Subscribe" }
for _, name in ipairs({ "API", unpack(FUNCTIONS) }) do
	scenario("a Shortest Path without " .. name .. " is called outdated", WITH_SHORTEST_PATH, function(sim)
		Client.setUp(sim)
		sim.G.ShortestPathStandIn = { without = name }
		sim:login()
		assert(#sim.chat == 1 and sim.chat[1]:find("Update Shortest Path Forever", 1, true), "one line at login")
		expectRefusal(sim, "Update Shortest Path Forever")
	end)
end

local WITHOUT_CORE = { addons = { Client.addons[2] } }

scenario("a Shortest Path that brings no ForeverCore is called outdated", WITHOUT_CORE, function(sim)
	Client.setUp(sim)
	sim:login()
	assert(#sim.chat == 1 and sim.chat[1]:find("Update Shortest Path Forever", 1, true), "one line at login")
	expectRefusal(sim, "Update Shortest Path Forever")
end)

scenario("with Journeys off the player is told to turn them on", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim.G.ShortestPathStandIn = { journeysOff = true }
	sim:login()
	assert(#sim.chat == 0, "nothing is said before the player asks")
	expectRefusal(sim, "Enable journeys")
	sim.G.ShortestPathStandIn.journeysOff = false
	Client.start(sim)
	assert(#Client.titles(sim) == 7, "it starts once they are on")
end)

scenario("turning Journeys off during an expedition is explained too", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	Client.start(sim)
	sim.G.ShortestPathStandIn.TurnJourneysOff()
	expectRefusal(sim, "Enable journeys")
end)

scenario("in combat the player is told to try again", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:enterCombat()
	expectRefusal(sim, "Try again")
	sim:leaveCombat()
	Client.start(sim)
	assert(#Client.titles(sim) == 7, "it starts after combat")
end)
