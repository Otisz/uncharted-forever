-- Print "uiMapID level" for every zone Shortest Path Forever knows a minimum level for. Run from its checkout.
local ns = {}
assert(loadfile("Data/Zones.lua"))("ShortestPathForever", ns)
for id, zone in pairs(ns.Zones) do
	if zone.low then
		print(id, zone.low)
	end
end
