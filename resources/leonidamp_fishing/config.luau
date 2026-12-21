-- Settings of leonidamp_fishing. `restart leonidamp_fishing` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	rod = "fishingrod", -- the item one needs. It isn't used up
	reach = 6, -- metres. Someone who walks further away is done
	minSeconds = 10, -- one try takes between these two, drawn each time
	maxSeconds = 22,
	pause = 2, -- seconds between two tries
	-- Anyone may do this work. For someone on duty in this job, the company gets this much more, in percent of
	-- what they are paid: nothing is taken from them. nil: no company.
	company = { job = "fisher", percent = 10 },
	perHour = 60, -- tries one character gets in an hour, whatever comes of them. 0: no limit

	-- What each fish sold takes off the price of its kind, for everyone, in percent;
	-- how low it can go, in percent; and how many sold fish are forgotten each minute.
	market = { drop = 1, lowest = 60, back = 2 },
}

-- What may bite. chance: against the sum of all of them. No name: it got away.
-- price: what a fish market pays; without one it doesn't take it.
-- weight, in grams: this resource makes the item, and its name is in Config.text.items.
-- Without one, it is an item that exists already.
Config.catches = {
	{ chance = 20 },
	{ name = "sardine", chance = 20, price = 5, weight = 150 },
	{ name = "fish", chance = 24, price = 12 },
	{ name = "snapper", chance = 12, price = 24, weight = 1400 },
	{ name = "grouper", chance = 6, price = 42, weight = 3500 },
	{ name = "tarpon", chance = 2, price = 110, weight = 9000 },
	{ name = "seaweed", chance = 10, weight = 200 },
	{ name = "oldboot", chance = 6, weight = 900 },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		companyReason = "Fish sold",
		spot = "Fishing spot",
		spotPrompt = "Fish",
		market = "Fish market",
		marketPrompt = "Sell your fish",
		fishing = "Fishing",
		needRod = "You need a fishing rod.",
		unable = "You can't fish like this.",
		busy = "Your line is out already.",
		slowDown = "One moment.",
		enough = "The fish have had enough of you. Try again in {minutes} min.",
		walkedAway = "You walked away.",
		stopped = "You pull your line in.",
		gotAway = "It got away.",
		caught = "You caught: {item}",
		pocketsFull = "Your pockets are full. Make room first.",
		letGo = "{item}: no room for it. You let it go.",
		nothing = "Come back with fish.",
		sellAll = "Sell everything",
		each = "{price} each",
		sold = "Sold for {price}.",
		lower = "The price has just gone down. Look again.",
		gone = "You don't have that many any more.",
		reason = "Fish",
		failed = "That didn't work. Check before trying again.",
		accountFull = "You can't hold that much money.",
		items = {
			sardine = { "Sardine", "Small and shiny." },
			snapper = { "Red snapper", "Good on the grill." },
			grouper = { "Grouper", "It put up a fight." },
			tarpon = { "Tarpon", "Nobody will believe you." },
			seaweed = { "Seaweed", "Wet, and nobody wants it." },
			oldboot = { "Old boot", "Left foot." },
		},
	},
	fr = {
		companyReason = "Poisson vendu",
		spot = "Coin de pêche",
		spotPrompt = "Pêcher",
		market = "Marché aux poissons",
		marketPrompt = "Vendre vos poissons",
		fishing = "Vous pêchez",
		needRod = "Il vous faut une canne à pêche.",
		unable = "Vous ne pouvez pas pêcher comme ça.",
		busy = "Votre ligne est déjà à l'eau.",
		slowDown = "Un instant.",
		enough = "Les poissons vous ont assez vu. Réessayez dans {minutes} min.",
		walkedAway = "Vous vous êtes éloigné.",
		stopped = "Vous ramenez votre ligne.",
		gotAway = "Il s'est échappé.",
		caught = "Vous avez attrapé : {item}",
		pocketsFull = "Vos poches sont pleines. Faites d'abord de la place.",
		letGo = "{item} : pas de place pour ça. Vous le relâchez.",
		nothing = "Revenez avec du poisson.",
		sellAll = "Tout vendre",
		each = "{price} pièce",
		sold = "Vendu pour {price}.",
		lower = "Le prix vient de baisser. Regardez de nouveau.",
		gone = "Vous n'en avez plus autant.",
		reason = "Poisson",
		failed = "Ça n'a pas marché. Vérifiez avant de réessayer.",
		accountFull = "Vous ne pouvez pas porter autant d'argent.",
		items = {
			sardine = { "Sardine", "Petite et brillante." },
			snapper = { "Vivaneau rouge", "Bon sur le gril." },
			grouper = { "Mérou", "Il s'est bien défendu." },
			tarpon = { "Tarpon", "Personne ne vous croira." },
			seaweed = { "Algues", "Mouillées, et personne n'en veut." },
			oldboot = { "Vieille botte", "Pied gauche." },
		},
	},
}
