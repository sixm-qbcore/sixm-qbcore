-- Settings of leonidamp_quickmenu. `restart leonidamp_quickmenu` after a change.
-- Players' games receive this file: nothing secret belongs here.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- The key of each menu: any name of the platform's key list, such as "f5". "": no key, only the command.
	-- Taken already: F1 quick actions, F3 spawn menu, F8 server browser, F9 console, and the keys of leonidamp_core.
	keys = { actions = "f5", job = "f6" },

	-- The same menus as commands, for a controller's chat or after changing the keys. "": none.
	commands = { actions = "quickmenu", job = "workmenu" },

	-- The same menus on what a player looks at: they hold the game's target key (Left Alt), look at a person or a
	-- vehicle, and pick the menu there. It opens the menu, nothing more: a line still picks whom it is about by itself.
	-- For each, "actions", "job" or false; distance: metres, 0.5 to 10. false instead of the table: none. Needs LeonidaMP
	-- after build 196 on the server and in the player's game; elsewhere the keys and commands are the only way. While
	-- leonidamp_spotlight runs, they are lines in its list instead of the game's own.
	-- look = { player = "job", vehicle = "actions", distance = 2.5 },
	look = false,

	-- Built-in lines to leave out, by their id in builtin.luau: { fine = true }
	hide = {},

	-- What an officer picks from before somebody goes to jail. leonidamp_jail has the last word on the minutes.
	jail = {
		minutes = { 5, 10, 15, 20, 30, 45, 60 },
		reasons = { "Assault", "Robbery", "Vehicle theft", "Contraband", "Resisting arrest", "Reckless driving" },
	},

	pause = 0.5, -- seconds between two actions of one player
	mostPerResource = 20, -- lines one resource may add
	most = 120, -- lines all of them may add
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpActions = "Opens the quick menu",
		helpJob = "Opens the menu of your job",
		actions = "Quick menu",
		job = "At work",
		onDuty = "On duty",
		offDuty = "Off duty",
		nothing = "There is nothing to do here.",
		nothingJob = "Your job has no actions right now.",
		unable = "You can't do that right now.",
		changed = "That is no longer available to you.",
		slow = "One moment, please.",
		failed = "That isn't available right now.",
		rear = "Open the rear storage", cabin = "Open the cabin storage", backpack = "Look in my backpack",
		taxi = "Call a taxi", bills = "My bills", givecash = "Give cash",
		duty = "Start or end my shift",
		cuff = "Handcuff", uncuff = "Remove handcuffs", search = "Search", fine = "Fine",
		lead = "Lead or let go", putin = "Put in a vehicle", takeout = "Take out of a vehicle", licence = "Licences",
		jail = "Send to jail", jailMinutes = "How long?", jailReason = "What for?", minutes = "{n} minutes",
		checkrear = "Check a rear storage", checkcabin = "Check a cabin storage", incidents = "Incident board",
		workshop = "Workshops", company = "My company", emotes = "Emotes", work = "My round",
		home = "My home", warrant = "Warrant for this home", homerescue = "Rescue in this home",
		untie = "Untie somebody", struggle = "Struggle free", jailtime = "My time in jail",
		rescue = "Revive", treat = "Treat", fares = "Fares", bill = "Write a bill",
	},
	fr = {
		helpActions = "Ouvre le menu rapide",
		helpJob = "Ouvre le menu de votre métier",
		actions = "Menu rapide",
		job = "Au travail",
		onDuty = "En service",
		offDuty = "Hors service",
		nothing = "Il n'y a rien à faire ici.",
		nothingJob = "Votre métier n'a aucune action pour l'instant.",
		unable = "Vous ne pouvez pas faire ça maintenant.",
		changed = "Cela ne vous est plus accessible.",
		slow = "Un instant, s'il vous plaît.",
		failed = "Ce n'est pas disponible pour l'instant.",
		rear = "Ouvrir le rangement arrière", cabin = "Ouvrir le rangement avant", backpack = "Regarder dans mon sac à dos",
		taxi = "Appeler un taxi", bills = "Mes factures", givecash = "Donner du liquide",
		duty = "Prendre ou quitter mon service",
		cuff = "Menotter", uncuff = "Retirer les menottes", search = "Fouiller", fine = "Mettre une amende",
		lead = "Emmener ou lâcher", putin = "Faire monter en voiture", takeout = "Faire descendre de voiture", licence = "Permis",
		jail = "Envoyer en prison", jailMinutes = "Combien de temps ?", jailReason = "Pour quel motif ?", minutes = "{n} minutes",
		checkrear = "Contrôler un rangement arrière", checkcabin = "Contrôler un rangement avant", incidents = "Tableau des incidents",
		workshop = "Ateliers", company = "Mon entreprise", emotes = "Emotes", work = "Ma tournée",
		home = "Mon logement", warrant = "Mandat pour ce logement", homerescue = "Secours dans ce logement",
		untie = "Détacher quelqu'un", struggle = "Se débattre", jailtime = "Mon temps de prison",
		rescue = "Réanimer", treat = "Soigner", fares = "Courses", bill = "Rédiger une facture",
	},
}
