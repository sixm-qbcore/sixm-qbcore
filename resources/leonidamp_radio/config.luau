-- Settings of leonidamp_radio. `restart leonidamp_radio` after a change: every radio is off then.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	item = "radio", -- the item one needs in one's pockets
	min = 1, -- the lowest frequency, and the highest. One digit after the point: 98.5
	max = 999.9,
	names = true, -- the character's name on the radio; false: only the frequency
	aloud = 10, -- metres around at which what one says in a radio is heard as speech; 0: not at all
	length = 200, -- characters in one line
	pause = 1, -- seconds between two lines of the same player
	onDuty = true, -- reserved frequencies only for people on duty
	log = true, -- write what is said in the server's console
}

-- Frequencies kept for some jobs, both ends included. jobs: the name of a job of
-- leonidamp_core/config/jobs.luau, or its type, such as "law" for every police force.
-- Where two lines cover the same frequency, either one lets people in.
Config.reserved = {
	{ from = 1, to = 1.9, jobs = { "law" } },
	{ from = 2, to = 2.9, jobs = { "medical" } },
	{ from = 3, to = 3.9, jobs = { "law", "medical" } }, -- together
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpRadio = "Turns your radio to a frequency: /radio 98.5. Or /radio off",
		helpTalk = "Speaks on your radio: /rt On my way",
		title = "Radio",
		field = "Frequency, from {min} to {max}. Empty: off",
		author = "Radio {frequency}",
		authorName = "Radio {frequency}, {name}",

		on = "Your radio is on {frequency}.",
		off = "Your radio is off.",
		isOff = "Your radio is off. Turn it on with /radio <frequency>.",
		noRadio = "You don't have a radio.",
		wrong = "A frequency goes from {min} to {max}, with one digit after the point at most.",
		reserved = "{frequency} is reserved.",
		lost = "Your radio is off: you can't listen to {frequency} any more.",
		unable = "You can't do that in your state.",
		tooLong = "That is too long: {max} characters at most.",
		slowDown = "One moment.",
	},
	fr = {
		helpRadio = "Règle votre radio sur une fréquence : /radio 98.5. Ou /radio off",
		helpTalk = "Parle dans votre radio : /rt J'arrive",
		title = "Radio",
		field = "Fréquence, de {min} à {max}. Vide : éteinte",
		author = "Radio {frequency}",
		authorName = "Radio {frequency}, {name}",

		on = "Votre radio est sur {frequency}.",
		off = "Votre radio est éteinte.",
		isOff = "Votre radio est éteinte. Allumez-la avec /radio <fréquence>.",
		noRadio = "Vous n'avez pas de radio.",
		wrong = "Une fréquence va de {min} à {max}, avec un chiffre après la virgule au plus.",
		reserved = "La fréquence {frequency} est réservée.",
		lost = "Votre radio est éteinte : vous ne pouvez plus écouter {frequency}.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		slowDown = "Un instant.",
	},
}
