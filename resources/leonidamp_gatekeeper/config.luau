-- Settings of leonidamp_gatekeeper. `restart leonidamp_gatekeeper` after a change.

Config = {
	-- What it finds is only written in the server's log. Name a resource here and it is stopped as well, at every start:
	-- { "save", "car" }. Only what would be warned about can be stopped, never one of LeonidaMP's own.
	stop = {},

	-- Resources and commands you want in spite of the warning, by their name: { "race", "playerblips" }
	ignore = {},

	every = 60, -- seconds between two looks. What starts is looked at when it starts, too
}

-- Commands two resources are known to share here, and it is settled: nothing is said while exactly these two have them.
-- The first gets the command. /goto and /bring are those of the staff panel, by its permissions; `moderation` has the
-- same for the server's own admins, who may do all of that in the panel too.
Config.settled = {
	["goto"] = "leonidamp_staff, moderation",
	bring = "leonidamp_staff, moderation",
}

-- Resources of the platform itself that work against LeonidaMP. LeonidaMP's own package has them switched off
-- (autostart = false), but a server put together by hand may start them.
-- why: what goes wrong. beside: only while this resource runs, which does the same.
Config.stock = {
	save = { why = "puts players back with their old look, so a new player gets past making a character" },
	car = { why = "/car gives anyone a free vehicle" },
	peds = { why = "its menu gives anyone vehicles and other bodies" },
	chat = { why = "both open on the same key, and lines are sent twice", beside = "leonidamp_chat" },
	bug = { why = "both take /bug, and reports end up in two places", beside = "leonidamp_bug" },
	radio = { why = "both take /radio", beside = "leonidamp_radio" },
	race = { why = "takes players out of the city and marks its races on everyone's map" },
	playerblips = { why = "shows on the map where everyone is" },
	anime = { why = "/anime plays any animation, in handcuffs and while down too" },
	online = { why = "it has money, jobs and vehicles of its own" },
	belongings = { why = "hands out weapons and items at every join that are in nobody's pockets here" },
}
