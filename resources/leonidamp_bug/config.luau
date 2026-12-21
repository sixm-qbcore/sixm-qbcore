-- Settings of leonidamp_bug. `restart leonidamp_bug` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- Who reads the list in the game: this staff group and the ones above it, and any group
	-- with the permission. Groups are in leonidamp_core/config/permissions.luau.
	group = "admin",
	permission = "command.bugs",

	pause = 30, -- seconds between two reports of the same player
	length = 600, -- characters in a report
	keep = 300, -- reports kept, and as many different errors: the oldest closed ones go first, then the oldest
	trail = 12, -- how many of their last commands go with a report (the names only, never what followed)
	recent = 300, -- seconds: the errors a player had within this time before a report go with it
	perMinute = 30, -- errors taken from one player's game in a minute
	save = 10, -- seconds between two writes of the list, when it changed
	announce = true, -- show the /bug hint once per join. Set false to hide it.
}

-- What a report is about: an id, and its words are in Config.text ("kind_" and the id).
Config.kinds = { "broken", "money", "look", "idea" }

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpBug = "Reports a bug: /bug the garage menu stays open. Alone, it opens a form",
		helpBugs = "The bugs reported and the errors of the scripts, for the staff",
		hello = "Found a bug? Type /bug to open the report form. Reports include your in-game location and recent command names.",

		form = "Report a bug",
		kind = "What is it about?",
		kind_broken = "Something doesn't work",
		kind_money = "Money or items lost or gained",
		kind_look = "It looks wrong",
		kind_idea = "An idea",
		what = "What happened? What did you do just before?",
		again = "Does it happen again?",
		again_yes = "Each time",
		again_sometimes = "Sometimes",
		again_no = "Once",
		again_unknown = "I don't know",

		sent = "Thank you! Your report is number {id}.",
		slowDown = "You can send another report in {seconds} seconds.",
		tooLong = "That is too long: {max} characters at most.",

		new = "Bug {id} from {name}: {text}",
		title = "Bugs",
		counts = "{reports} reports and {errors} errors open",
		none = "Nothing is open.",
		times = "{count} times, {players} players",
		where = "Go to the place",
		close = "Close it",
		closed = "{id} is closed.",
		notAllowed = "You are not allowed to do that.",
	},
	fr = {
		helpBug = "Signaler un bug : /bug le menu du garage reste ouvert. Seul, il ouvre un formulaire",
		helpBugs = "Les bugs signalés et les erreurs des scripts, pour le staff",
		hello = "Tu as repéré un bug ? Tape /bug pour ouvrir le formulaire. Le rapport inclut ta position en jeu et le nom de tes dernières commandes.",

		form = "Signaler un bug",
		kind = "Ça concerne quoi ?",
		kind_broken = "Quelque chose ne marche pas",
		kind_money = "De l'argent ou des objets perdus ou gagnés",
		kind_look = "Un problème d'affichage",
		kind_idea = "Une idée",
		what = "Que s'est-il passé ? Que faisais-tu juste avant ?",
		again = "Est-ce que ça recommence ?",
		again_yes = "À chaque fois",
		again_sometimes = "Parfois",
		again_no = "Une seule fois",
		again_unknown = "Je ne sais pas",

		sent = "Merci ! Ton signalement porte le numéro {id}.",
		slowDown = "Tu pourras en envoyer un autre dans {seconds} secondes.",
		tooLong = "C'est trop long : {max} caractères au plus.",

		new = "Bug {id} de {name} : {text}",
		title = "Bugs",
		counts = "{reports} signalements et {errors} erreurs à traiter",
		none = "Rien à traiter.",
		times = "{count} fois, {players} joueurs",
		where = "Aller sur place",
		close = "Fermer",
		closed = "{id} est fermé.",
		notAllowed = "Tu n'as pas le droit de faire ça.",
	},
}
