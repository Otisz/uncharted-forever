-- luacheck: globals scenario
-- Every surface of the client with the addon and Shortest Path's stand-in loaded, in and out of combat.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("exercise", scenario)

scenario("every surface with an expedition starting and stopping", { addons = Client.addons }, function(sim)
	Client.setUp(sim)
	sim:exercise()
end)
