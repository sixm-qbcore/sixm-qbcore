-- Settings of leonidamp_school. `restart leonidamp_school` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	accounts = { "cash", "bank" }, -- how one may pay, in the order shown
	reach = 12, -- metres from a check point for it to count

	theory = {
		price = 100,
		questions = 10, -- how many are asked, at random from questions.luau
		right = 8, -- how many must be right
		seconds = 30, -- for one answer. No answer is a wrong one
		pause = 120, -- seconds before another try after a failed one
	},

	test = {
		faults = 3, -- this many and the test is over
		margin = 8, -- km/h over the limit before it is a fault
		grace = 3, -- seconds over the limit before it is one
		again = 8, -- seconds before the same kind of fault counts again
		dent = 0.02, -- how much of the body lost in one second is a knock: 0.02 is 2 percent
		away = 15, -- seconds out of the vehicle before the test is over
		minutes = 10, -- for the whole way
		pause = 300, -- seconds before another try after a failed one
		leave = 3, -- seconds after a failed test before they are put out and the vehicle goes
		out = 10, -- seconds at most to get out before the vehicle goes all the same
	},
}

-- The licences, in the order shown. id: what is kept, read by other scripts as
-- player:getMeta("licences").<id>. limit: km/h where the check point before says nothing else.
Config.licences = {
	{ id = "driver", price = 500, limit = 80, model = "3d45e1e69ec09232", icon = "car" },
	{ id = "bike", price = 400, limit = 80, model = "10d323d555ac74db", icon = "car" },
	{ id = "truck", price = 900, limit = 60, model = "2e5f37f8732e594f", icon = "car" },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		place = "Driving school",
		prompt = "Driving school",
		check = "Check point",
		start = "Where the test vehicles wait",
		licences = { driver = "Car licence", bike = "Motorbike licence", truck = "Truck licence" },

		theory = "Theory test",
		theoryHelp = "{count} questions, {right} right answers. Needed once, before any driving test.",
		passed = "Passed",
		held = "You have it",
		first = "The theory test comes first",
		noRoute = "No route yet: ask the staff",
		later = "Again in {minutes} min",
		cash = "Pay in cash",
		bank = "Pay by bank",
		reasonTheory = "Theory test",
		reasonTest = "Driving test",
		noMoney = "You can't pay for that.",

		question = "Question {n} of {count}",
		right = "Right.",
		wrong = "Wrong: {answer}",
		theoryPassed = "{right} out of {count}: you have passed. The driving test is next.",
		theoryFailed = "{right} out of {count}: you needed {need}. Come back later.",
		leftEarly = "The test is over: you gave up.",
		giveUp = "Give up",
		review = "To look at again",
		perfect = "Not one mistake",
		done = "Hand it back",

		getIn = "Get in and follow the check points. {limit} km/h at most, {faults} faults and it is over.",
		next = "Check point {n} of {count}. {limit} km/h at most.",
		back = "Last one: bring it back to the school.",
		fast = "Too fast: {speed} km/h where {limit} is the limit. Fault {n} of {faults}.",
		knock = "A knock. Fault {n} of {faults}.",
		getBack = "Back in the vehicle, {seconds} seconds!",
		failedFaults = "Too many faults: the test is over.",
		failedAway = "You left the vehicle: the test is over.",
		failedTime = "Out of time: the test is over.",
		failedWreck = "The vehicle is gone: the test is over.",
		failedDown = "The test is over.",
		testPassed = "Well driven! You have your licence: {licence}.",
		notSaved = "Your licence couldn't be written down. Your money is back.",
		noCar = "No vehicle could be brought. Your money is back.",
		busy = "You are taking a test already.",
		gaveUp = "You stopped the test.",
		help = "Stops your driving test",
		noTest = "You aren't taking a test.",
		unable = "You can't do that in your state.",
		noMarks = "Your version of LeonidaMP can't show the check points. Please update it.",
	},
	fr = {
		place = "Auto-école",
		prompt = "Auto-école",
		check = "Point de passage",
		start = "Là où attendent les véhicules d'examen",
		licences = { driver = "Permis voiture", bike = "Permis moto", truck = "Permis camion" },

		theory = "Code de la route",
		theoryHelp = "{count} questions, {right} bonnes réponses. Une seule fois, avant toute conduite.",
		passed = "Réussi",
		held = "Vous l'avez",
		first = "Il faut d'abord le code",
		noRoute = "Pas encore de parcours : voyez l'équipe",
		later = "À nouveau dans {minutes} min",
		cash = "Payer en liquide",
		bank = "Payer par la banque",
		reasonTheory = "Examen du code",
		reasonTest = "Examen de conduite",
		noMoney = "Vous ne pouvez pas payer ça.",

		question = "Question {n} sur {count}",
		right = "Juste.",
		wrong = "Faux : {answer}",
		theoryPassed = "{right} sur {count} : code réussi. Il reste la conduite.",
		theoryFailed = "{right} sur {count} : il en fallait {need}. Revenez plus tard.",
		leftEarly = "L'examen est terminé : vous avez abandonné.",
		giveUp = "Abandonner",
		review = "À revoir",
		perfect = "Aucune faute",
		done = "Rendre la tablette",

		getIn = "Montez et suivez les points de passage. {limit} km/h au plus, et {faults} fautes mettent fin à l'examen.",
		next = "Point {n} sur {count}. {limit} km/h au plus.",
		back = "Dernier point : ramenez-le à l'auto-école.",
		fast = "Trop vite : {speed} km/h pour {limit} autorisés. Faute {n} sur {faults}.",
		knock = "Un choc. Faute {n} sur {faults}.",
		getBack = "Remontez dans le véhicule, {seconds} secondes !",
		failedFaults = "Trop de fautes : l'examen est terminé.",
		failedAway = "Vous avez quitté le véhicule : l'examen est terminé.",
		failedTime = "Temps écoulé : l'examen est terminé.",
		failedWreck = "Le véhicule n'est plus là : l'examen est terminé.",
		failedDown = "L'examen est terminé.",
		testPassed = "Bien conduit ! Vous avez votre permis : {licence}.",
		notSaved = "Votre permis n'a pas pu être enregistré. Vous êtes remboursé.",
		noCar = "Aucun véhicule n'a pu être amené. Vous êtes remboursé.",
		busy = "Vous passez déjà un examen.",
		gaveUp = "Vous avez arrêté l'examen.",
		help = "Arrête votre examen de conduite",
		noTest = "Vous ne passez pas d'examen.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		noMarks = "Votre version de LeonidaMP ne peut pas montrer les points de passage. Mettez-la à jour.",
	},
}
