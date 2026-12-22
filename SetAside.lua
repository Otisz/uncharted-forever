local _, ns = ...

-- The undiscovered areas an expedition passes over, and why.
local SetAside = {}
ns.SetAside = SetAside

SetAside.REASONS = { skipped = true, unreachable = true, noDiscovery = true }

-- Why an area is set aside, as a key of ns.Text, or nil when it isn't.
function SetAside.Reason(zoneID, areaKey)
	local zone = ns.Saved().setAside[zoneID]
	local reason
	if type(zone) == "table" then
		reason = zone[areaKey]
	end
	local capitalOf = ns.Zones[zoneID].areas[areaKey].faction
	if reason ~= false and capitalOf and capitalOf ~= UnitFactionGroup("player") then
		return "enemyCapital"
	end
	return SetAside.REASONS[reason] and reason or nil
end

function SetAside.Put(zoneID, areaKey, reason)
	local zones = ns.Saved().setAside
	if type(zones[zoneID]) ~= "table" then
		zones[zoneID] = {}
	end
	zones[zoneID][areaKey] = reason
end

-- Saved as such, because an enemy capital would otherwise be set aside again.
function SetAside.BringBack(zoneID, areaKey)
	SetAside.Put(zoneID, areaKey, false)
end

-- A zone's undiscovered areas that aren't set aside, and how many are.
function SetAside.Tourable(zoneID)
	local areas, setAside = {}, 0
	for _, area in ipairs(ns.Discovery.Undiscovered(zoneID)) do
		if SetAside.Reason(zoneID, area.key) then
			setAside = setAside + 1
		else
			areas[#areas + 1] = area
		end
	end
	return areas, setAside
end
