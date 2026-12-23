local _, ns = ...

-- What is saved for this character. setAside[zoneID][areaKey] is the reason, a key of ns.SetAside.REASONS, or false
-- once the player brought the area back. The allow keys are the settings that widen the choice of the next zone, and
-- continentFirst the one that keeps it on the player's continent while it can.
-- expedition is { state, zone, entry, moved }, empty without one: state is "active" or "paused", entry the key of the
-- area the zone is to be entered at, and moved true until the player is told of a zone they didn't start in.
ns.SAVED_DEFAULTS = {
	setAside = {},
	expedition = {},
	allowAboveLevel = false,
	allowEnemyTerritory = false,
	continentFirst = true,
}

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
