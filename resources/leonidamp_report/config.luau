-- Settings of leonidamp_report. `restart leonidamp_report` after a change: the reports are forgotten then.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- Who gets the reports: this staff group and the ones above it, and any group that has
	-- the permission. Groups are in leonidamp_core/config/permissions.luau. group = nil: only the permission.
	group = "helper",
	permission = "command.reports",

	keep = 40, -- open reports at once, for the whole server
	open = 2, -- open reports at once for one player
	pause = 60, -- seconds between two reports of the same player
	length = 300, -- characters in a report, or in an answer
	names = true, -- tell the player who of the staff it is, by their LeonidaMP name
	ms = 12000, -- how long the notices stay; the lines in the chat stay longer
	log = true, -- write what happens in the server's console
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpReport = "Asks the staff for help: /report I am stuck under the bridge",
		helpReports = "The reports that wait, for the staff",

		-- To the player
		sent = "Your report #{id} went to the staff.",
		nobody = "Nobody of the staff is here now. Your report #{id} waits for them.",
		tooMany = "You already have {count} open reports. Wait for an answer.",
		full = "Too many reports are waiting. Try again later.",
		slowDown = "You can send another report in {seconds} seconds.",
		tooLong = "That is too long: {max} characters at most.",
		staff = "The staff",
		taken = "{staff} is looking at your report #{id}.",
		answered = "{staff}, about your report #{id}: {text}",
		closed = "{staff} closed your report #{id}.",

		-- To the staff
		new = "Report #{id} from {name} (#{source}): {text}",
		takenBy = "Report #{id} is with {name}.",
		waiting = "Open reports: {count}. See /reports",
		title = "Reports",
		none = "No report is waiting.",
		report = "Report #{id}",
		justNow = "just now",
		inHome = "Was in home #{home}",
		minutes = "{count} min",
		away = "not here",
		free = "Nobody has it yet",
		goTo = "Go to them",
		bring = "Bring them to you",
		answer = "Answer",
		answerLabel = "What they will read",
		close = "Close it",
		gone = "They are not here any more.",
		elsewhere = "They are in another world, such as story mode: you can't reach them.",
		already = "That report is closed.",
		notAllowed = "You are not allowed to do that.",
		went = "You went to {name}.",
		brought = "You brought {name} to you.",
		broughtYou = "{staff} brings you to them.",
		answerSent = "Your answer went to {name}.",
		youClosed = "Report #{id} is closed.",
		failed = "That didn't work.",
	},
	fr = {
		helpReport = "Demande de l'aide à l'équipe : /report Je suis coincé sous le pont",
		helpReports = "Les signalements en attente, pour l'équipe",

		sent = "Votre signalement n° {id} est parti à l'équipe.",
		nobody = "Personne de l'équipe n'est là pour l'instant. Votre signalement n° {id} l'attend.",
		tooMany = "Vous avez déjà {count} signalements ouverts. Attendez une réponse.",
		full = "Trop de signalements sont en attente. Réessayez plus tard.",
		slowDown = "Vous pourrez envoyer un autre signalement dans {seconds} secondes.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		staff = "L'équipe",
		taken = "{staff} s'occupe de votre signalement n° {id}.",
		answered = "{staff}, pour votre signalement n° {id} : {text}",
		closed = "{staff} a fermé votre signalement n° {id}.",

		new = "Signalement n° {id} de {name} (#{source}) : {text}",
		takenBy = "{name} s'occupe du signalement n° {id}.",
		waiting = "Signalements ouverts : {count}. Voir /reports",
		title = "Signalements",
		none = "Aucun signalement en attente.",
		report = "Signalement n° {id}",
		justNow = "à l'instant",
		inHome = "Était dans le logement #{home}",
		minutes = "{count} min",
		away = "absent",
		free = "Personne ne s'en occupe encore",
		goTo = "Aller le voir",
		bring = "L'amener à vous",
		answer = "Répondre",
		answerLabel = "Ce qu'il lira",
		close = "Le fermer",
		gone = "Cette personne n'est plus là.",
		elsewhere = "Cette personne est dans un autre monde, comme le mode histoire : vous ne pouvez pas la rejoindre.",
		already = "Ce signalement est fermé.",
		notAllowed = "Vous n'avez pas le droit de faire ça.",
		went = "Vous êtes allé voir {name}.",
		brought = "Vous avez amené {name} à vous.",
		broughtYou = "{staff} vous amène à sa position.",
		answerSent = "Votre réponse est partie à {name}.",
		youClosed = "Le signalement n° {id} est fermé.",
		failed = "Ça n'a pas marché.",
	},
}
