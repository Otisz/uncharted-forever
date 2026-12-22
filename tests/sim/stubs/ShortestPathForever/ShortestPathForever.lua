-- A stand-in for Shortest Path Forever's public API, written from its docs/api.md. ShortestPathStandIn is the
-- scenario's side of it, set before login or changed after: `route` is the journey under way as { owner, stops },
-- `journeysOff` the player's own switch, `without` a function an older version lacks, or "API" for all of them.
ShortestPathStandIn = ShortestPathStandIn or {}
local state = ShortestPathStandIn

local API = { version = 2, minor = 18 }
ShortestPathForever = { API = API }

local ended = {}

local function finish(reason)
	if state.route then
		ended[state.route.owner] = reason
		state.route = nil
	end
end

function state.Clear()
	finish("cleared")
end

function state.TurnJourneysOff()
	state.journeysOff = true
	finish("cleared")
end

function API.NavigateRoute(owner, stops)
	if InCombatLockdown() or state.journeysOff or #stops < 1 or #stops > 64 then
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
	return true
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
	return ended[owner], not ended[owner] and "none" or nil
end

function API.Guidance()
	return nil, state.journeysOff and "disabled" or "none"
end

if state.without == "API" then
	ShortestPathForever.API = nil
elseif state.without then
	API[state.without] = nil
end
