local _, ns = ...

-- The expedition's section in the tracker column all Forever addons share.
local Tracker = {}
ns.Tracker = Tracker

local ORDER = 5 -- no other Forever addon's; ForeverCore's wow-forever-addon skill lists theirs under WFA-5
local BLOCK = "zone"

local section
local Mixin = {}

local function progress(status)
	return ns.Text.progress:format(status.zone, status.discovered, status.total)
end

-- Only drawn blocks keep the section on screen, so without an expedition it goes away.
function Mixin:LayoutContents()
	local status = ns.Expedition.Status()
	if not status then
		return
	end
	local block = self:GetBlock(BLOCK)
	block:SetHeader(progress(status))
	if status.planning then
		block:AddObjective("state", ns.Text.planning, nil, true)
	end
	self:LayoutBlock(block)
end

function Mixin:OnBlockHeaderClick(block, button)
	return ForeverCore.TrackerHost.HandleBlockHeaderClick(self, block, button)
end

local function fillMenu(_, menu)
	-- An expedition that ends in combat stays on screen until the column may lay out again.
	if ns.Expedition.IsRunning() then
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
end

-- Needs a supported ForeverCore.
function Tracker.Create()
	section = ForeverCore.TrackerSection.Create("UnchartedForeverObjectiveTracker", Mixin, {
		order = ORDER,
		header = ns.Text.expedition,
		contract = { menu = fillMenu },
	})
end

function Tracker.Refresh()
	if not section then
		return
	end
	section:MarkDirty()
	-- The column lays nothing out in combat, but a line already there can change its text.
	local status = ns.Expedition.Status()
	if status then
		ForeverCore.TrackerSection.UpdateText(section, { { key = BLOCK, title = progress(status) } })
	end
end
