-- luacheck: globals scenario
-- Capitals on a neighbouring zone's map, and what a character's file keeps of the areas set aside.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("capital", scenario)

local WITH_CAPITALS = { { 0.3, 0.5, faction = "Alliance" }, { 0.5, 0.5, faction = "Horde" }, { 0.7, 0.5 } }

local function prepare(sim, faction)
	local explored = Client.setUp(sim)
	local player = sim.world.player
	player.x, player.y, player.faction = 0.1, 0.5, faction
	return explored
end

local function startGuided(sim, faction)
	prepare(sim, faction)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
end

for faction, expected in pairs({ Horde = "Gebiet 2, Gebiet 3", Alliance = "Gebiet 1, Gebiet 3" }) do
	scenario("the enemy's capital is set aside for the " .. faction, Client.scripted(WITH_CAPITALS), function(sim)
		startGuided(sim, faction)
		Client.expectTitles(sim, expected)
	end)
end

scenario("what is set aside or brought back survives a reload", Client.scripted(WITH_CAPITALS), function(sim)
	startGuided(sim, "Horde")
	Client.choose(sim, "Skip this area")
	sim:click(assert(Client.openBringBack(sim)["Gebiet 1 (enemy capital)"], "the capital is listed with its reason"))
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 1, Gebiet 3")
	local reloaded = sim:reload()
	prepare(reloaded, "Horde")
	reloaded:advance(3)
	Client.start(reloaded)
	Client.expectTitles(reloaded, "Gebiet 1, Gebiet 3")
	reloaded:advance(1)
	assert(Client.openBringBack(reloaded)["Gebiet 2 (skipped)"], "the reason is kept")
end)

local DAMAGED = {
	{ "not a table", "?" },
	{ "no list", { setAside = 3 } },
	{ "no areas", { setAside = { [Client.SEARING_GORGE] = 3 } } },
	{ "an unknown reason", { setAside = { [Client.SEARING_GORGE] = { ["30:0:9:9"] = "?", ["20:0:9:9"] = {} } } } },
}
for _, case in ipairs(DAMAGED) do
	scenario("a damaged file sets nothing aside: " .. case[1], Client.scripted(WITH_CAPITALS), function(sim)
		prepare(sim, "Horde")
		sim:login({ savedVariables = { UnchartedForeverCharDB = case[2] } })
		sim:advance(3)
		Client.start(sim)
		Client.expectTitles(sim, "Gebiet 2, Gebiet 3")
	end)
end
