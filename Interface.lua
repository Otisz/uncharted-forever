local _, ns = ...

local function say(key, ...)
	print("|cffffd100Uncharted Forever:|r " .. ns.Text[key]:format(...))
end

local function toggle()
	if ns.Expedition.IsRunning() then
		ns.Expedition.Stop()
		return
	end
	local problem, zone = ns.Expedition.Start()
	if problem then
		say(problem, zone)
	end
end

SLASH_UNCHARTEDFOREVER1 = "/uncharted"
SlashCmdList.UNCHARTEDFOREVER = toggle
UnchartedForever_OnAddonCompartmentClick = toggle

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	local problem = ns.Expedition.Problem()
	if problem then
		say(problem)
	end
end)

ns.Discovery.OnExploration(function()
	local news, zone = ns.Expedition.DropDiscovered()
	if news then
		say(news, zone)
	end
end)
