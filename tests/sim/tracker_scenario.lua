-- luacheck: globals scenario
-- The expedition's section in the shared Forever tracker column.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("tracker", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

scenario("the section shows the zone and its progress while an expedition runs", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	explored[1] = Client.overlay(250, 170, 512, 384) -- The Cauldron
	sim:login()
	sim:advance(3)
	Client.expectTracker(sim, nil, "before starting")
	Client.start(sim)
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 1/7", "under way")
	sim:slash("/uncharted")
	sim:advance(1)
	Client.expectTracker(sim, nil, "stopped")
end)

scenario("each discovery counts at once, in combat too", WITH_SHORTEST_PATH, function(sim)
	local explored = Client.setUp(sim)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	Client.discover(sim, explored, { 85, 30, 512, 512 })
	sim:advance(0.1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 1/7", "after a discovery")
	sim:enterCombat()
	Client.discover(sim, explored, { 250, 170, 512, 384 })
	sim:advance(0.1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7", "after one in combat")
	sim:leaveCombat()
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 2/7", "after the fight")
end)

scenario("the section says when the tour is being planned", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	local loading = true
	sim.G.ShortestPathStandIn = {
		refuseWalk = function()
			return loading and "loading"
		end,
	}
	sim:login()
	sim:advance(3)
	sim:slash("/uncharted")
	sim:advance(1)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 0/7 | Planning the tour", "while planning")
	loading = false
	sim:advance(3)
	Client.expectTracker(sim, "Expedition | Sengende Schlucht 0/7", "once guided")
end)

-- Right-clicks a part of the section and gives the menu's rows by their text.
local function openMenu(sim, frame, script)
	sim:input(function()
		sim.widgets.dispatch(frame, script, "RightButton")
	end)
	local rows = {}
	for _, row in ipairs(sim.G.ForeverCoreContextMenu.rows) do
		if row:IsShown() and row:GetText() then
			rows[row:GetText()] = row
		end
	end
	return rows
end

for _, part in ipairs({ "header", "zone's line" }) do
	scenario("the menu on the " .. part .. " stops the expedition", WITH_SHORTEST_PATH, function(sim)
		Client.setUp(sim)
		sim:login()
		sim:advance(3)
		Client.start(sim)
		sim:advance(1)
		local section = sim.G.UnchartedForeverObjectiveTracker
		local menu
		if part == "header" then
			menu = openMenu(sim, section.Header, "OnMouseUp")
		else
			menu = openMenu(sim, section.firstBlock.HeaderButton, "OnClick")
		end
		sim:click(assert(menu["Stop"], "the menu offers Stop"))
		assert(not sim.G.ShortestPathStandIn.route, "the journey is cancelled")
		sim:advance(1)
		Client.expectTracker(sim, nil, "stopped from the menu")
	end)
end

scenario("clearing the journey in Shortest Path takes the section away", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	sim.G.ShortestPathStandIn.Clear()
	sim:advance(1)
	Client.expectTracker(sim, nil, "cleared")
end)

scenario("an expedition stopped in combat leaves the column after it", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim:login()
	sim:advance(3)
	Client.start(sim)
	sim:advance(1)
	sim:enterCombat()
	local menu = openMenu(sim, sim.G.UnchartedForeverObjectiveTracker.Header, "OnMouseUp")
	sim:click(assert(menu["Stop"], "the menu offers Stop in combat"))
	assert(not sim.G.ShortestPathStandIn.route, "the journey is cancelled at once")
	menu = openMenu(sim, sim.G.UnchartedForeverObjectiveTracker.Header, "OnMouseUp")
	assert(not menu["Stop"], "there is nothing left to stop")
	sim:leaveCombat()
	sim:advance(1)
	Client.expectTracker(sim, nil, "after the fight")
end)
