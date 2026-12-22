-- Hand corrections, applied over the generated Data/Areas.lua. Regenerating never touches this file.
-- ns.Corrections[uiMapID]["offsetX:offsetY:width:height"] replaces the fields it names:
--   stops = { { x, y }, ... } better spots, main stop first
--   unusable = "why" an exception: the area has no usable stop
local _, ns = ...

ns.Corrections = {}

for id, areas in pairs(ns.Corrections) do
	for key, fields in pairs(areas) do
		local area = ns.Zones[id] and ns.Zones[id].areas[key]
		if area then
			for name, value in pairs(fields) do
				area[name] = value
			end
		end
	end
end
