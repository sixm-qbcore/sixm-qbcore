-- Settings of leonidamp_jobs. `restart leonidamp_jobs` after a change.
-- The commands go by the job's `type` in leonidamp_core/config/jobs.luau, not its name:
-- "law" for the police, "medical" for the ambulance. A second police force with
-- type = "law" has them too. `grade` is always the lowest grade allowed, from 0.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 3, -- metres between two people for anything one does to the other

	-- A right of [discord.permissions] in server.toml that a job needs here, by its name: to go on duty, for the commands
	-- of the police and the ambulance, the armoury and the vehicles. Without the right they keep the job and what they
	-- have, can go off duty, give vehicles back and take handcuffs off. { police = "job.police", ambulance = "job.ems" }
	-- An armoury, an item in it and a vehicle of the fleet can have a `requires = "..."` of their own as well.
	requires = {},

	duty = {
		command = true, -- /duty from anywhere; false: only at a "duty" place
		never = { unemployed = true }, -- jobs without duty
		pause = 10, -- seconds between two changes
	},

	-- The item isn't used up. controls: more of the game's controls are kept from someone in handcuffs (fists, its
	-- own actions on people and things, cover, sprint). walk = false: they can't walk either.
	-- pose: { dict = "...", clip = "..." }, a gesture held meanwhile. It takes the whole body, so it needs
	-- walk = false. None is set: no clip for hands behind the back has been seen in the game.
	-- alone: handcuffs come off by themselves after so many minutes without police on duty within `metres`.
	-- alone = false: never.
	cuffs = { grade = 0, item = "handcuffs", ms = 2500, controls = true, walk = true, pose = false,
		alone = { minutes = 10, metres = 60 } },
	-- consent: someone who is neither in handcuffs, tied up nor down is asked first. false: searched without a word.
	-- pause: seconds between two such questions by one officer.
	search = { grade = 0, ms = 4000, consent = true, pause = 10 },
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
	-- limit: in so many hours, one character gets at most `times` times the `max` of each thing (an item's own
	-- `limit`: that many instead). limit = false: none. Left out: 12 hours and 3 times for a job of type "law".
	armouries = {
		police = {
			job = "police",
			limit = { hours = 12, times = 3 },
			items = {
				{ name = "handcuffs", grade = 0, max = 2 },
				{ name = "radio", grade = 0, max = 1 },
				{ name = "flashlight", grade = 0, max = 1 },
				{ name = "evidencebag", grade = 0, max = 20, count = 5 },
				{ name = "bandage", grade = 0, max = 5 },
				-- rounds: what goes in it, while leonidamp_arsenal runs. So many at a time, so many at most.
				{ name = "pistol", grade = 1, max = 1, rounds = { count = 30, max = 90 } },
				{ name = "flashbang", grade = 2, max = 2 },
				{ name = "rifle", grade = 3, max = 1, rounds = { count = 30, max = 120 } },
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
	-- /lead: police walk with somebody in handcuffs, who goes along at their side. lost: metres between the two at which
	-- it is over. false: no such command.
	lead = { command = "lead", grade = 0, lost = 8 },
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
		helpLead = "Lead someone in handcuffs, or let go of them (police)",
		leading = "You lead {name}. The same command lets go.",
		youAreLed = "{officer} leads you along.",
		leadEnded = "You let go of {name}.",
		leadLost = "You no longer lead {name}: {why}.",
		youWalkAlone = "Nobody leads you any more.",
		leadNobody = "Nobody in handcuffs is close enough.",
		leadCuffsFirst = "{name} has to be in handcuffs, and on their feet.",
		leadOnFoot = "Both of you have to be on foot.",
		leadOver = {
			gone = "one of you has left", duty = "you are off duty", unable = "you can't right now", free = "their hands are free",
			down = "they are down", vehicle = "a vehicle", far = "too far apart", old = "their game can't do that",
		},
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
		cuffsLoose = "There has been no police around for a while. You slip out of the handcuffs.",
		youUntied = "{name} untied you.",
		alreadyCuffed = "{name} is already in handcuffs.",
		notCuffed = "{name} isn't in handcuffs.",
		searching = "Searching {name}",
		youSearched = "{name} is searching you.",
		searchTitle = "Search",
		searchBag = "{name} wears a bag. Look inside?",
		bagRefused = "The bag of {name} can't be opened now.",
		searchText = "{name} asks to search you and may take what you carry. Do you agree?",
		searchAsked = "{name} has been asked.",
		searchRefused = "{name} doesn't agree to a search.",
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
		armouryUsed = "You have had your share. More in {hours} h {minutes} min.",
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
		wounds = "Wounds: {list}.",
		bleeds = "{part} (bleeding)",
		parts = { head = "head", chest = "chest", left_arm = "left arm", right_arm = "right arm", left_leg = "left leg", right_leg = "right leg" },

		-- Into a vehicle, and out of it
		noVehicle = "No vehicle here.",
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
		callTitle = "Call for help",
		downTitle = "Someone is down",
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
		helpLead = "Emmener quelqu'un de menotté, ou le lâcher (police)",
		leading = "Vous emmenez {name}. La même commande pour lâcher.",
		youAreLed = "{officer} vous emmène.",
		leadEnded = "Vous lâchez {name}.",
		leadLost = "Vous n'emmenez plus {name} : {why}.",
		youWalkAlone = "Plus personne ne vous emmène.",
		leadNobody = "Personne de menotté n'est assez près.",
		leadCuffsFirst = "{name} doit être menotté et debout.",
		leadOnFoot = "Vous devez être à pied tous les deux.",
		leadOver = {
			gone = "l'un de vous est parti", duty = "vous n'êtes plus en service", unable = "vous ne pouvez pas", free = "ses mains sont libres",
			down = "cette personne est à terre", vehicle = "un véhicule", far = "trop loin l'un de l'autre", old = "son jeu ne sait pas le faire",
		},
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
		cuffsLoose = "Aucune police dans les parages depuis un moment. Vous vous libérez des menottes.",
		youUntied = "{name} vous a détaché.",
		alreadyCuffed = "{name} est déjà menotté.",
		notCuffed = "{name} n'est pas menotté.",
		searching = "Vous fouillez {name}",
		youSearched = "{name} vous fouille.",
		searchTitle = "Fouille",
		searchBag = "{name} porte un sac. Regarder dedans ?",
		bagRefused = "Le sac de {name} ne s'ouvre pas pour l'instant.",
		searchText = "{name} demande à vous fouiller et pourra prendre ce que vous portez. Vous acceptez ?",
		searchAsked = "La question est posée à {name}.",
		searchRefused = "{name} refuse la fouille.",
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
		armouryUsed = "Vous avez eu votre part. Encore dans {hours} h {minutes} min.",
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
		wounds = "Blessures : {list}.",
		bleeds = "{part} (saigne)",
		parts = { head = "tête", chest = "torse", left_arm = "bras gauche", right_arm = "bras droit", left_leg = "jambe gauche", right_leg = "jambe droite" },

		noVehicle = "Pas de véhicule ici.",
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
		callTitle = "Appel à l'aide",
		downTitle = "Quelqu'un est à terre",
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
