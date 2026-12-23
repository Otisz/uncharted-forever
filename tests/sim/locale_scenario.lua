-- luacheck: globals scenario
-- What a player reads on a client in another language.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("locale", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

-- The language alone, as the simulator's own German client needs strings the gate doesn't download.
local function setUp(sim, locale)
	Client.setUp(sim)
	sim.G.GetLocale = function()
		return locale
	end
end

scenario("a German client reads the tracker, its menu and the chat in German", WITH_SHORTEST_PATH, function(sim)
	setUp(sim, "deDE")
	sim.G.ShortestPathStandIn = { journeysOff = true }
	sim:login()
	sim:advance(3)
	sim:slash("/uncharted")
	local line = sim.chat[#sim.chat]
	assert(line:find("Uncharted Forever:|r Reisen sind aus.", 1, true), line)
	sim.G.ShortestPathStandIn.journeysOff = false
	Client.start(sim)
	sim:advance(1)
	Client.choose(sim, "Pausieren")
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 0/7 | Pausiert", "paused")
end)

scenario("a client in a language without a translation reads English", WITH_SHORTEST_PATH, function(sim)
	setUp(sim, "itIT")
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	assert(Client.openMenu(sim)["Pause"], "the menu is in English")
end)
