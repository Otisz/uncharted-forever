local _, ns = ...

-- What is saved for this character. setAside[zoneID][areaKey] is the reason, a key of ns.SetAside.REASONS, or false
-- once the player brought the area back.
local DEFAULTS = { setAside = {} }

-- Whatever is missing or damaged reads as its default.
function ns.Saved()
	if type(UnchartedForeverCharDB) ~= "table" then
		UnchartedForeverCharDB = {}
	end
	local saved = UnchartedForeverCharDB
	for key, default in pairs(DEFAULTS) do
		if type(saved[key]) ~= type(default) then
			saved[key] = type(default) == "table" and CopyTable(default) or default
		end
	end
	return saved
end
