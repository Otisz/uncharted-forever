-- A stand-in for Shortest Path Forever's public API, written from its docs/api.md. ShortestPathStandIn is the
-- scenario's side of it, set before login or changed after: `route` is the journey under way as { owner, stops },
-- `journeysOff` the player's own switch, `without` a function an older version lacks, or "API" for all of them.
-- `walk(target)` answers a walking search from the player in yards; without it, or with false, there is no way on foot.
-- `measured` lists the searches started as { from, target }, `searching` is the one under way, and `refuseWalk(from)`
-- may give a reason to refuse one. `loading` is true while the addon is still building its data.
-- `noRoute(target)` is true where no transport leads either, which only a target with a height shows;
-- `planned` lists the routes asked for as { from, target }.
-- `travel(map, x, y)` answers an estimate in seconds, nil without a route; without it every place is a minute away.
-- `estimated` lists the estimates asked for as { from, map, x, y }, and `refuseEstimate(from)` may give a reason to
-- refuse one.
-- `sent` counts the routes accepted. While the player is dead, `Journey` answers with the run to their corpse.
ShortestPathStandIn = ShortestPathStandIn or {}
local state = ShortestPathStandIn

local API = { version = 2, minor = 18 }
ShortestPathForever = { API = API }

local ended = {}
state.measured, state.planned, state.estimated, state.sent = {}, {}, {}, 0

local subscribers = {}

-- Told on the next frame, once however much changed in this one.
local queued = false
local function stopChanged()
	if queued then
		return
	end
	queued = true
	C_Timer.After(0, function()
		queued = false
		for _, callback in ipairs(subscribers) do
			callback({ stop = true })
		end
	end)
end

local function finish(reason)
	if state.route then
		ended[state.route.owner] = reason
		state.route = nil
		stopChanged()
	end
end

function state.Clear()
	finish("cleared")
end

-- The player reaches the first of several stops.
function state.Advance()
	table.remove(state.route.stops, 1)
	stopChanged()
end

function state.TurnJourneysOff()
	state.journeysOff = true
	finish("cleared")
end

function API.NavigateRoute(owner, stops)
	if InCombatLockdown() or IsInInstance() or state.loading or state.journeysOff or #stops < 1 or #stops > 64 then
		return false
	end
	local copy = {}
	for i, stop in ipairs(stops) do
		copy[i] = { map = stop.map, x = stop.x, y = stop.y, title = stop.title, hold = stop.hold }
	end
	if state.route and state.route.owner ~= owner then
		finish("replaced")
	end
	ended[owner] = nil
	state.route = { owner = owner, stops = copy }
	state.sent = state.sent + 1
	stopChanged()
	return true
end

-- Searches pause in combat, and never answer inside the call.
function API.EstimateWalks(owner, from, targets, callback)
	assert(type(owner) == "string" and #targets == 1, "one target from one owner is all the stand-in takes")
	local refusal = state.loading and "loading"
		or InCombatLockdown() and "combat"
		or state.refuseWalk and state.refuseWalk(from)
	if refusal then
		return nil, refusal
	end
	local search = { from = from, target = targets[1] }
	state.measured[#state.measured + 1], state.searching = search, search
	local function answer()
		if state.searching ~= search then
			return
		elseif InCombatLockdown() then
			C_Timer.After(0.05, answer)
			return
		end
		state.searching = nil
		callback({ state.walk and state.walk(search.target) or false })
	end
	C_Timer.After(0.05, answer)
	return function()
		if state.searching == search then
			state.searching = nil
		end
	end
end

-- Refuses and pauses as EstimateWalks does.
function API.PlanRoute(owner, from, target, callback)
	assert(type(owner) == "string" and type(callback) == "function", "an owner and a callback are needed")
	local refusal = state.loading and "loading"
		or InCombatLockdown() and "combat"
		or state.refuseWalk and state.refuseWalk(from)
	if refusal then
		return nil, refusal
	end
	local route = { from = from, target = target }
	state.planned[#state.planned + 1], state.planning = route, route
	local function answer()
		if state.planning ~= route then
			return
		elseif InCombatLockdown() then
			C_Timer.After(0.05, answer)
			return
		end
		state.planning = nil
		if target.z and state.noRoute and state.noRoute(target) then
			callback(nil, "unreachable")
		else
			callback({ seconds = 60, legs = {} })
		end
	end
	C_Timer.After(0.05, answer)
	return function()
		if state.planning == route then
			state.planning = nil
		end
	end
end

-- Answers inside the call, unlike the searches.
function API.Estimate(fromMap, fromX, fromY, toMap, toX, toY)
	assert(fromMap ~= "player" or fromX == nil and fromY == nil, "the player's place has no fractions")
	local refusal = InCombatLockdown() and "combat"
		or state.loading and "loading"
		or fromMap == "player" and IsInInstance() and "unavailable"
		or state.refuseEstimate and state.refuseEstimate(fromMap)
	if refusal then
		return nil, refusal
	end
	state.estimated[#state.estimated + 1] = { from = fromMap, map = toMap, x = toX, y = toY }
	if not state.travel then
		return 60
	end
	local seconds = state.travel(toMap, toX, toY)
	if seconds then
		return seconds
	end
	return nil, "unreachable"
end

function API.CurrentStop(owner)
	if state.route and state.route.owner == owner then
		return 1
	end
	return nil, "none"
end

function API.Cancel(owner)
	if not API.CurrentStop(owner) then
		return false
	end
	finish("cancelled")
	return true
end

function API.Ended(owner)
	if state.loading then
		return nil, "loading"
	end
	return ended[owner], not ended[owner] and "none" or nil
end

function API.Journey()
	if state.loading then
		return nil, "loading"
	end
	if UnitIsDeadOrGhost("player") then
		return { goal = { map = 1427, x = 0.9, y = 0.9, title = "Corpse" } }
	end
	if not state.route then
		return nil, "none"
	end
	local goal = state.route.stops[1]
	return { owner = state.route.owner, goal = { map = goal.map, x = goal.x, y = goal.y, title = goal.title } }
end

function API.Subscribe(callback)
	subscribers[#subscribers + 1] = callback
end

function API.Guidance()
	if state.loading then
		return nil, "loading"
	end
	return nil, state.journeysOff and "disabled" or "none"
end

if state.without == "API" then
	ShortestPathForever.API = nil
elseif state.without then
	API[state.without] = nil
end
