-- luacheck: globals scenario
-- A stop no walk leads to, with the real Shortest Path Forever and its walking maps.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("lift", scenario)

local MULGORE = { map = 1412, instance = 1, north = 266.7, south = -3835.4, west = 2479.2, east = -3675 }
local THUNDER_BLUFF = "250:131:284:204"

scenario("Thunder Bluff, which only a lift leads to, is toured", { addons = Client.realAddons }, function(sim)
	Client.setUp(sim)
	sim.world.maps[MULGORE.map] = { name = "Mulgore", parent = 1414, mapType = 3 }
	local explored = {}
	for key in io.open("Data/Areas.lua"):read("*a"):match("%[1412%] = (%b{})"):gmatch('%["([%d:]+)"%]') do
		if key ~= THUNDER_BLUFF then
			local x, y, width, height = key:match("(%d+):(%d+):(%d+):(%d+)")
			explored[#explored + 1] = Client.overlay(tonumber(x), tonumber(y), tonumber(width), tonumber(height))
		end
	end
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function()
		return explored
	end
	Client.enterWorld(sim, MULGORE)(0.4824, 0.85)
	sim:login()
	sim:advance(1)
	sim:slash("/uncharted")
	local journey = Client.awaitJourney(sim)
	assert(journey.goal.title == "Gebiet 1638", "heading to " .. journey.goal.title)
end)
