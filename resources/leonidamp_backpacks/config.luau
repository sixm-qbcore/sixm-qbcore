-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Settings of leonidamp_backpacks. `restart leonidamp_backpacks` after a change. Weights are in grams.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	command = "bag", -- what one types for the menu

	-- What an item of the pockets becomes on somebody's back. The item itself is always an empty bag.
	--   slots, maxWeight: its room      weight: of the empty item
	--   ground: the model it has when set down      back: how it hangs on whoever wears it, nil for not at all
	kinds = {
		lm_daypack = {
			slots = 40, maxWeight = 50000, weight = 700,
			ground = "12e9374fbe172f78", -- a box: no model of a backpack is known to us
		},
		lm_haulbag = {
			slots = 40, maxWeight = 50000, weight = 1100,
			ground = "cc8b2ec5037e818d",
			back = { model = "cc8b2ec5037e818d", bone = "chest", offset = { x = 0, y = -0.2, z = 0 }, rotation = { x = 0, y = 0, z = 0 } },
		},
	},

	world = {
		reach = 2.5, -- metres from a bag on the ground to pick it up
		perPlayer = 3, -- bags one character can have standing around
		most = 200, -- on the whole server
		-- Days after which a bag nobody picked up is destroyed with everything in it. 0: never.
		keepDays = 0,
		down = 0.92, -- people are measured at the waist: the ground is this much lower
		distance = 60, -- metres from which it is seen
	},

	handReach = 3, -- metres between two people who hand a bag over
	handPause = 5, -- seconds between two offers of one person

	-- Who may look into the bag somebody wears: these types of jobs while on duty, from this near (/search of
	-- leonidamp_jobs asks for it), and staff with this permission of leonidamp_staff from anywhere. "": no staff.
	search = { police = { "law" }, reach = 3, staff = "rp.items" },

	grab = {
		helpless = true, -- from who has their hands up, is cuffed, tied up or down
		gestures = { "handsup" }, -- of leonidamp_emotes, that count as hands up
		snatch = true, -- from behind. They are warned, and keep it by turning round or getting away
		reach = 1.8, -- metres
		helplessMs = 3000, -- how long it takes
		snatchMs = 4000,
		pause = 15, -- seconds between two tries of the same person
		spared = 60, -- seconds nobody can snatch from someone who has just fought it off
	},

	-- The game's own clips: {dictionary, clip, milliseconds}. From someone standing, from someone lying there, and of
	-- the one who has to give it.
	clips = {
		grab = { "gameplay@interaction_prop@pickup@med_duffle@default@stand@back@mid", "enter_rf", 2500 },
		search = { "gameplay@interaction_prop@pickup@med_duffle@default@stand@back@ground", "enter_rf", 2500 },
		yield = { "gameplay@interaction_ped@handover@robbery@victim@toss@default_01@rh@stand@bag_hip", "front_0", 2500 },
	},
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		lm_daypack = "Daypack",
		lm_daypackHelp = "Straps, zips, plenty of room. Use it to put it on.",
		lm_haulbag = "Haul bag",
		lm_haulbagHelp = "Heavy canvas for heavy days. Use it to put it on.",
		help = "What you carry on your back, and what stands around",
		open = "Look inside",
		down = "Put it on the ground",
		downHelp = "It stays there with what is in it. Anyone can take it.",
		off = "Fold it away",
		offHelp = "Back into your pockets. Only while it is empty.",
		give = "Pass it on",
		giveHelp = "With everything in it, to someone next to you",
		lift = "Pick up: {bag}",
		nothing = "You carry nothing on your back",
		notAllowed = "That bag is none of your business.",
		nobody = "Nobody next to you has a free back",
		toWhom = "Pass it to whom?",
		offered = "{name} wants to pass you a bag with everything in it. Put it on?",
		declined = "{name} doesn't want it.",
		gave = "{name} carries your bag now.",
		got = "You carry the bag of {name} now.",
		worn = "On your back: {bag}",
		same = "You already carry one of these.",
		full = "One back, one bag.",
		notEmpty = "There are still things in it.",
		folded = "Folded away.",
		set = "You put it down.",
		lifted = "It's on your back.",
		away = "Too far apart.",
		here = "This is no place to leave a bag.",
		many = "You have left enough bags around.",
		inVehicle = "Not from inside a vehicle.",
		no_room = "Your pockets have no slot left for it.",
		too_heavy = "Your pockets can't take the weight.",
		unable = "Not in your state.",
		busy = "Hold on, that bag is in motion.",
		failed = "That went nowhere. Nothing has changed hands.",
		grab = "Take their bag",
		pull = "Yank the bag away",
		grabHelp = "From someone defenceless, or from behind",
		grabbing = "Getting hold of the bag",
		grabbed = "The bag is yours now.",
		lost = "{name} walked off with your bag.",
		lostUnseen = "Your back feels light. The bag is gone.",
		tugged = "Someone tugs at your bag! Face them or run.",
		turned = "They noticed you.",
		released = "You stopped pulling.",
		soon = "Wait a little before trying that again.",
		none = "Nobody here has a bag you could take.",
	},
	fr = {
		lm_daypack = "Sac de jour",
		lm_daypackHelp = "Des sangles, des poches, de la place. Utilisez-le pour le mettre.",
		lm_haulbag = "Sac de charge",
		lm_haulbagHelp = "Grosse toile pour grosses journées. Utilisez-le pour le mettre.",
		help = "Ce que vous portez sur le dos, et ce qui traîne autour",
		open = "Regarder dedans",
		down = "Le poser par terre",
		downHelp = "Il y reste avec son contenu. N'importe qui peut le prendre.",
		off = "Le replier",
		offHelp = "Retour dans vos poches. Seulement s'il est vide.",
		give = "Le passer",
		giveHelp = "Avec tout son contenu, à quelqu'un à côté de vous",
		lift = "Ramasser : {bag}",
		nothing = "Vous n'avez rien sur le dos",
		notAllowed = "Ce sac ne vous regarde pas.",
		nobody = "Personne à côté de vous n'a le dos libre",
		toWhom = "Le passer à qui ?",
		offered = "{name} veut vous passer un sac avec tout son contenu. Le mettre ?",
		declined = "{name} n'en veut pas.",
		gave = "{name} porte votre sac maintenant.",
		got = "Vous portez le sac de {name} maintenant.",
		worn = "Sur votre dos : {bag}",
		same = "Vous en portez déjà un pareil.",
		full = "Un dos, un sac.",
		notEmpty = "Il y a encore des choses dedans.",
		folded = "Replié.",
		set = "Vous l'avez posé.",
		lifted = "Il est sur votre dos.",
		away = "Trop loin l'un de l'autre.",
		here = "Ce n'est pas un endroit pour laisser un sac.",
		many = "Vous avez laissé assez de sacs traîner.",
		inVehicle = "Pas depuis un véhicule.",
		no_room = "Plus de place pour lui dans vos poches.",
		too_heavy = "Trop lourd pour vos poches.",
		unable = "Pas dans votre état.",
		busy = "Attendez, ce sac est en mouvement.",
		failed = "Sans effet. Rien n'a changé de mains.",
		grab = "Prendre son sac",
		pull = "Arracher le sac",
		grabHelp = "À quelqu'un sans défense, ou par derrière",
		grabbing = "Vous attrapez le sac",
		grabbed = "Le sac est à vous maintenant.",
		lost = "{name} est parti avec votre sac.",
		lostUnseen = "Votre dos est bien léger. Le sac a disparu.",
		tugged = "On tire sur votre sac ! Faites face ou fuyez.",
		turned = "On vous a remarqué.",
		released = "Vous avez cessé de tirer.",
		soon = "Attendez un peu avant de recommencer.",
		none = "Personne ici n'a de sac à prendre.",
	},
}
