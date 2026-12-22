local _, ns = ...

local function say(key, ...)
	print("|cffffd100" .. ns.Text.addon .. ":|r " .. ns.Text[key]:format(...))
end

-- left: how many areas remain for each reason, by key of ns.Text.
local function sayOver(left)
	local parts = {}
	for _, reason in ipairs({ "aboveLevel", "enemyTerritory", "setAside", "noRoute" }) do
		if left[reason] > 0 then
			parts[#parts + 1] = ns.Text[reason]:format(left[reason])
		end
	end
	if #parts == 0 then
		say("nothingLeft")
	else
		say("over", table.concat(parts, ", "))
	end
end

local function toggle()
	if ns.Expedition.IsRunning() then
		ns.Expedition.Stop()
	else
		ns.Expedition.Start()
	end
end

ns.Expedition.OnNews(function(key, ...)
	if key == "over" then
		sayOver(...)
	else
		say(key, ...)
	end
end)

SLASH_UNCHARTEDFOREVER1 = "/uncharted"
SlashCmdList.UNCHARTEDFOREVER = toggle
UnchartedForever_OnAddonCompartmentClick = function(_, button)
	if button ~= "RightButton" or ns.Expedition.Problem() then
		toggle()
	elseif not ns.Tracker.OpenBringBack() then
		say("noneSetAside")
	end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	ns.SettingsPage.Create()
	local problem = ns.Expedition.Problem()
	if problem then
		say(problem)
		return
	end
	ns.Tracker.Create()
	ns.Expedition.OnChange(ns.Tracker.Refresh)
	ns.Expedition.Restore()
end)

ns.Discovery.OnExploration(ns.Expedition.UpdateTour)
