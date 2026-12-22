local _, ns = ...

-- Every line the player reads, in one place for translators. Area and zone names come from the client.
ns.Text = {
	missing = "Install Shortest Path Forever and turn it on: Uncharted Forever needs it to guide you.",
	outdated = "Update Shortest Path Forever: this version is too old to guide an expedition.",
	journeysOff = 'Journeys are off. Turn on "Enable journeys" in Shortest Path Forever\'s settings, then try again.',
	nothing = "There are no undiscovered areas to guide you to in %s.",
	allSetAside = "The areas left to discover in %s are set aside. "
		.. "Right-click Uncharted Forever in the minimap's addon menu to bring them back.",
	spotsFailed = "No spot in %s (%s) discovered it, so it is set aside. Please report this area.", -- area, zone
	noneSetAside = "No area is set aside here.",
	charted = "%s is charted.",
	noPlace = "You can't start an expedition here.",
	overtaken = "Another journey started while your tour was being planned, so your expedition is paused.",
	startsAfterCombat = "Your expedition starts when combat ends.",
	startsAfterInstance = "Your expedition starts when you leave the instance.",
	expedition = "Expedition",
	progress = "%s %d/%d", -- zone, areas discovered, areas in all
	planning = "Planning the tour",
	paused = "Paused",
	waitingCombat = "Waiting for combat to end",
	waitingInstance = "Waiting until you leave the instance",
	waitingAlive = "Waiting until you are alive",
	waitingLoading = "Waiting for Shortest Path Forever",
	waitingPlace = "Waiting for your place on the map",
	pause = "Pause",
	resume = "Resume",
	skip = "Skip this area",
	bringBack = "Bring back an area",
	areaSetAside = "%s (%s)", -- area, one of the four reasons below
	skipped = "skipped",
	unreachable = "no way there",
	noDiscovery = "no discovery there",
	enemyCapital = "enemy capital",
	stop = "Stop",
	refused = "Shortest Path Forever can't start a journey right now. Try again in a moment.",
}
