std = "lua51"
max_line_length = 120
exclude_files = { "tools/.cache/**", "Data/Areas.lua", "Data/Walks.lua" }
globals = {
	"SLASH_UNCHARTEDFOREVER1",
	"SlashCmdList",
	"UnchartedForeverCharDB",
	"UnchartedForever_OnAddonCompartmentClick",
}
read_globals = {
	"C_AddOns",
	"C_Map",
	"C_MapExplorationInfo",
	"C_Timer",
	"CopyTable",
	"CreateFrame",
	"CreateSecureDelegate",
	"CreateVector2D",
	"ForeverCore",
	"GetTime",
	"InCombatLockdown",
	"IsInInstance",
	"Settings",
	"ShortestPathForever",
	"UIParent",
	"UnitFactionGroup",
	"UnitIsDeadOrGhost",
	"UnitLevel",
	"debugprofilestop",
}
files["tests/sim/stubs"] = {
	globals = { "ShortestPathForever", "ShortestPathStandIn" },
	read_globals = { "C_Timer" },
}
