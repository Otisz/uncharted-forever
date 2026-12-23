local addonName, ns = ...

-- The addon's page in the game's own settings.
local SettingsPage = {}
ns.SettingsPage = SettingsPage

local category

-- Rows made or inserted by an addon's own code taint the whole settings list, and Blizzard's protected buttons in it
-- are then blocked in the addon's name.
local function addCheckbox(key)
	local setting = Settings.RegisterAddOnSetting(
		category,
		addonName .. "_" .. key,
		key,
		ns.Saved(),
		Settings.VarType.Boolean,
		ns.Text[key],
		ns.SAVED_DEFAULTS[key]
	)
	local createRow = Settings.CreateCheckboxInitializer
	if CreateSecureDelegate then -- not every build of the client has it
		createRow = CreateSecureDelegate(createRow)
	end
	Settings.RegisterInitializer(category, createRow(setting, nil, ns.Text[key .. "Tooltip"]))
end

-- Needs the saved file, which the client loads before PLAYER_LOGIN.
function SettingsPage.Create()
	category = Settings.RegisterVerticalLayoutCategory(ns.Text.addon)
	addCheckbox("allowAboveLevel")
	addCheckbox("allowEnemyTerritory")
	addCheckbox("continentFirst")
	Settings.RegisterAddOnCategory(category)
end

-- False in combat, when the client keeps its settings closed to addons.
function SettingsPage.Open()
	return ForeverCore.OpenSettingsPanel(category:GetID())
end
