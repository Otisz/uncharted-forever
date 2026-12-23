-- The client a scenario starts from: a character in Searing Gorge with nothing discovered.
local Client = { SEARING_GORGE = 1427 }

local group, scripted = nil, 0 -- name the folders Client.scripted writes, apart for files run at the same time

Client.addons = {
	{ os.getenv("FOREVER_CORE") or "../forever-core", "ForeverCore" },
	{ "tests/sim/stubs/ShortestPathForever", "ShortestPathForever" },
}

-- With the real Shortest Path Forever, to catch a stand-in that has drifted from it.
Client.realAddons = {
	Client.addons[1],
	{ os.getenv("SHORTEST_PATH_FOREVER") or "../shortest-path-forever", "ShortestPathForever" },
}

Client.SEARING_GORGE_IN_THE_WORLD =
	{ map = Client.SEARING_GORGE, instance = 0, north = -6100, south = -7587, west = -323, east = -2554 }

-- Every zone of the generated data is on the client's maps, named "Zone 1427" and on, with nothing discovered.
local zoneNames = {}
do
	local generated = {}
	assert(loadfile("Data/Areas.lua"))("UnchartedForever", generated)
	for id in pairs(generated.Zones) do
		zoneNames[id] = "Zone " .. id
	end
end

-- `explored` is a live list of the zone's explored overlays, for scenarios to add to.
function Client.setUp(sim)
	local explored = {}
	local player = sim.world.player
	player.map, player.x, player.y = Client.SEARING_GORGE, 0.38, 0.30
	for id, name in pairs(zoneNames) do
		sim.world.maps[id] = { name = name, parent = 947, mapType = 3 }
	end
	sim.world.maps[1415] = { name = "Östliche Königreiche", mapType = 2 }
	sim.world.maps[Client.SEARING_GORGE] = { name = "Sengende Schlucht", parent = 1415, mapType = 3 }
	sim.impl["C_MapExplorationInfo.GetExploredMapTextures"] = function(map)
		return map == Client.SEARING_GORGE and explored or nil
	end
	sim.impl["C_Map.GetAreaInfo"] = function(id)
		return "Gebiet " .. id
	end
	return explored
end

-- Waits for a tour. Choosing among every zone of the generated data takes over a hundred frames.
function Client.awaitRoute(sim)
	for _ = 1, 300 do
		if sim.G.ShortestPathStandIn.route then
			return sim.G.ShortestPathStandIn.route
		end
		sim:advance(0.1)
	end
	error("no route was sent")
end

function Client.start(sim)
	sim:slash("/uncharted")
	Client.awaitRoute(sim)
end

-- As the player types /reload. prepare(sim) sets up the new client before it logs in, as an expedition resumes then;
-- the simulator logs it in by itself, so its login is wrapped.
function Client.reload(sim, prepare)
	local Sim = getmetatable(sim).__index
	local login = Sim.login
	function Sim.login(reloaded, options)
		Sim.login = login
		prepare(reloaded)
		return login(reloaded, options)
	end
	return sim:reload()
end

-- Types /uncharted and stops the clock while the first walk is being searched.
function Client.startSearching(sim)
	sim.G.SlashCmdList.UNCHARTEDFOREVER()
	for _ = 1, 100 do
		if sim.G.ShortestPathStandIn.searching then
			return
		end
		sim:advance(0.01)
	end
	error("no walk was searched")
end

-- One scripted zone as two entries of ns.Zones and ns.Walks. Its areas' names start from `firstID`.
local function scriptZone(id, zone, firstID)
	local areas, keys = {}, {}
	for i, stop in ipairs(zone.stops) do
		local key = ("%d:0:9:9"):format(i * 10)
		keys[i] = ("%q"):format(key)
		local spots = {}
		for n, spot in ipairs({ stop, unpack(stop.backups or {}) }) do
			spots[n] = ("{ %g, %g, 50 }"):format(spot[1], spot[2])
		end
		areas[i] = ("[%q] = { ids = { %d }, faction = %s, stops = { %s } }"):format(
			key,
			firstID + i - 1,
			stop.faction and ("%q"):format(stop.faction) or "nil",
			table.concat(spots, ", ")
		)
	end
	local rows = {}
	for i, row in ipairs(zone.walks or {}) do
		local yards = {}
		for j, walk in ipairs(row) do
			yards[j] = tostring(walk)
		end
		rows[i] = "{ " .. table.concat(yards, ", ") .. " }"
	end
	return ("[%d] = { size = { 1000, 1000 }, level = %s, faction = %s, areas = { %s } }"):format(
		id,
		tostring(zone.level),
		zone.faction and ("%q"):format(zone.faction) or "nil",
		table.concat(areas, ", ")
	),
		zone.walks and ("[%d] = { areas = { %s }, %s }"):format(id, table.concat(keys, ", "), table.concat(rows, ", "))
end

-- Options for a scenario whose addon has Searing Gorge alone in place of the generated data, its map made 1000 yards
-- wide and high. stops: { x, y } each, whose areas are named "Gebiet 1" and on. walks[n][m]: yards from stop n to m,
-- false for no way on foot; without it no distances are known. A stop's `faction` makes its area
-- that faction's capital, and its `backups` are the area's backup spots, { x, y } each.
-- others[zoneID]: further zones, as { stops, walks, level, faction }, with areas named "Gebiet 142801" and on.
function Client.scripted(stops, walks, others)
	local zones, distances = {}, {}
	zones[1], distances[1] = scriptZone(Client.SEARING_GORGE, { stops = stops, walks = walks }, 1)
	for id, zone in pairs(others or {}) do
		zones[#zones + 1], distances[#distances + 1] = scriptZone(id, zone, id * 100 + 1)
	end
	scripted = scripted + 1
	local folder = ("tools/.cache/scripted/%s%d"):format(group, scripted)
	assert(os.execute(("mkdir -p %s/Data && cp -r *.toc *.lua Locales %s"):format(folder, folder)) == 0)
	local function write(name, text)
		local file = assert(io.open(folder .. "/Data/" .. name, "w"))
		file:write("local _, ns = ...\n" .. text)
		file:close()
	end
	write("Areas.lua", ("ns.Zones = { %s }"):format(table.concat(zones, ", ")))
	write("Walks.lua", ("ns.Walks = { %s }"):format(table.concat(distances, ", ")))
	write("Corrections.lua", "")
	return { addon = false, addons = { { folder, "UnchartedForever" }, unpack(Client.addons) } }
end

function Client.overlay(offsetX, offsetY, textureWidth, textureHeight)
	return { offsetX = offsetX, offsetY = offsetY, textureWidth = textureWidth, textureHeight = textureHeight }
end

function Client.titles(sim)
	local route, titles = sim.G.ShortestPathStandIn.route, {}
	for i, stop in ipairs(route and route.stops or {}) do
		titles[i] = stop.title
	end
	return titles
end

function Client.expectTitles(sim, expected)
	local got = table.concat(Client.titles(sim), ", ")
	assert(got == expected, ("stops sent: %s; expected: %s"):format(got, expected))
end

-- The client reports one more explored overlay, as { offsetX, offsetY, textureWidth, textureHeight }.
function Client.discover(sim, explored, area)
	explored[#explored + 1] = Client.overlay(unpack(area))
	sim:event("MAP_EXPLORATION_UPDATED")
end

-- What the player reads in the tracker section, top to bottom and joined with " | ", or nil while it is not on screen.
function Client.tracker(sim)
	local section = sim.G.UnchartedForeverObjectiveTracker
	if not (section and section:IsVisible()) then
		return nil
	end
	local texts = {}
	local function read(frame)
		for _, region in ipairs({ frame:GetRegions() }) do
			local text = region:IsObjectType("FontString") and region:IsVisible() and region:GetText()
			if text and text:find("%w") then
				texts[#texts + 1] = text
			end
		end
		for _, child in ipairs({ frame:GetChildren() }) do
			if child:IsVisible() then
				read(child)
			end
		end
	end
	read(section)
	return table.concat(texts, " | ")
end

function Client.expectTracker(sim, expected, when)
	local got = Client.tracker(sim)
	assert(got == expected, ("%s, the tracker shows %s; expected %s"):format(when, tostring(got), tostring(expected)))
end

-- Right-clicks a part of the section, its header by default, and gives the menu's rows by their text.
function Client.openMenu(sim, frame, script)
	frame = frame or sim.G.UnchartedForeverObjectiveTracker.Header
	sim:input(function()
		sim.widgets.dispatch(frame, script or "OnMouseUp", "RightButton")
	end)
	return Client.menuRows(sim.G.ForeverCoreContextMenu)
end

-- An open menu's rows by their text.
function Client.menuRows(menu)
	local rows = {}
	for _, row in ipairs(menu.rows) do
		if row:IsShown() and row:GetText() then
			rows[row:GetText()] = row
		end
	end
	return rows
end

-- The rows under "Bring back an area" in the section's menu, by their text, or nil when the menu leaves it out.
function Client.openBringBack(sim)
	local row = Client.openMenu(sim)["Bring back an area"]
	if row then
		sim:click(row)
		return Client.menuRows(sim.G.ForeverCoreContextMenu2)
	end
end

function Client.choose(sim, text)
	sim:click(assert(Client.openMenu(sim)[text], "the menu offers " .. text))
end

-- Places the client in the world for the real Shortest Path Forever, which measures there and not on the map, and
-- lets it unpack its walking maps. zone: { map, instance, north, south, west, east }, the edges in yards. The other
-- zones lie where Shortest Path has them, and nowhere without a region there. Gives a function that stands the player
-- at a place on the zone's map.
function Client.enterWorld(sim, zone)
	local regions = {}
	assert(loadfile(Client.realAddons[2][1] .. "/Data/Zones.lua"))("ShortestPathForever", regions)
	local function world(x, y)
		return zone.north + (zone.south - zone.north) * y, zone.west + (zone.east - zone.west) * x
	end
	sim.impl["C_Map.GetWorldPosFromMapPos"] = function(map, position)
		if map ~= zone.map then
			local region = regions.Zones[map]
			if not region then
				return nil
			end
			local x, y = position:GetXY()
			return region.map,
				sim.G.CreateVector2D(
					region.maxX + (region.minX - region.maxX) * y,
					region.maxY + (region.minY - region.maxY) * x
				)
		end
		return zone.instance, sim.G.CreateVector2D(world(position:GetXY()))
	end
	sim.impl["C_Map.GetMapPosFromWorldPos"] = function(_, position)
		local north, west = position:GetXY()
		local x, y = (west - zone.west) / (zone.east - zone.west), (north - zone.north) / (zone.south - zone.north)
		return zone.map, sim.G.CreateVector2D(x, y)
	end
	-- The simulator lacks the client's own.
	local encoding = dofile(Client.realAddons[2][1] .. "/tools/nav_encoding.lua")
	sim.impl["C_EncodingUtil.DecodeBase64"] = encoding.DecodeBase64
	sim.impl["C_EncodingUtil.DecompressString"] = encoding.DecompressString
	return function(x, y)
		local player = sim.world.player
		player.map, player.x, player.y, player.instance = zone.map, x, y, zone.instance
		player.worldY, player.worldX = world(x, y) -- the simulator's names for UnitPosition's first and second answer
	end
end

-- Waits for the real Shortest Path Forever to guide the player along a tour.
function Client.awaitJourney(sim)
	for _ = 1, 3000 do
		sim:advance(1 / 60)
		local journey = sim.G.ShortestPathForever.API.Journey()
		if journey and journey.owner == "UnchartedForever" then
			return journey
		end
	end
	error("no journey: " .. tostring(sim.chat[#sim.chat]))
end

-- Another addon sends the player on a journey of its own.
function Client.takeOver(sim)
	sim:runAs(
		"OtherAddon",
		[[
		ShortestPathForever.API.NavigateRoute("OtherAddon", { { map = 1427, x = 0.5, y = 0.5, title = "Theirs" } })
	]]
	)
end

-- Puts these zones on a continent of their own, away from the player's.
function Client.putOverseas(sim, ...)
	local overseas = {}
	for _, zoneID in ipairs({ ... }) do
		overseas[zoneID] = true
	end
	sim.impl["C_Map.GetWorldPosFromMapPos"] = function(map, position)
		local x, y = position:GetXY()
		return overseas[map] and 1 or 0, sim.G.CreateVector2D(-1000 * y, -1000 * x)
	end
end

-- Names a file's scenarios after it, so that tools/gate can run each file without the runner's own exercise.
function Client.group(name, scenario)
	group = name
	return function(title, ...)
		scenario(name .. ": " .. title, ...)
	end
end

return Client
