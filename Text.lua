local _, ns = ...

-- Every line the player reads, in English. Locales replaces them on clients in other languages; a changed line needs
-- its translations changed too. Area and zone names come from the client.
ns.Text = {
	addon = "Uncharted Forever",
	missing = "Install Shortest Path Forever and turn it on: Uncharted Forever needs it to guide you.",
	outdated = "Update Shortest Path Forever: this version is too old to guide an expedition.",
	journeysOff = 'Journeys are off. Turn on "Enable journeys" in Shortest Path Forever\'s settings, then try again.',
	nextZone = "Next zone: %s.",
	nothingLeft = "Your expedition is over: there are no areas left to guide you to.",
	over = "Your expedition is over. Areas left to discover: %s.", -- one or more of the four below, with commas
	aboveLevel = "%d above your level",
	enemyTerritory = "%d in enemy territory",
	setAside = "%d set aside",
	noRoute = "%d with no route",
	spotsFailed = "No spot in %s (%s) discovered it, so it is set aside. Please report this area.", -- area, zone
	noneSetAside = "No area is set aside here.",
	noPlace = "You can't start an expedition here.",
	overtaken = "Another journey started while your tour was being planned, so your expedition is paused.",
	startsAfterCombat = "Your expedition starts when combat ends.",
	switchesAfterCombat = "Your expedition charts this zone when combat ends.",
	startsAfterInstance = "Your expedition starts when you leave the instance.",
	expedition = "Expedition",
	progress = "%s %d/%d", -- zone, areas discovered, areas in all
	planning = "Planning the tour",
	choosing = "Choosing the next zone",
	paused = "Paused",
	waitingCombat = "Waiting for combat to end",
	waitingInstance = "Waiting until you leave the instance",
	waitingAlive = "Waiting until you are alive",
	waitingLoading = "Waiting for Shortest Path Forever",
	waitingPlace = "Waiting for your place on the map",
	pause = "Pause",
	resume = "Resume",
	skip = "Skip this area",
	chartInstead = "Chart this zone instead",
	bringBack = "Bring back an area",
	areaSetAside = "%s (%s)", -- area, one of the four reasons below
	skipped = "skipped",
	unreachable = "no way there",
	noDiscovery = "no discovery there",
	enemyCapital = "enemy capital",
	settings = "Settings",
	stop = "Stop",
	allowAboveLevel = "Allow zones above my level",
	allowAboveLevelTooltip = "Your expedition may also go to zones above your level or with no known level.",
	allowEnemyTerritory = "Allow enemy territory",
	allowEnemyTerritoryTooltip = "Your expedition may also go to the enemy faction's zones. Its capitals stay set aside.",
	continentFirst = "Finish this continent first",
	continentFirstTooltip = "Your expedition only goes to another continent when no zone it may go to "
		.. "is left on this one.",
	refused = "Shortest Path Forever can't start a journey right now. Try again in a moment.",
}
