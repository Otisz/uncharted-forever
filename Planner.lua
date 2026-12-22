local _, ns = ...

-- Pure logic with no game calls. Distances are in yards.
local Planner = {}
ns.Planner = Planner

local LONGEST_MOVE = 3 -- stops moved together; longer runs are only turned round
local LONGEST_RUN = 8 -- stops in each run of a shuffle
local SHUFFLES = 4 -- for each stop

local function straight(a, b, size)
	return math.sqrt(((a.x - b.x) * size[1]) ^ 2 + ((a.y - b.y) * size[2]) ^ 2)
end

-- A function that answers the yards on foot from one stop to another by a zone's ns.Walks, false or nil without a walk.
function Planner.Walk(walks)
	local row = {}
	for i, key in ipairs(walks and walks.areas or {}) do
		row[key] = i
	end
	return function(a, b)
		local from, to = row[a.key], row[b.key]
		return from and to and walks[from][to]
	end
end

-- yards[i][j] from stop i to stop j, straight where no walk is known.
local function distances(stops, size, walks, pause)
	local walk = Planner.Walk(walks)
	local yards = {}
	for i, a in ipairs(stops) do
		pause()
		yards[i] = {}
		for j, b in ipairs(stops) do
			yards[i][j] = walk(a, b) or straight(a, b, size)
		end
	end
	return yards
end

-- order[0] is the start, which is 0 in yards too.
local function nearestNext(yards)
	local order, used = { [0] = 0 }, {}
	for n = 1, #yards do
		local here, nearest = yards[order[n - 1]], nil
		for i = 1, #yards do
			if not used[i] and (not nearest or here[i] < here[nearest]) then
				nearest = i
			end
		end
		order[n], used[nearest] = nearest, true
	end
	return order
end

local function reverse(order, i, j)
	while i < j do
		order[i], order[j] = order[j], order[i]
		i, j = i + 1, j - 1
	end
end

-- order[i..j] and order[j + 1..k] change places.
local function swap(order, i, j, k)
	reverse(order, i, j)
	reverse(order, j + 1, k)
	reverse(order, i, k)
end

-- Shortens the order until neither turning a run of stops round nor moving a short run elsewhere, either way round,
-- helps. A walk can be longer one way than the other.
local function improve(order, yards, pause)
	local n = #order

	local function changeAt(i)
		local before, first = yards[order[i - 1]], order[i]
		local there, back = 0, 0
		for j = i, n do
			if j > i then
				there = there + yards[order[j - 1]][order[j]]
				back = back + yards[order[j]][order[j - 1]]
			end
			local last, after = order[j], order[j + 1]
			local old = before[first] + there + (after and yards[last][after] or 0)
			if before[last] + back + (after and yards[first][after] or 0) < old - 0.01 then
				reverse(order, i, j)
				return true
			end
			if j - i < LONGEST_MOVE then
				local saved = old - (after and before[after] or 0) - 0.01
				local fromLast, fromFirst = yards[last], yards[first]
				for k = 0, n do
					if k < i - 1 or k > j then
						local left, right = yards[order[k]], order[k + 1]
						local gap = right and left[right] or 0
						local ahead = left[first] + there + (right and fromLast[right] or 0) - gap
						local turned = left[last] + back + (right and fromFirst[right] or 0) - gap
						if ahead < saved or turned < saved then
							if turned < ahead then
								reverse(order, i, j)
							end
							if k > j then
								swap(order, i, j, k)
							else
								swap(order, k + 1, i - 1, j)
							end
							return true
						end
					end
				end
			end
		end
	end

	local i, unchanged = 1, 0
	while unchanged < n do
		pause()
		if changeAt(i) then
			unchanged = 0
		else
			i, unchanged = i % n + 1, unchanged + 1
		end
	end
end

local function length(order, yards)
	local total = 0
	for i = 1, #order do
		total = total + yards[order[i - 1]][order[i]]
	end
	return total
end

-- Makes two neighbouring runs of the order change places over and over, keeping what comes out shorter: improve alone
-- stops at the first order it cannot better. The runs come from a fixed sequence, so that a tour never
-- depends on luck.
local function search(order, yards, pause)
	improve(order, yards, pause)
	local n, best, seed = #order, length(order, yards), 1
	local function random(limit)
		seed = seed * 16807 % 2147483647
		return seed % limit + 1
	end
	for _ = 1, n > 3 and SHUFFLES * n or 0 do
		local try = { [0] = 0, unpack(order) }
		local i = random(n - 1)
		local j = math.min(i + random(LONGEST_RUN) - 1, n - 1)
		swap(try, i, j, math.min(j + random(LONGEST_RUN), n))
		improve(try, yards, pause)
		local yardsOfTry = length(try, yards)
		if yardsOfTry < best then
			order, best = try, yardsOfTry
		end
	end
	return order
end

-- The stops in the order that makes the shortest way from `start` through all of them, ending anywhere.
-- size: the zone map's in yards. walks: the zone's ns.Walks. measure(stop): the walk from the player to a stop, or
-- false where there is none. pause(): called often enough to spread the work over frames.
function Planner.Order(start, stops, size, walks, measure, pause)
	local yards = distances(stops, size, walks, pause)
	yards[0] = {}
	for i, stop in ipairs(stops) do
		yards[0][i] = straight(start, stop, size)
	end
	-- A walk is never shorter than the straight line, so once the best order starts with a measured walk no other can
	-- beat it.
	local order, measured = search(nearestNext(yards), yards, pause), {}
	while #stops > 1 and not measured[order[1]] do
		local first = order[1]
		measured[first] = true
		local walk = measure(stops[first])
		if walk and walk ~= yards[0][first] then
			yards[0][first] = walk
			order = search(order, yards, pause)
		end
	end
	local ordered = {}
	for i, stop in ipairs(order) do
		ordered[i] = stops[stop]
	end
	return ordered
end
