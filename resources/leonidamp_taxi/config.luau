-- Settings of leonidamp_taxi. `restart leonidamp_taxi` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	job = "taxi", -- who drives: a job of leonidamp_core/config/jobs.luau
	accounts = { "cash", "bank" }, -- what a ride can be paid from. The driver gets it on the same one
	share = 20, -- percent of every ride for the company, if the job has `society = true`
	maxSpeed = 70, -- metres a second, 70 is 250 km/h. A jump faster than that isn't counted

	-- A ride with a player: `start`, and `perKm` for each kilometre the vehicle went.
	start = 10,
	perKm = 90,
	most = 1500, -- the most a ride costs
	free = 100, -- metres: a shorter ride costs nothing
	stay = 8, -- seconds one of the two may be out of the vehicle before the ride is over
	tell = 60, -- both read the meter every so many seconds. 0: never
	answer = 60, -- seconds to say how one pays

	wait = 600, -- seconds a call waits for a driver
	come = 900, -- seconds a driver has to get there
	pause = 30, -- seconds between two calls by the same person
}

-- Fares of the game's own making, for when nobody calls: from one place of the map to another.
-- The distance is a straight line. Keep them below what a player pays.
Config.fares = {
	enabled = true,
	start = 5,
	perKm = 40,
	most = 250,
	near = 2000, -- metres: how far away a customer may wait
	away = 600, -- metres: a fare is at least that long
	reach = 12, -- metres from the spot, in the vehicle
	seconds = 4, -- standing still there, for someone to get in or out
	minutes = 20, -- for the whole fare
	perHour = 15, -- one driver's, in an hour. 0: no limit
}

-- The types of place where those customers wait and go. Places only for a job or a gang never are.
Config.types = { "bank", "atm", "shop", "garage", "clothing", "dealership", "fish_market", "hospital" }

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpTaxi = "Call a taxi to where you stand, cancel it, or pay it",
		helpFares = "Taxi drivers: the calls, and work when nobody calls",

		slowDown = "One moment.",
		unable = "You can't do that in your state.",
		where = "{distance} m to the {direction}",
		directions = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" },
		price = "{amount} for {km} km",

		-- The customer
		youDrive = "You are the taxi. /fares shows who waits.",
		nobody = "No taxi is working right now.",
		called = "Your call is out. Stay where you are. /taxi again cancels it.",
		onTheWay = "{name} takes you. They are {distance} m away.",
		cancelSure = "Cancel your taxi?",
		cancelled = "Your taxi is cancelled.",
		noDriver = "No driver took your call.",
		again = "Your driver can't come. The others are asked.",
		started = "The meter runs: {start}, and {perKm} for each kilometre. Get out to pay.",
		meter = "Meter: {price}",
		rideOver = "The ride is over.",
		ride = "Your ride with {name}",
		payWith = { cash = "Pay in cash", bank = "Pay by bank" },
		paid = "You paid {amount}.",
		unpaid = "You still owe {amount} for a ride. No taxi comes before that: /taxi to pay.",
		driverGone = "Your driver is gone. You don't have to pay.",
		unsure = "No answer about your payment. Look at your account before anything else.",

		-- The driver
		notDriver = "That is for taxi drivers.",
		offDuty = "You are off duty.",
		newCall = "Call #{id}: {name}, {where}. /fares to take it.",
		unknown = "somewhere else",
		calls = "Fares",
		noCalls = "Nobody is waiting.",
		look = "Look for a fare",
		lookHelp = "When nobody calls. Pays less",
		lookBusy = "A real customer is waiting.",
		taken = "Someone else has that call, or it is cancelled.",
		goThere = "{name} waits {where}. It is on your map.",
		noMarks = "Your version of LeonidaMP can't show it: /fares says where it is.",
		current = "Your fare: {name}",
		toThere = "Waits {where}",
		giveUp = "Give it up",
		gaveUp = "You gave it up.",
		customerGone = "{name} doesn't need you any more.",
		tooLate = "That took too long. The call is gone.",
		getsPaid = "{name} is asked to pay {amount}.",
		tooShort = "Too short a ride: it costs nothing.",
		refuses = "{name} hasn't paid the {amount}. They can't call a taxi until they do.",
		earned = "{name} paid {amount}. The company gets {part} of it.",
		down = "Someone is down: the ride is over, and costs nothing.",

		-- Fares of the game
		passenger = "a customer",
		noFares = "Nobody needs a taxi around here.",
		enough = "That was enough for now. Come back in {minutes} min.",
		fetch = "A customer waits at {label}, {where}. Stop there with your vehicle.",
		drive = "They want to go to {label}, {where}. It pays {amount}.",
		needCar = "Come with a vehicle: one from a garage.",
		leftCar = "You left your customer alone: they are gone.",
		fareOver = "Your customer doesn't wait any longer.",
		fastRide = "Your customer doesn't know how they got here, and doesn't pay.",
		farePaid = "Your customer paid {amount}. The company gets {part} of it.",

		payReason = "Taxi",
		shareReason = "Share of a taxi ride",

		reasons = {
			not_enough_money = "There isn't enough money on that account.",
			account_full = "That account can't hold more money.",
			other = "That didn't work.",
		},
	},
	fr = {
		helpTaxi = "Appeler un taxi là où vous êtes, l'annuler ou le payer",
		helpFares = "Pour les taxis : les appels, et du travail quand personne n'appelle",

		slowDown = "Un instant.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		where = "à {distance} m, direction {direction}",
		directions = { "nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest" },
		price = "{amount} pour {km} km",

		youDrive = "Le taxi, c'est vous. /fares montre qui attend.",
		nobody = "Aucun taxi ne travaille en ce moment.",
		called = "Votre appel est parti. Restez où vous êtes. /taxi de nouveau pour l'annuler.",
		onTheWay = "{name} vient vous chercher, à {distance} m d'ici.",
		cancelSure = "Annuler votre taxi ?",
		cancelled = "Votre taxi est annulé.",
		noDriver = "Aucun taxi n'a pris votre appel.",
		again = "Votre taxi ne peut pas venir. On demande aux autres.",
		started = "Le compteur tourne : {start}, et {perKm} par kilomètre. Descendez pour payer.",
		meter = "Compteur : {price}",
		rideOver = "La course est finie.",
		ride = "Votre course avec {name}",
		payWith = { cash = "Payer en liquide", bank = "Payer par la banque" },
		paid = "Vous avez payé {amount}.",
		unpaid = "Vous devez encore {amount} pour une course. Aucun taxi ne viendra avant : /taxi pour payer.",
		driverGone = "Votre chauffeur n'est plus là. Vous n'avez rien à payer.",
		unsure = "Pas de réponse pour votre paiement. Regardez votre compte avant toute chose.",

		notDriver = "C'est pour les chauffeurs de taxi.",
		offDuty = "Vous n'êtes pas en service.",
		newCall = "Appel n° {id} : {name}, {where}. /fares pour le prendre.",
		unknown = "ailleurs",
		calls = "Courses",
		noCalls = "Personne n'attend.",
		look = "Chercher un client",
		lookHelp = "Quand personne n'appelle. Paie moins",
		lookBusy = "Un vrai client attend.",
		taken = "Quelqu'un d'autre a cet appel, ou il est annulé.",
		goThere = "{name} attend {where}. C'est sur votre carte.",
		noMarks = "Votre version de LeonidaMP ne peut pas le montrer : /fares dit où c'est.",
		current = "Votre course : {name}",
		toThere = "Attend {where}",
		giveUp = "Abandonner",
		gaveUp = "Vous avez abandonné.",
		customerGone = "{name} n'a plus besoin de vous.",
		tooLate = "C'était trop long. L'appel est perdu.",
		getsPaid = "On demande {amount} à {name}.",
		tooShort = "Course trop courte : elle ne coûte rien.",
		refuses = "{name} n'a pas payé les {amount}. Pas de taxi pour cette personne avant.",
		earned = "{name} a payé {amount}. L'entreprise en reçoit {part}.",
		down = "Quelqu'un est à terre : la course est finie, et ne coûte rien.",

		passenger = "un client",
		noFares = "Personne n'a besoin d'un taxi par ici.",
		enough = "C'est assez pour l'instant. Revenez dans {minutes} min.",
		fetch = "Un client attend : {label}, {where}. Arrêtez-vous là avec votre véhicule.",
		drive = "Destination : {label}, {where}. La course paie {amount}.",
		needCar = "Venez avec un véhicule sorti d'un garage.",
		leftCar = "Vous avez laissé votre client seul : il est parti.",
		fareOver = "Votre client n'attend plus.",
		fastRide = "Votre client ne sait pas comment il est arrivé là, et ne paie pas.",
		farePaid = "Votre client a payé {amount}. L'entreprise en reçoit {part}.",

		payReason = "Taxi",
		shareReason = "Part d'une course de taxi",

		reasons = {
			not_enough_money = "Il n'y a pas assez d'argent sur ce compte.",
			account_full = "Ce compte ne peut pas recevoir plus d'argent.",
			other = "Ça n'a pas marché.",
		},
	},
}
