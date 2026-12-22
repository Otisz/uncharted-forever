local _, ns = ...

local function say(key, ...)
	print("|cffffd100Uncharted Forever:|r " .. ns.Text[key]:format(...))
end

local function toggle()
	if ns.Expedition.IsRunning() then
		ns.Expedition.Stop()
	else
		ns.Expedition.Start()
	end
end

ns.Expedition.OnNews(say)

SLASH_UNCHARTEDFOREVER1 = "/uncharted"
SlashCmdList.UNCHARTEDFOREVER = toggle
UnchartedForever_OnAddonCompartmentClick = toggle

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	local problem = ns.Expedition.Problem()
	if problem then
		say(problem)
		return
	end
	ns.Tracker.Create()
	ns.Expedition.OnChange(ns.Tracker.Refresh)
end)

ns.Discovery.OnExploration(ns.Expedition.DropDiscovered)
