-- luacheck: globals scenario
-- What planning the largest zone and choosing the next one cost a frame, by the simulator's price for the client's Lua.
local Client = dofile("tests/sim/client.lua")
scenario = Client.group("frametime", scenario)
local WITH_SHORTEST_PATH = { addons = Client.addons }

local FRAME, INSTRUCTIONS_PER_MS = 1 / 60, 100000 -- the simulator's price for the client's Lua

-- Starts an expedition and waits for its tour. No frame until then may take over 3 ms. Gives the number of frames.
local function measureFrames(sim)
	-- The limit is for planning. The tracker column draws the new section once, in the first frame, for 3 ms of its own.
	sim.G.UnchartedForeverObjectiveTracker.MarkDirty = function() end
	local function work()
		local before = sim:instructions()
		sim:advance(FRAME)
		return (sim:instructions() - before) / INSTRUCTIONS_PER_MS
	end
	local idle = math.huge
	for _ = 1, 60 do
		idle = math.min(idle, work())
	end
	local before = sim:instructions()
	sim:input(sim.G.SlashCmdList.UNCHARTEDFOREVER)
	local worst, frames = (sim:instructions() - before) / INSTRUCTIONS_PER_MS, 0
	while not sim.G.ShortestPathStandIn.route do
		worst, frames = math.max(worst, work() - idle), frames + 1
		assert(frames < 2400, "planning comes to an end")
	end
	assert(worst <= 3, ("the worst of %d frames took %.2f ms"):format(frames, worst))
	return frames
end

scenario("no frame spends over 3 ms on planning 27 areas", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	local stranglethorn = 1434
	sim.world.maps[stranglethorn] = { name = "Schlingendorntal", parent = 1415, mapType = 3 }
	sim.world.player.map = stranglethorn
	sim.G.ShortestPathStandIn = {
		walk = function() -- a long way round to the first, so that it plans again
			return #sim.G.ShortestPathStandIn.measured == 1 and 5000
		end,
	}
	sim:login()
	sim:advance(3)
	local frames = measureFrames(sim)
	assert(#Client.titles(sim) == 27, "every area is toured")
	assert(#sim.G.ShortestPathStandIn.measured > 1, "it planned again after measuring")
	assert(frames > 5, "the work is spread over frames")
end)

scenario("no frame spends over 3 ms on choosing among every zone", WITH_SHORTEST_PATH, function(sim)
	Client.setUp(sim)
	sim.world.maps[1453] = { name = "Sturmwind", parent = 1415, mapType = 3 }
	sim.world.player.map = 1453
	local work = 0
	sim.G.ShortestPathStandIn = {
		travel = function(map, x)
			local before = sim:instructions()
			while sim:instructions() - before < 2 * INSTRUCTIONS_PER_MS do -- so that two in a frame are over the limit
				work = work + 1
			end
			return map * x
		end,
	}
	sim:login()
	sim:advance(3)
	local frames = measureFrames(sim)
	assert(frames >= #sim.G.ShortestPathStandIn.estimated, "one estimate a frame")
	assert(#sim.chat == 1 and sim.chat[1]:find("Next zone: ", 1, true), "a zone was chosen")
end)
