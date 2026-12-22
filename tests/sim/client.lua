-- The client a scenario starts from: a character in Searing Gorge with nothing discovered.
local Client = { SEARING_GORGE = 1427 }

Client.addons = { { "tests/sim/stubs/ShortestPathForever", "ShortestPathForever" } }

-- `explored` is a live list of the zone's explored overlays, for scenarios to add to.
function Client.setUp(sim)
	local explored = {}
	local player = sim.world.player
	player.map, player.x, player.y = Client.SEARING_GORGE, 0.38, 0.30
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

-- Another addon sends the player on a journey of its own.
function Client.takeOver(sim)
	sim:runAs(
		"OtherAddon",
		[[
		ShortestPathForever.API.NavigateRoute("OtherAddon", { { map = 1427, x = 0.5, y = 0.5, title = "Theirs" } })
	]]
	)
end

-- Names a file's scenarios after it, so that tools/gate can run each file without the runner's own exercise.
function Client.group(name, scenario)
	return function(title, ...)
		scenario(name .. ": " .. title, ...)
	end
end

return Client
