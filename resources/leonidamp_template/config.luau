-- Settings of your script, in one place, so that nobody has to touch the code.
-- This file is only in `server_scripts`: players never receive it.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	price = 2, -- of one flyer
	reach = 5, -- metres
}

Config.text = {
	en = {
		item = "Flyer",
		itemHelp = "Somebody's handwriting.",
		stand = "Flyer stand",
		standPrompt = "Take a flyer",
		question = "One flyer is {price}. Take it?",
		took = "You took a flyer.",
		read = "It says: be kind.",
		giveHelp = "Hand one of your flyers to someone next to you",
		noFlyer = "You have no flyer.",
		tooFar = "You are too far away.",
		gave = "You gave a flyer to {name}.",
		got = "{name} gave you a flyer.",
		count = "Flyers taken since the last restart: {count}",
		failed = "That didn't work.",
		reasons = {
			not_enough_money = "You can't afford that.",
			no_room = "No pocket left for it.",
			too_heavy = "That is too heavy to carry.",
		},
	},
	fr = {
		item = "Tract",
		itemHelp = "Écrit à la main.",
		stand = "Présentoir à tracts",
		standPrompt = "Prendre un tract",
		question = "Un tract coûte {price}. Le prendre ?",
		took = "Vous avez pris un tract.",
		read = "Il dit : soyez gentils.",
		giveHelp = "Donner un de vos tracts à quelqu'un à côté de vous",
		noFlyer = "Vous n'avez pas de tract.",
		tooFar = "Vous êtes trop loin.",
		gave = "Vous avez donné un tract à {name}.",
		got = "{name} vous a donné un tract.",
		count = "Tracts pris depuis le dernier redémarrage : {count}",
		failed = "Ça n'a pas marché.",
		reasons = {
			not_enough_money = "Vous n'avez pas de quoi payer.",
			no_room = "Plus de poche pour ça.",
			too_heavy = "C'est trop lourd à porter.",
		},
	},
}
