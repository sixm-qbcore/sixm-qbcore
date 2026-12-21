-- Settings of leonidamp_jobs. `restart leonidamp_jobs` after a change.
-- The commands go by the job's `type` in leonidamp_core/config/jobs.luau, not its name:
-- "law" for the police, "medical" for the ambulance. A second police force with
-- type = "law" has them too. `grade` is always the lowest grade allowed, from 0.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 3, -- metres between two people for anything one does to the other

	duty = {
		command = true, -- /duty from anywhere; false: only at a "duty" place
		never = { unemployed = true }, -- jobs without duty
		pause = 10, -- seconds between two changes
	},

	cuffs = { grade = 0, item = "handcuffs", ms = 2500 }, -- the item isn't used up
	search = { grade = 0, ms = 4000 },
	fine = {
		grade = 0,
		max = 10000,
		accounts = { "bank", "cash" }, -- tried in this order
		pause = 10, -- seconds between two fines by the same officer
	},

	-- What /licence can give and take. Scripts read it as
	-- player:getMeta("licences").weapon. Names for players are in Config.text.
	licences = {
		weapon = { grade = 2 },
		driver = { grade = 1 },
		bike = { grade = 1 },
		truck = { grade = 1 },
	},

	-- What an "armoury" place hands out, for free, to people on duty. The place names
	-- one in its data (stock = "police"); without that it is the one of the player's
	-- job. max: how many one person may carry. count: how many come at a time.
	armouries = {
		police = {
			job = "police",
			items = {
				{ name = "handcuffs", grade = 0, max = 2 },
				{ name = "radio", grade = 0, max = 1 },
				{ name = "flashlight", grade = 0, max = 1 },
				{ name = "evidencebag", grade = 0, max = 20, count = 5 },
				{ name = "bandage", grade = 0, max = 5 },
				{ name = "pistol", grade = 1, max = 1 },
				{ name = "flashbang", grade = 2, max = 2 },
				{ name = "rifle", grade = 3, max = 1 },
			},
		},
		ambulance = {
			job = "ambulance",
			items = {
				{ name = "bandage", grade = 0, max = 20, count = 5 },
				{ name = "radio", grade = 0, max = 1 },
				{ name = "medkit", grade = 0, max = 5 },
				{ name = "defib", grade = 1, max = 1 },
			},
		},
	},

	-- items: any one of them will do, the first they carry is used. keep: not used up.
	rescue = { grade = 0, ms = 8000, items = { { name = "defib", keep = true }, { name = "medkit" } } },
	treat = { grade = 0, ms = 4000, items = { { name = "bandage" }, { name = "medkit" } } },

	-- /putin and /takeout. reach: metres from the vehicle, for both people. seconds: how
	-- long the game may try to get them in or out.
	seat = { grade = 0, ms = 2500, reach = 6, seconds = 12 },

	-- Service vehicles: at a "fleet" place, people on duty take one of their job's. It is
	-- nobody's: never in a garage, never sold, nothing to pay. `name`: one of
	-- leonidamp_core/config/vehicles.luau. `grade`: the lowest grade that may take it. `version`:
	-- a preset of the model (a livery), as LeonidaMP's spawn_car takes it, if you know one.
	-- It goes back at the place, when they go off duty or leave, and when nobody sat in it for
	-- `alone` seconds. `most`: how many one person may have out at once.
	fleet = {
		most = 1,
		alone = 600,
		jobs = {
			taxi = {
                { name = "taxistanier", grade = 0 },
                { name = "taximinivan", grade = 0 },
            },
            police = {
				{ name = "policebuffalo", grade = 0 },
				{ name = "policestanier", grade = 0 },
				{ name = "policegranger", grade = 1 },
				{ name = "policecoquette", grade = 3 },
			},
			ambulance = {
				{ name = "ambulance", grade = 0 },
				{ name = "ambulance2", grade = 1 },
			},
		},
	},

	dispatch = {
		command = "call911", -- what one types to call for help
		call = { "law", "medical" }, -- job types that get those calls
		down = { "medical" }, -- job types told when somebody goes down; {}: nobody
		pause = 20, -- seconds between two calls by the same player
		length = 150, -- characters
		ms = 12000, -- how long the notice stays; the line in the chat stays longer
	},
}

-- Where /putin puts someone: the first free one of these. 0 is next to the driver, 1 and 2
-- are in the back.
Config.seatOrder = { 1, 2, 3, 0 }

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		-- Commands, as /help shows them
		helpDuty = "Go on or off duty",
		helpCuff = "Handcuff someone next to you (police)",
		helpUncuff = "Take someone's handcuffs off (police)",
		helpSearch = "Search someone next to you (police)",
		helpFine = "Fine someone next to you, if they accept (police)",
		helpLicence = "Give someone a licence, or take it away (police)",
		helpRescue = "Bring back someone who is down next to you (ambulance)",
		helpTreat = "Treat someone's wounds (ambulance)",
		helpPutIn = "Put someone into the vehicle next to you (police, ambulance)",
		helpTakeOut = "Take someone out of a vehicle (police, ambulance)",
		helpCall = "Call the police and the ambulance",

		-- Why not
		notYourJob = "That isn't your job.",
		offDuty = "You are off duty.",
		lowGrade = "Your grade doesn't allow that.",
		unable = "You can't do that in your state.",
		notYourself = "Not on yourself.",
		tooFar = "You have to stand next to them.",
		walkedAway = "You walked away.",
		slowDown = "One moment.",
		needItem = "You need: {items}",
		somebodyElse = "Someone is already doing that.",
		stopped = "Stopped.",
		tooLong = "That is too long: {max} characters at most.",

		-- Duty
		duty = "Duty",
		dutyPrompt = "Go on or off duty",
		noDuty = "Your job has no duty.",
		onDutyNow = "You are on duty.",
		offDutyNow = "You are off duty.",

		-- Police
		cuffing = "Handcuffing {name}",
		uncuffing = "Uncuffing {name}",
		cuffed = "{name} is in handcuffs.",
		youCuffed = "{name} put you in handcuffs.",
		uncuffed = "{name} is free.",
		youUncuffed = "{name} took your handcuffs off.",
		youUntied = "{name} untied you.",
		alreadyCuffed = "{name} is already in handcuffs.",
		notCuffed = "{name} isn't in handcuffs.",
		searching = "Searching {name}",
		youSearched = "{name} is searching you.",
		fineTitle = "Fine: {amount}",
		fineText = "{name} fines you {amount}. Do you pay?",
		fineTextWhy = "{name} fines you {amount} for: {reason}. Do you pay?",
		fineAsked = "{name} has been asked to pay.",
		fineRefused = "{name} won't pay.",
		finePaid = "{name} paid {amount}.",
		youPaid = "You paid {amount}.",
		fineReason = "Fine",
		fineReasonWhy = "Fine: {reason}",
		licenceHow = "Say give or remove.",
		licenceUnknown = "Licences: {list}",
		licenceGiven = "{name} now has a licence: {licence}",
		licenceTaken = "{name} no longer has a licence: {licence}",
		youGotLicence = "You were given a licence: {licence}",
		youLostLicence = "You lost a licence: {licence}",
		licenceSame = "Nothing to change.",
		licences = { weapon = "weapons", driver = "driving", bike = "motorbikes", truck = "trucks" },

		-- Armoury
		armoury = "Armoury",
		armouryPrompt = "Get your equipment",
		armouryHelp = "For people on duty",
		armouryEmpty = "There is nothing here for you.",
		fromGrade = "From grade: {grade}",
		carryEnough = "You carry enough of those.",
		took = "You took: {count} x {item}",

		-- Service vehicles
		fleet = "Service vehicles",
		fleetPrompt = "Take a service vehicle",
		fleetHelp = "For people on duty. It goes back here, or when your shift ends.",
		fleetNone = "There is no service vehicle here for you.",
		fleetDuty = "Go on duty first.",
		fleetMost = "Bring back the one you have first.",
		fleetBack = "Put it back",
		fleetGone = "Your service vehicle went back.",
		fleetNoRoom = "No room for it here. Try again in a moment.",
		fleetOut = "{label} is out. It starts for you and your colleagues on duty.",

		-- Ambulance
		rescuing = "Reviving {name}",
		treating = "Treating {name}",
		nobodyDown = "Nobody is down next to you.",
		notDown = "{name} isn't down.",
		isDown = "{name} is down: use /rescue.",
		beingHelped = "{name} is taking care of you.",
		rescued = "{name} is back on their feet.",
		treated = "{name} feels better.",

		-- Into a vehicle, and out of it
		noVehicle = "No vehicle here. Only one that somebody has sat in counts.",
		vehicleFar = "{name} is too far from the vehicle.",
		vehicleMoves = "Stop the vehicle first.",
		inVehicle = "{name} is in a vehicle already.",
		notInVehicle = "{name} isn't in a vehicle.",
		cuffsFirst = "{name} isn't in handcuffs.",
		puttingIn = "Putting {name} into the vehicle",
		takingOut = "Taking {name} out of the vehicle",
		putInAsk = "Get into the vehicle?",
		takeOutAsk = "Get out of the vehicle?",
		seatAskText = "{name} wants to help you.",
		seatAsked = "{name} has been asked.",
		seatRefused = "{name} doesn't want to.",
		putIn = "{name} is in the vehicle.",
		youPutIn = "{name} put you into the vehicle.",
		takenOut = "{name} is out of the vehicle.",
		youTakenOut = "{name} took you out of the vehicle.",
		seatFull = "No free seat for {name}.",
		seatMissing = "{name}'s version of LeonidaMP can't do that yet.",
		seatFailed = "That didn't work. Stand closer to the vehicle and try again.",
		gotAway = "{name} got out of the vehicle!",

		-- Dispatch. {where} is one of the two lines that follow
		down = "Someone is down, {where}.",
		call = "Call from {name} (#{id}), {where}: {text}",
		whereKnown = "{distance} m to the {direction}",
		whereUnknown = "place unknown",
		directions = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" },
		callSent = "Your call went out.",
		callNobody = "Nobody is on duty to take your call.",

		-- Why the core said no
		reasons = {
			not_enough_money = "They can't afford that.",
			account_full = "That account can't hold any more.",
			no_room = "Your pockets are full.",
			too_heavy = "That is too heavy for you to carry.",
			unknown_item = "That doesn't exist any more.",
			not_enough_items = "You don't have it any more.",
			invalid_amount = "That amount isn't valid.",
			not_found = "That person can't be found.",
			offline = "They are not here any more.",
			is_down = "They are down.",
			timeout = "No answer. Check before trying again.",
			other = "That didn't work.",
		},
	},
	fr = {
		helpDuty = "Prendre ou quitter son service",
		helpCuff = "Menotter quelqu'un à côté de vous (police)",
		helpUncuff = "Enlever les menottes de quelqu'un (police)",
		helpSearch = "Fouiller quelqu'un à côté de vous (police)",
		helpFine = "Mettre une amende à quelqu'un à côté de vous, s'il l'accepte (police)",
		helpLicence = "Donner un permis à quelqu'un, ou le retirer (police)",
		helpRescue = "Relever quelqu'un à terre à côté de vous (ambulance)",
		helpTreat = "Soigner les blessures de quelqu'un (ambulance)",
		helpPutIn = "Mettre quelqu'un dans le véhicule à côté de vous (police, ambulance)",
		helpTakeOut = "Sortir quelqu'un d'un véhicule (police, ambulance)",
		helpCall = "Appeler la police et l'ambulance",

		notYourJob = "Ce n'est pas votre métier.",
		offDuty = "Vous n'êtes pas en service.",
		lowGrade = "Votre grade ne le permet pas.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		notYourself = "Pas sur vous-même.",
		tooFar = "Il faut être à côté de la personne.",
		walkedAway = "Vous vous êtes éloigné.",
		slowDown = "Un instant.",
		needItem = "Il vous faut : {items}",
		somebodyElse = "Quelqu'un s'en occupe déjà.",
		stopped = "Interrompu.",
		tooLong = "C'est trop long : {max} caractères au plus.",

		duty = "Service",
		dutyPrompt = "Prendre ou quitter son service",
		noDuty = "Votre métier n'a pas de service.",
		onDutyNow = "Vous êtes en service.",
		offDutyNow = "Vous n'êtes plus en service.",

		cuffing = "Vous menottez {name}",
		uncuffing = "Vous démenottez {name}",
		cuffed = "{name} est menotté.",
		youCuffed = "{name} vous a menotté.",
		uncuffed = "{name} est libre.",
		youUncuffed = "{name} vous a enlevé les menottes.",
		youUntied = "{name} vous a détaché.",
		alreadyCuffed = "{name} est déjà menotté.",
		notCuffed = "{name} n'est pas menotté.",
		searching = "Vous fouillez {name}",
		youSearched = "{name} vous fouille.",
		fineTitle = "Amende : {amount}",
		fineText = "{name} vous met une amende de {amount}. Payer ?",
		fineTextWhy = "{name} vous met une amende de {amount} pour : {reason}. Payer ?",
		fineAsked = "On demande à {name} de payer.",
		fineRefused = "{name} refuse de payer.",
		finePaid = "{name} a payé {amount}.",
		youPaid = "Vous avez payé {amount}.",
		fineReason = "Amende",
		fineReasonWhy = "Amende : {reason}",
		licenceHow = "Dites give (donner) ou remove (retirer).",
		licenceUnknown = "Permis : {list}",
		licenceGiven = "{name} a maintenant un permis : {licence}",
		licenceTaken = "{name} n'a plus de permis : {licence}",
		youGotLicence = "On vous a donné un permis : {licence}",
		youLostLicence = "On vous a retiré un permis : {licence}",
		licenceSame = "Rien à changer.",
		licences = { weapon = "armes", driver = "conduite", bike = "moto", truck = "camion" },

		armoury = "Armurerie",
		armouryPrompt = "Prendre votre équipement",
		armouryHelp = "Pour les personnes en service",
		armouryEmpty = "Il n'y a rien ici pour vous.",
		fromGrade = "À partir du grade : {grade}",
		carryEnough = "Vous en portez assez.",
		took = "Vous avez pris : {count} x {item}",

		fleet = "Véhicules de service",
		fleetPrompt = "Prendre un véhicule de service",
		fleetHelp = "Pour les personnes en service. Il revient ici, ou à la fin de votre service.",
		fleetNone = "Il n'y a pas de véhicule de service ici pour vous.",
		fleetDuty = "Prenez d'abord votre service.",
		fleetMost = "Ramenez d'abord celui que vous avez.",
		fleetBack = "Le ramener",
		fleetGone = "Votre véhicule de service est rentré.",
		fleetNoRoom = "Pas de place pour lui ici. Réessayez dans un instant.",
		fleetOut = "{label} est sorti. Il démarre pour vous et vos collègues en service.",

		rescuing = "Vous réanimez {name}",
		treating = "Vous soignez {name}",
		nobodyDown = "Personne n'est à terre à côté de vous.",
		notDown = "{name} n'est pas à terre.",
		isDown = "{name} est à terre : utilisez /rescue.",
		beingHelped = "{name} s'occupe de vous.",
		rescued = "{name} est de nouveau debout.",
		treated = "{name} va mieux.",

		noVehicle = "Pas de véhicule ici. Seul compte un véhicule où quelqu'un s'est assis.",
		vehicleFar = "{name} est trop loin du véhicule.",
		vehicleMoves = "Arrêtez d'abord le véhicule.",
		inVehicle = "{name} est déjà dans un véhicule.",
		notInVehicle = "{name} n'est pas dans un véhicule.",
		cuffsFirst = "{name} n'est pas menotté.",
		puttingIn = "Vous mettez {name} dans le véhicule",
		takingOut = "Vous sortez {name} du véhicule",
		putInAsk = "Monter dans le véhicule ?",
		takeOutAsk = "Sortir du véhicule ?",
		seatAskText = "{name} veut vous aider.",
		seatAsked = "On demande à {name}.",
		seatRefused = "{name} ne veut pas.",
		putIn = "{name} est dans le véhicule.",
		youPutIn = "{name} vous a mis dans le véhicule.",
		takenOut = "{name} est sorti du véhicule.",
		youTakenOut = "{name} vous a sorti du véhicule.",
		seatFull = "Pas de place libre pour {name}.",
		seatMissing = "La version de LeonidaMP de {name} ne le permet pas encore.",
		seatFailed = "Ça n'a pas marché. Rapprochez-vous du véhicule et réessayez.",
		gotAway = "{name} est sorti du véhicule !",

		down = "Quelqu'un est à terre, {where}.",
		call = "Appel de {name} (#{id}), {where} : {text}",
		whereKnown = "à {distance} m, direction {direction}",
		whereUnknown = "lieu inconnu",
		directions = { "nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest" },
		callSent = "Votre appel est parti.",
		callNobody = "Personne n'est en service pour répondre.",

		reasons = {
			not_enough_money = "Cette personne n'a pas de quoi payer.",
			account_full = "Ce compte ne peut pas contenir plus.",
			no_room = "Vos poches sont pleines.",
			too_heavy = "C'est trop lourd pour vous.",
			unknown_item = "Cet objet n'existe plus.",
			not_enough_items = "Vous ne l'avez plus.",
			invalid_amount = "Ce montant n'est pas valable.",
			not_found = "Cette personne est introuvable.",
			offline = "Cette personne n'est plus là.",
			is_down = "Cette personne est à terre.",
			timeout = "Pas de réponse. Vérifiez avant de réessayer.",
			other = "Ça n'a pas marché.",
		},
	},
}
