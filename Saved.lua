local _, ns = ...

-- What is saved for this character. setAside[zoneID][areaKey] is the reason, a key of ns.SetAside.REASONS, or false
-- once the player brought the area back. The allow keys are the settings that widen the choice of the next zone.
ns.SAVED_DEFAULTS = { setAside = {}, allowAboveLevel = false, allowEnemyTerritory = false }

-- Whatever is missing or damaged reads as its default.
function ns.Saved()
	if type(UnchartedForeverCharDB) ~= "table" then
		UnchartedForeverCharDB = {}
	end
	local saved = UnchartedForeverCharDB
	for key, default in pairs(ns.SAVED_DEFAULTS) do
		if type(saved[key]) ~= type(default) then
			saved[key] = type(default) == "table" and CopyTable(default) or default
		end
	end
	return saved
end
