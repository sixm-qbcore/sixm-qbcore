-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Server only: players' games never receive this file.
Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	jobs = { "law", "medical" }, -- the job types (or names) that may ever get an incident

	-- What an incident looks like and who gets it, unless the script that raises it says so itself.
	kinds = {
		default = { jobs = { "law" }, icon = "blip_location_police_station", colour = "white" },
		heist = { jobs = { "law" }, icon = "blip_cash_robbery", colour = "red" },
		medical = { jobs = { "medical" }, icon = "blip_marker_heart", colour = "red" },
		-- A player who calls for help, and someone who is down: a point, no zone.
		call = { jobs = { "law", "medical" }, icon = "blip_location_police_station", colour = "white", radius = 0 },
		down = { jobs = { "medical" }, icon = "blip_marker_heart", colour = "red", radius = 0 },
	},

	radius = 60, -- metres of the zone on the map
	expires = 300, -- seconds an incident lasts
	pulse = 30, -- seconds its zone flashes
	pulseEvery = 0.5, -- seconds between on and off

	answerTime = 20, -- seconds to answer
	waiting = 5, -- questions that wait for one person. Past it the oldest is dropped; it stays on their map
	keys = { yes = "y", no = "n" },
	notice = 8000, -- milliseconds

	limits = {
		active = 40, -- incidents at once
		each = 24, -- of them, of one kind
		burst = 10, -- incidents of one kind that may come in `seconds`
		seconds = 10,
	},
}

Config.text = {
	en = {
		question = "{title}{from}{where}{far}. {yes}: respond, {no}: pass",
		from = " from {name} (#{id})",
		where = " at {place}",
		far = " ({metres} m away)",
		panel = "{yes}: respond   {no}: pass",
		going = "You are responding: {title}. The route is on your map.",
		passed = "Passed.",
		gone = "That call is over.",
		unable = "You can't respond right now.",
		other = "{name} is responding: {title}",
		left = "{name} is no longer responding: {title}",
		noRoute = "The route couldn't be set. The incident is marked on your map.",
		board = "Incident board",
		none = "No calls right now.",
		offDuty = "Only for those on duty.",
		alone = "Nobody is going yet",
		goers = "Going: {names}",
		accept = "Respond",
		drive = "Route only",
		stand = "Stop responding",
		routed = "The route is on your map: {title}",
	},
	fr = {
		question = "{title}{from}{where}{far}. {yes} : j'y vais, {no} : non",
		from = " de {name} (n° {id})",
		where = " à {place}",
		far = " (à {metres} m)",
		panel = "{yes} : j'y vais   {no} : non",
		going = "Vous y allez : {title}. L'itinéraire est sur votre carte.",
		passed = "Laissé aux autres.",
		gone = "Cet appel est terminé.",
		unable = "Vous ne pouvez pas y aller maintenant.",
		other = "{name} y va : {title}",
		left = "{name} n'y va plus : {title}",
		noRoute = "L'itinéraire n'a pas pu être tracé. L'incident est sur votre carte.",
		board = "Tableau des incidents",
		none = "Aucun appel pour l'instant.",
		offDuty = "Réservé à ceux qui sont en service.",
		alone = "Personne n'y va encore",
		goers = "En route : {names}",
		accept = "J'y vais",
		drive = "Itinéraire seulement",
		stand = "Ne plus y aller",
		routed = "L'itinéraire est sur votre carte : {title}",
	},
}
