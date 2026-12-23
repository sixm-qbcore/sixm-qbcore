-- Settings of leonidamp_id. `restart leonidamp_id` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	item = "idcard", -- the item that opens the card when used
	needItem = true, -- false: /id works without the item in one's pockets
	range = 3, -- metres between the one who shows and the one who looks
	seconds = 20, -- how long the card stays on the other's screen, if they don't close it
	pause = 5, -- seconds between two cards shown by the same player
	lookPause = 10, -- seconds before someone can be shown another card, by anyone
}

-- Papers beside the card, for whoever holds one of their licences. kind: how it looks ("driver" or "weapon").
Config.papers = {
	{ licences = { "driver", "bike", "truck" }, kind = "driver", letters = "DL" },
	{ licences = { "weapon" }, kind = "weapon", letters = "WL" },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		help = "Your ID card: look at it, or show it to someone close",
		title = "ID card",
		look = "Look at it",
		show = "Show it",
		showHelp = "To someone close to you",
		showTo = "Show it to whom?",
		showThem = "Show my ID card",
		close = "Put it back",
		next = "The next one",
		issuer = "State registry",
		paperNames = { driver = "Driving licence", weapon = "Weapon licence" },
		paperIssuers = { driver = "Motor vehicles office", weapon = "Police department" },

		name = "Name",
		dob = "Date of birth",
		date = "{year}-{month}-{day}",
		sex = "Sex",
		sexes = { m = "Male", f = "Female" },
		nationality = "Nationality",
		citizenid = "Identifier",
		licences = "Licences",
		noLicence = "None",
		-- The ids of leonidamp_jobs' licences. One without a name here is shown by its id.
		licenceNames = { weapon = "weapons", driver = "car", bike = "motorbike", truck = "truck" },
		categories = "Good for",

		noCard = "You don't have your ID card on you.",
		notYours = "This is the ID card of {name}.",
		unable = "You can't do that in your state.",
		nobody = "There is nobody close to you.",
		walkedAway = "{name} isn't close to you any more.",
		slowDown = "One moment.",
		looking = "{name} was just shown a card. One moment.",
		showed = "You show your ID card to {name}.",
		shown = "{name} shows you their ID card.",
		failed = "That didn't work.",
	},
	fr = {
		help = "Votre carte d'identité : la regarder, ou la montrer à quelqu'un de proche",
		title = "Carte d'identité",
		look = "La regarder",
		show = "La montrer",
		showHelp = "À quelqu'un à côté de vous",
		showTo = "La montrer à qui ?",
		showThem = "Montrer ma carte d'identité",
		close = "La ranger",
		next = "La suivante",
		issuer = "Registre de l'État",
		paperNames = { driver = "Permis de conduire", weapon = "Permis de port d'arme" },
		paperIssuers = { driver = "Bureau des véhicules", weapon = "Service de police" },

		name = "Nom",
		dob = "Date de naissance",
		date = "{day}/{month}/{year}",
		sex = "Sexe",
		sexes = { m = "Masculin", f = "Féminin" },
		nationality = "Nationalité",
		citizenid = "Identifiant",
		licences = "Permis",
		noLicence = "Aucun",
		licenceNames = { weapon = "armes", driver = "voiture", bike = "moto", truck = "camion" },
		categories = "Valable pour",

		noCard = "Vous n'avez pas votre carte d'identité sur vous.",
		notYours = "C'est la carte d'identité de {name}.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		nobody = "Il n'y a personne à côté de vous.",
		walkedAway = "{name} n'est plus à côté de vous.",
		slowDown = "Un instant.",
		looking = "On vient déjà de montrer une carte à {name}. Un instant.",
		showed = "Vous montrez votre carte d'identité à {name}.",
		shown = "{name} vous montre sa carte d'identité.",
		failed = "Ça n'a pas marché.",
	},
}
