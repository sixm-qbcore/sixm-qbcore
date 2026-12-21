-- Settings of leonidamp_delivery. `restart leonidamp_delivery` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	fewest = 3, -- parcels in a round, from
	most = 6, -- to
	weight = 1500, -- of one parcel, in grams
	deposit = 25, -- for each parcel: back when it is delivered or brought back
	accounts = { "cash", "bank" }, -- where the deposit is taken, tried in this order. The pay goes there too

	-- A parcel pays `base`, and `perKm` for each kilometre, as the crow flies, between
	-- the place before and this one.
	base = 15,
	perKm = 45,
	maxPay = 400, -- the most one parcel pays, however far
	maxSpeed = 70, -- metres a second, 70 is 250 km/h. Someone who got there faster isn't paid

	away = 150, -- metres: nearer places than this to the depot get no parcels
	apart = 100, -- metres: no two places of a round are closer together
	reach = 4, -- metres from the mark to hand a parcel over, on foot
	seconds = 3, -- handing over takes this long
	minutes = 45, -- for a whole round. The deposit of what is left is lost after that
	-- Anyone may do this work. For someone on duty in this job, the company gets this much more, in percent of
	-- what they are paid: nothing is taken from them. nil: no company.
	company = { job = "courier", percent = 10 },
	perHour = 6, -- rounds one character gets in an hour. 0: no limit
}

-- The types of place that get parcels. Places only for a job or a gang never do.
Config.types = { "bank", "atm", "shop", "garage", "clothing", "dealership", "impound", "fish_market" }

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		companyReason = "Parcel delivered",
		depot = "Parcel depot",
		depotPrompt = "Deliver parcels",
		item = "Parcel",
		itemHelp = "Somebody waits for it. Worth nothing to anyone else.",
		helpCommand = "Your round of parcels: what is left, where to go, and giving up",
		onMap = "On the map",
		goingTo = "{place}: follow the beam, it is on your map.",

		offer = "A round of parcels",
		offerHelp = "You have {minutes} minutes, and get the deposit back with each parcel",
		parcels = "{count} parcels",
		deposit = "Deposit: {price}",
		nowhere = "There is nothing to deliver today.",
		enough = "That was enough for now. Come back in {minutes} min.",
		slowDown = "One moment.",
		walkedAway = "You walked away.",
		unable = "You can't do that in your state.",
		started = "{count} parcels. The places are on your map: stop there, and stand on the mark.",
		noMarks = "Your version of LeonidaMP can't show them: /delivery says where they are.",

		round = "Your round",
		left = "Parcels left: {count}. Time left: {minutes} min",
		where = "{distance} m to the {direction}",
		directions = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" },
		giveBack = "Bring the parcels back",
		giveBackHelp = "You get the deposit of those you still have",
		giveUp = "Give up",
		giveUpHelp = "The parcels go, and so does their deposit: {price}",
		giveUpSure = "Give up the round?",
		noRound = "You have no round. Take one at a parcel depot.",

		handing = "Handing over a parcel",
		delivered = "Delivered: {label}. You get {price}, and the deposit.",
		tooFast = "Delivered: {label}. Nobody drives that fast: you only get the deposit.",
		noParcel = "You have no parcel of this round on you.",
		stopped = "You keep the parcel. Walk away and come back to hand it over.",
		finished = "That was the last one. Well done.",
		broughtBack = "The round is over. Deposit back: {price}",
		gaveUp = "You gave up the round.",
		late = "You took too long: the round is over, and the deposit of what was left is gone.",
		payReason = "Parcel: {label}",
		depositReason = "Deposit for parcels",

		reasons = {
			not_enough_money = "You can't afford the deposit.",
			account_full = "You can't hold that much money.",
			no_room = "Your pockets are full.",
			too_heavy = "That is too heavy for you. Make room first.",
			other = "That didn't work. Check before trying again.",
		},
	},
	fr = {
		companyReason = "Colis livré",
		depot = "Dépôt de colis",
		depotPrompt = "Livrer des colis",
		item = "Colis",
		itemHelp = "Quelqu'un l'attend. Ne vaut rien pour les autres.",
		helpCommand = "Votre tournée de colis : ce qui reste, où aller, et abandonner",
		onMap = "Sur la carte",
		goingTo = "{place} : suivez le faisceau, il est sur votre carte.",

		offer = "Une tournée de colis",
		offerHelp = "Vous avez {minutes} minutes, et la caution vous revient avec chaque colis",
		parcels = "{count} colis",
		deposit = "Caution : {price}",
		nowhere = "Il n'y a rien à livrer aujourd'hui.",
		enough = "C'est assez pour l'instant. Revenez dans {minutes} min.",
		slowDown = "Un instant.",
		walkedAway = "Vous vous êtes éloigné.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		started = "{count} colis. Les lieux sont sur votre carte : arrêtez-vous là, et mettez-vous sur la marque.",
		noMarks = "Votre version de LeonidaMP ne peut pas les montrer : /delivery dit où ils sont.",

		round = "Votre tournée",
		left = "Colis restants : {count}. Temps restant : {minutes} min",
		where = "à {distance} m, direction {direction}",
		directions = { "nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest" },
		giveBack = "Rapporter les colis",
		giveBackHelp = "La caution de ceux que vous avez encore vous est rendue",
		giveUp = "Abandonner",
		giveUpHelp = "Les colis partent, et leur caution aussi : {price}",
		giveUpSure = "Abandonner la tournée ?",
		noRound = "Vous n'avez pas de tournée. Prenez-en une à un dépôt de colis.",

		handing = "Vous remettez un colis",
		delivered = "Livré : {label}. Vous recevez {price}, et la caution.",
		tooFast = "Livré : {label}. Personne ne roule aussi vite : vous ne recevez que la caution.",
		noParcel = "Vous n'avez pas de colis de cette tournée sur vous.",
		stopped = "Vous gardez le colis. Éloignez-vous et revenez pour le remettre.",
		finished = "C'était le dernier. Bien joué.",
		broughtBack = "La tournée est finie. Caution rendue : {price}",
		gaveUp = "Vous avez abandonné la tournée.",
		late = "Vous avez mis trop de temps : la tournée est finie, et la caution de ce qui restait est perdue.",
		payReason = "Colis : {label}",
		depositReason = "Caution pour des colis",

		reasons = {
			not_enough_money = "Vous n'avez pas de quoi payer la caution.",
			account_full = "Vous ne pouvez pas porter autant d'argent.",
			no_room = "Vos poches sont pleines.",
			too_heavy = "C'est trop lourd pour vous. Faites d'abord de la place.",
			other = "Ça n'a pas marché. Vérifiez avant de réessayer.",
		},
	},
}
