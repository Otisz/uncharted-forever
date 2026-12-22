local _, ns = ...

-- Every line the player reads, in one place for translators. Area and zone names come from the client.
ns.Text = {
	missing = "Install Shortest Path Forever and turn it on: Uncharted Forever needs it to guide you.",
	outdated = "Update Shortest Path Forever: this version is too old to guide an expedition.",
	journeysOff = 'Journeys are off. Turn on "Enable journeys" in Shortest Path Forever\'s settings, then start again.',
	nothing = "There are no undiscovered areas to guide you to in %s.",
	charted = "%s is charted.",
	noPlace = "You can't start an expedition here.",
	overtaken = "Another journey started while your tour was being planned, so it goes on. Start again to chart %s.",
	expedition = "Expedition",
	progress = "%s %d/%d", -- zone, areas discovered, areas in all
	planning = "Planning the tour",
	stop = "Stop",
	refused = "Shortest Path Forever can't start a journey right now. Try again in a moment.",
}
