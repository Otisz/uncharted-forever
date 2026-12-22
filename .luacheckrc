std = "lua51"
max_line_length = 120
exclude_files = { "tools/.cache/**", "Data/Areas.lua", "Data/Walks.lua" }
globals = {
	"SLASH_UNCHARTEDFOREVER1",
	"SlashCmdList",
	"UnchartedForever_OnAddonCompartmentClick",
}
read_globals = {
	"C_AddOns",
	"C_Map",
	"C_MapExplorationInfo",
	"CreateFrame",
	"CreateVector2D",
	"ForeverCore",
	"InCombatLockdown",
	"IsInInstance",
	"ShortestPathForever",
	"UnitIsDeadOrGhost",
	"debugprofilestop",
}
files["tests/sim/stubs"] = {
	globals = { "ShortestPathForever", "ShortestPathStandIn" },
	read_globals = { "C_Timer" },
}
