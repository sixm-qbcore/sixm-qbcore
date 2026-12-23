-- Settings of leonidamp_bodycare. `restart leonidamp_bodycare` after a change.
-- As shipped it is gentle: light wounds close by themselves, and bleeding alone never takes anybody down.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- false: nobody gets wounds, and first aid kits work as they do without this resource.
	enabled = true,

	-- What a hit does. Numbers are percent of someone's full health that the hit really took:
	-- what a vest stopped, or another script refused, leaves no wound.
	wounds = {
		light = 3, -- a hit that took less leaves no new wound
		heavy = 40, -- from here on, all hits on one part together, the wound is heavy
	},

	bleeding = {
		-- How likely a hit starts it, 0 to 1. A kind that is not here never does.
		chance = { bullet = 0.35, explosion = 0.35, melee = 0.1 },
		heavy = true, -- a heavy wound always bleeds
		every = 20, -- seconds between two losses, 5 to 300
		light = 1, -- percent of full health a light wound costs each time
		deep = 2, -- and a heavy one
		most = 3, -- and all wounds of one person together
		stops = 3, -- minutes until a light wound stops bleeding by itself. 0: never
		deadly = false, -- true: it may take somebody down
		floor = 30, -- percent of full health it stops at while it is not deadly, 1 to 99
	},

	-- Minutes of play, without a new hit there, until a light wound is gone and a heavy one is light. 0: never.
	mending = { light = 10, heavy = 30 },

	effects = {
		-- A heavy leg wound: no jumping. This control has been seen to obey in the game.
		jump = true,
		-- And no sprinting. The game takes the name of this control; that it obeys was not checked in the game.
		sprint = false,
	},

	care = {
		reach = 3, -- metres to somebody you help
		step = 0.8, -- metres someone may move before the work stops
		-- One part: ends the bleeding, a light wound is gone and a heavy one becomes light. Gives no health.
		bandage = { item = "bandage", seconds = 5 },
		-- Everything at once, and full health. The same bar comes when the kit is used from the pockets.
		kit = { item = "medkit", seconds = 9 },
		-- Medics on duty. Their bandage closes a heavy wound too. /treat of leonidamp_jobs heals everything, as always.
		medic = { type = "medical", time = 0.6 },
		pause = 1, -- seconds between two tries
	},

	-- Medics are called once for somebody who bleeds and is weak. Needs leonidamp_incidents.
	alert = {
		enabled = true,
		below = 45, -- percent of full health
		pause = 300, -- seconds before the same person is called for again
	},

	command = "body", -- opens the page: yours, or that of somebody next to you
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		help = "Your wounds, or those of somebody next to you",
		title = "Body",
		mine = "My wounds",
		tend = "Help somebody wounded",
		look = "Look at their wounds",
		head = "Head", chest = "Chest",
		left_arm = "Left arm", right_arm = "Right arm", left_leg = "Left leg", right_leg = "Right leg",
		whole = "Unhurt", light = "Light wound", heavy = "Heavy wound", bleeding = "Bleeding",
		health = "Health", armour = "Armour", tip = "You are bleeding. Stop it before it drains you.",
		fine = "No wounds",
		fineOther = "{name} has no wounds",
		limp = "Your leg won't let you jump.",
		bandage = "Bandage", kit = "First aid kit", kitHelp = "All wounds, and full health",
		left = "{count} left", none = "None in your pockets",
		people = "Wounded near you", me = "Me", close = "Close", pick = "Pick a part",
		wounded = "{part}: {level}.",
		starts = "You are bleeding: {part}. /{command} shows your wounds.",
		stops = "The bleeding has stopped.",
		weak = "You are losing a lot of blood. Find a bandage or a medic.",
		dressing = "Bandaging: {part}",
		curing = "Using a first aid kit",
		dressed = "{part}: taken care of.",
		cured = "All wounds are taken care of.",
		helped = "{name} is taking care of your wounds. Stay where you are.",
		stopped = "You stopped.",
		off = "Wounds are switched off on this server.",
		unable = "You can't do that now.",
		isDown = "{name} is down: that takes a medic.",
		tooFar = "You are too far away.",
		busy = "Somebody is already at it.",
		nothing = "There is nothing to treat there.",
		noItem = "You need: {item}",
		nobody = "Nobody wounded is close enough.",
		failed = "That didn't work.",
		alertTitle = "Heavy bleeding",
		alertText = "{name} is losing blood",
	},
	fr = {
		help = "Vos blessures, ou celles de quelqu'un à côté de vous",
		title = "Corps",
		mine = "Mes blessures",
		tend = "Aider un blessé",
		look = "Regarder ses blessures",
		head = "Tête", chest = "Torse",
		left_arm = "Bras gauche", right_arm = "Bras droit", left_leg = "Jambe gauche", right_leg = "Jambe droite",
		whole = "Indemne", light = "Blessure légère", heavy = "Blessure grave", bleeding = "Saigne",
		health = "Santé", armour = "Gilet", tip = "Vous saignez. Arrêtez le sang avant qu'il ne vous épuise.",
		fine = "Aucune blessure",
		fineOther = "{name} n'a aucune blessure",
		limp = "Votre jambe ne vous laisse pas sauter.",
		bandage = "Bandage", kit = "Trousse de secours", kitHelp = "Toutes les blessures, et la santé au maximum",
		left = "{count} en stock", none = "Vous n'en avez pas sur vous",
		people = "Blessés près de vous", me = "Moi", close = "Fermer", pick = "Choisissez une partie",
		wounded = "{part} : {level}.",
		starts = "Vous saignez : {part}. /{command} montre vos blessures.",
		stops = "Le saignement s'est arrêté.",
		weak = "Vous perdez beaucoup de sang. Trouvez un bandage ou un médecin.",
		dressing = "Bandage : {part}",
		curing = "Utilisation d'une trousse de secours",
		dressed = "{part} : c'est soigné.",
		cured = "Toutes les blessures sont soignées.",
		helped = "{name} soigne vos blessures. Restez où vous êtes.",
		stopped = "Vous avez arrêté.",
		off = "Les blessures sont désactivées sur ce serveur.",
		unable = "Vous ne pouvez pas faire ça maintenant.",
		isDown = "{name} est à terre : il faut un médecin.",
		tooFar = "Vous êtes trop loin.",
		busy = "Quelqu'un s'en occupe déjà.",
		nothing = "Il n'y a rien à soigner là.",
		noItem = "Il vous faut : {item}",
		nobody = "Aucun blessé n'est assez près.",
		failed = "Ça n'a pas marché.",
		alertTitle = "Hémorragie",
		alertText = "{name} perd du sang",
	},
}
