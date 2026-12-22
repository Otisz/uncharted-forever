local _, ns = ...

-- The expedition's section in the tracker column all Forever addons share.
local Tracker = {}
ns.Tracker = Tracker

local ORDER = 5 -- no other Forever addon's; ForeverCore's wow-forever-addon skill lists theirs under WFA-5
local BLOCK, STATE = "zone", "state"
local MENU_EXTENT = 400 -- pixels, 20 rows; a longer list scrolls

local section
local Mixin = {}

-- The block's title and the line under it, if any. Without a zone yet, the state is all there is to show.
local function describe(status)
	local state = status.state and ns.Text[status.state]
	if not status.zone then
		return state
	end
	return ns.Text.progress:format(status.zone, status.discovered, status.total), state
end

-- Only drawn blocks keep the section on screen, so without an expedition it goes away.
function Mixin:LayoutContents()
	local status = ns.Expedition.Status()
	if not status then
		return
	end
	local block = self:GetBlock(BLOCK)
	local title, state = describe(status)
	block:SetHeader(title)
	if state then
		block:AddObjective(STATE, state, nil, true)
	end
	self:LayoutBlock(block)
end

function Mixin:OnBlockHeaderClick(block, button)
	return ForeverCore.TrackerHost.HandleBlockHeaderClick(self, block, button)
end

local function listSetAside(menu, areas)
	menu:SetScrollMode(MENU_EXTENT)
	for _, area in ipairs(areas) do
		menu:CreateButton(ns.Text.areaSetAside:format(area.name, ns.Text[area.reason]), function()
			ns.Expedition.BringBack(area)
		end)
	end
end

local function fillMenu(_, menu)
	-- An expedition that ends in combat stays on screen until the column may lay out again.
	if ns.Expedition.IsRunning() then
		if ns.Expedition.IsPaused() then
			menu:Primary(ns.Text.resume, ns.Expedition.Resume)
		else
			menu:Primary(ns.Text.pause, ns.Expedition.Pause)
		end
		local current = ns.Expedition.CurrentArea()
		if current then
			menu:Action(ns.Text.skip, function()
				ns.Expedition.Skip(current)
			end)
		end
		local other = ns.Expedition.OtherZone()
		if other then
			menu:Action(ns.Text.chartInstead, function()
				ns.Expedition.ChartInstead(other)
			end)
		end
		local areas = ns.Expedition.AreasSetAside()
		if #areas > 0 then
			listSetAside(menu:Submenu(ns.Text.bringBack), areas)
		end
		menu:Open(ns.Text.settings, ns.SettingsPage.Open)
		menu:End(ns.Text.stop, ns.Expedition.Stop)
	end
end

-- Whether the ForeverCore that Shortest Path brings has every function used here.
function Tracker.IsSupported()
	local core = ForeverCore
	local shared, host = core and core.TrackerSection, core and core.TrackerHost
	return shared ~= nil
		and host ~= nil
		and type(shared.Create) == "function"
		and type(shared.UpdateText) == "function"
		and type(host.HandleBlockHeaderClick) == "function"
		and type(core.ContextMenu) == "function"
		and type(core.OpenSettingsPanel) == "function"
end

-- Needs a supported ForeverCore.
function Tracker.Create()
	section = ForeverCore.TrackerSection.Create("UnchartedForeverObjectiveTracker", Mixin, {
		order = ORDER,
		header = ns.Text.expedition,
		contract = { menu = fillMenu },
	})
end

local menuOwner

-- Offers the areas set aside without the section, which is only there during an expedition. False when there are none.
function Tracker.OpenBringBack()
	local areas = ns.Expedition.AreasSetAside()
	if #areas == 0 then
		return false
	end
	if not menuOwner then
		menuOwner = CreateFrame("Frame", nil, UIParent)
		menuOwner:SetSize(1, 1)
		menuOwner:SetPoint("CENTER")
	end
	ForeverCore.ContextMenu(menuOwner, function(_, menu)
		menu:CreateTitle(ns.Text.bringBack)
		listSetAside(menu, areas)
	end)
	return true
end

function Tracker.Refresh()
	if not section then
		return
	end
	section:MarkDirty()
	-- The column lays nothing out in combat, but a line already there can change its text.
	local status = ns.Expedition.Status()
	if status then
		local title, state = describe(status)
		local rows = state and { { key = STATE, text = state } }
		ForeverCore.TrackerSection.UpdateText(section, { { key = BLOCK, title = title, rows = rows } })
	end
end
