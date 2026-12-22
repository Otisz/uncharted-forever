-- luacheck: globals scenario
-- Choosing the next zone with the real Shortest Path Forever and its travel times.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("onward", scenario)

local ORGRIMMAR = { map = 1454, instance = 1, north = 2274, south = 1338, west = -3681, east = -5083 }

scenario(
	"from Orgrimmar a new character is led to Durotar, which has the city on its map",
	{ addons = Client.realAddons },
	function(sim)
		Client.setUp(sim)
		Client.enterWorld(sim, ORGRIMMAR)(0.49, 0.69)
		sim.world.player.level = 5
		sim:login()
		sim:advance(1)
		sim:slash("/uncharted")
		local journey = Client.awaitJourney(sim)
		assert(#sim.chat == 1 and sim.chat[1]:find("Next zone: Zone 1411.", 1, true), tostring(sim.chat[1]))
		assert(journey.goal.title == "Gebiet 1637", "heading to " .. journey.goal.title) -- Orgrimmar
	end
)
