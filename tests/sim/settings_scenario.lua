-- luacheck: globals scenario ADDON
-- The page in the game's settings that widens where an expedition may go.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("settings", scenario)

local STEPPES, BADLANDS, HYJAL = 1428, 1418, 2482
local ABOVE_LEVEL, ENEMY_TERRITORY = "Allow zones above my level", "Allow enemy territory"
local THIS_CONTINENT = "Finish this continent first"
local ONE = { { 0.3, 0.5 } }
local ONLY_AREA = { 10, 0, 9, 9 }

-- A level 40 Horde character in Searing Gorge.
local function prepare(sim)
	local explored = Client.setUp(sim)
	local player = sim.world.player
	player.x, player.y, player.level, player.faction = 0.1, 0.5, 40, "Horde"
	sim.impl["C_SettingsUtil.OpenSettingsPanel"] = function(id, element)
		return sim.G.SettingsPanel:OpenToCategory(id, element)
	end
	return explored
end

-- The Steppes are quickest to reach, then Hyjal, then the Badlands.
local function startGuided(sim, savedVariables)
	local explored = prepare(sim)
	local seconds = { [STEPPES] = 10, [HYJAL] = 100, [BADLANDS] = 900 }
	sim.G.ShortestPathStandIn = {
		travel = function(map, x)
			return seconds[map] and seconds[map] + x
		end,
	}
	sim:login({ savedVariables = savedVariables })
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	return explored
end

-- The checkboxes of the open page, by the name beside them.
local function checkboxes(sim)
	local found = {}
	sim.G.SettingsPanel:GetSettingsList().ScrollBox:ForEachFrame(function(row)
		if row.Checkbox then
			found[row.Text:GetText()] = row.Checkbox
		end
	end)
	return found
end

local function openPage(sim)
	Client.choose(sim, "Settings")
	sim:advance(0.2)
	assert(sim.G.SettingsPanel:IsShown(), "the settings are open")
	return checkboxes(sim)
end

local function tick(sim, name)
	sim:click(assert(openPage(sim)[name], "the page has " .. name))
	sim:pressEscape()
	sim:advance(0.2)
end

scenario("the tracker menu opens the page, with its defaults", Client.scripted(ONE), function(sim)
	startGuided(sim)
	local boxes = openPage(sim)
	assert(sim.G.SettingsPanel:GetCurrentCategory():GetName() == "Uncharted Forever", "it is the addon's page")
	for _, name in ipairs({ ABOVE_LEVEL, ENEMY_TERRITORY }) do
		assert(boxes[name] and not boxes[name]:GetChecked(), name .. " is there and off")
	end
	assert(boxes[THIS_CONTINENT] and boxes[THIS_CONTINENT]:GetChecked(), THIS_CONTINENT .. " is there and on")
	sim:expectNoErrors(ADDON)
end)

for name, case in pairs({
	["zones above the character's level"] = { ABOVE_LEVEL, { stops = ONE, level = 41 } },
	["zones with no known level"] = { ABOVE_LEVEL, { stops = ONE } },
	["the opposing faction's zones"] = { ENEMY_TERRITORY, { stops = ONE, level = 1, faction = "Alliance" } },
}) do
	local setting, barred = unpack(case)
	local zones = { [HYJAL] = barred, [BADLANDS] = { stops = ONE, level = 1 } }
	scenario(("%q includes %s"):format(setting, name), Client.scripted(ONE, nil, zones), function(sim)
		local explored = startGuided(sim)
		tick(sim, setting)
		Client.expectTitles(sim, "Gebiet 1")
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 248201")
	end)
end

local TWO_AHEAD = { [HYJAL] = { stops = ONE, level = 1 }, [BADLANDS] = { stops = ONE, level = 1 } }

scenario(
	"without finishing the continent first the quickest zone is next",
	Client.scripted(ONE, nil, TWO_AHEAD),
	function(sim)
		local explored = startGuided(sim)
		Client.putOverseas(sim, HYJAL)
		tick(sim, THIS_CONTINENT)
		Client.expectTitles(sim, "Gebiet 1")
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 248201")
	end
)

local EACH_BARRED = {
	[STEPPES] = { stops = ONE, level = 41, faction = "Alliance" },
	[HYJAL] = { stops = ONE, level = 41 },
	[BADLANDS] = { stops = ONE, level = 1, faction = "Alliance" },
}

for setting, expected in pairs({ [ABOVE_LEVEL] = "Gebiet 248201", [ENEMY_TERRITORY] = "Gebiet 141801" }) do
	scenario(("%q allows nothing else"):format(setting), Client.scripted(ONE, nil, EACH_BARRED), function(sim)
		local explored = startGuided(sim)
		tick(sim, setting)
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, expected)
	end)
end

local TWO = { { 0.3, 0.5 }, { 0.5, 0.5 } }
local HYJAL_BARRED = { [HYJAL] = { stops = TWO, faction = "Alliance" } }

-- A new table each time, as the addon writes to it.
local function bothOn()
	return { UnchartedForeverCharDB = { allowAboveLevel = true, allowEnemyTerritory = true } }
end

scenario(
	"turning both off leaves a tour of an allowed zone alone",
	Client.scripted(ONE, nil, HYJAL_BARRED),
	function(sim)
		local explored = startGuided(sim, bothOn())
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 248201, Gebiet 248202")
		local route = sim.G.ShortestPathStandIn.route
		tick(sim, ABOVE_LEVEL)
		tick(sim, ENEMY_TERRITORY)
		sim:event("MAP_EXPLORATION_UPDATED")
		sim:advance(3)
		assert(sim.G.ShortestPathStandIn.route == route, "nothing new is sent")
		Client.choose(sim, "Skip this area")
		Client.expectTitles(sim, "Gebiet 248202")
	end
)

local WITH_CAPITAL =
	{ [HYJAL] = { stops = { { 0.3, 0.5, faction = "Alliance" }, { 0.5, 0.5 } }, faction = "Alliance" } }

scenario("an enemy capital stays set aside until brought back", Client.scripted(ONE, nil, WITH_CAPITAL), function(sim)
	local explored = startGuided(sim, bothOn())
	Client.discover(sim, explored, ONLY_AREA)
	sim:advance(3)
	Client.expectTitles(sim, "Gebiet 248202")
	sim:click(assert(Client.openBringBack(sim)["Gebiet 248201 (enemy capital)"], "the capital is listed"))
	sim:advance(3)
	local titles = Client.titles(sim)
	table.sort(titles)
	assert(table.concat(titles, ", ") == "Gebiet 248201, Gebiet 248202", "the capital joins the tour")
end)

scenario("the choice survives a reload", Client.scripted(ONE), function(sim)
	startGuided(sim)
	tick(sim, ENEMY_TERRITORY)
	local reloaded = Client.reload(sim, prepare)
	reloaded:advance(1)
	local boxes = openPage(reloaded)
	assert(boxes[ENEMY_TERRITORY]:GetChecked(), "the box ticked stays on")
	assert(not boxes[ABOVE_LEVEL]:GetChecked(), "the other stays off")
end)

local BARRED = { [HYJAL] = { stops = ONE, faction = "Alliance" }, [BADLANDS] = { stops = ONE, level = 1 } }

for name, saved in pairs({
	["from before the settings"] = { setAside = {} },
	["with damaged settings"] = { allowAboveLevel = "yes", allowEnemyTerritory = 1, continentFirst = "no" },
}) do
	scenario("a file " .. name .. " reads as the defaults", Client.scripted(ONE, nil, BARRED), function(sim)
		local explored = startGuided(sim, { UnchartedForeverCharDB = saved })
		local boxes = openPage(sim)
		assert(not boxes[ABOVE_LEVEL]:GetChecked() and not boxes[ENEMY_TERRITORY]:GetChecked(), "both are off")
		assert(boxes[THIS_CONTINENT]:GetChecked(), "the continent comes first")
		Client.discover(sim, explored, ONLY_AREA)
		sim:advance(3)
		Client.expectTitles(sim, "Gebiet 141801")
		sim:expectNoErrors(ADDON)
	end)
end

scenario("a client without CreateSecureDelegate has the page and the tracker", Client.scripted(ONE), function(sim)
	prepare(sim)
	sim.G.CreateSecureDelegate = nil
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	tick(sim, ABOVE_LEVEL)
	assert(openPage(sim)[ABOVE_LEVEL]:GetChecked(), "the box can be ticked")
	sim:expectNoErrors(ADDON)
end)
