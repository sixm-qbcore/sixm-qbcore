-- Settings of leonidamp_repair. `restart leonidamp_repair` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 10, -- metres: a driver who goes further away from the workshop is done
	accounts = { "cash", "bank" }, -- how a driver may pay, in the order shown

	kit = { ms = 15000 }, -- how long it takes with a repair kit

	-- A place of type "repair_shop" with a mechanic near it.
	shop = {
		type = "mechanic", -- type of the jobs (leonidamp_core/config/jobs.luau) that do this work
		distance = 20, -- metres from the workshop a mechanic may be
		min = 50, -- the price a mechanic may ask
		max = 1500,
		usual = 300, -- what is filled in at first
		ms = 10000, -- how long the mechanic works on it
		wait = 45, -- seconds to answer, for the mechanic and then for the driver
		pause = 20, -- seconds before the same driver can call the mechanics again
		share = 50, -- percent of the price for the company account; the mechanic gets the rest
		account = "bank", -- where the mechanic's part goes
	},

	-- Without a mechanic on duty anywhere. Dearer than any mechanic, so that they have work.
	auto = {
		enabled = true,
		always = false, -- true: also when mechanics are on duty but none is there or wants to
		price = 2000,
		ms = 20000,
	},
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		place = "Workshop",
		prompt = "Have your vehicle repaired",
		repairing = "Repairing",
		repaired = "Your vehicle is as good as new.",
		kitKept = "You keep your repair kit.",
		stopped = "You stopped.",
		slowDown = "One moment.",
		ok = "Done.",
		old = "Your version of LeonidaMP can't repair vehicles. Please update it.",
		noCar = "Sit at the wheel of the vehicle, if there is still something to repair.",
		notDriver = "You have to be at the wheel.",
		whole = "There is nothing to repair.",
		moving = "Stand still.",
		cant = "This vehicle can't be repaired now.",
		unable = "You can't do that now.",
		walkedAway = "You went too far away.",
		changed = "That isn't the same vehicle any more.",
		asked = "The mechanics are looking at it.",
		offerTitle = "A repair",
		offer = "{name} wants a vehicle repaired here. Your price, from {min} to {max}?",
		price = "Price",
		taken = "Somebody else took it, or they are gone.",
		nobody = "No mechanic took it.",
		busy = "The mechanics have their hands full. Try again in a moment.",
		away = "A mechanic is on duty, but not here. They know you are waiting.",
		waiting = "{name} waits for a mechanic at: {place}",
		quoteTitle = "{name}: {price}",
		quoteHelp = "You pay once the work is done",
		autoTitle = "No mechanic on duty: {price}",
		autoHelp = "The workshop does it without one, for more",
		cash = "Pay in cash",
		bank = "Pay by bank",
		refused = "{name} didn't agree.",
		agreed = "{name} agreed. Stay close.",
		mechanicGone = "The mechanic stopped. You paid nothing.",
		paid = "You paid {price}.",
		refunded = "It couldn't be repaired. You got your money back.",
		notRepaired = "It couldn't be repaired. Nobody was paid.",
		earned = "{amount} for your work.",
		reason = "Repair",
		refundReason = "Repair: money back",
		companyReason = "Repair by {name}",
		reasons = {
			not_enough_money = "You can't afford that.",
			timeout = "No answer. Check your money before trying again.",
			other = "That didn't work.",
		},
	},
	fr = {
		place = "Atelier",
		prompt = "Faire réparer votre véhicule",
		repairing = "Réparation",
		repaired = "Votre véhicule est comme neuf.",
		kitKept = "Vous gardez votre kit de réparation.",
		stopped = "Vous avez arrêté.",
		slowDown = "Un instant.",
		ok = "C'est fait.",
		old = "Votre version de LeonidaMP ne sait pas réparer les véhicules. Mettez-la à jour.",
		noCar = "Installez-vous au volant du véhicule, s'il reste quelque chose à réparer.",
		notDriver = "Il faut être au volant.",
		whole = "Il n'y a rien à réparer.",
		moving = "Restez à l'arrêt.",
		cant = "Ce véhicule ne peut pas être réparé maintenant.",
		unable = "Vous ne pouvez pas faire ça maintenant.",
		walkedAway = "Vous êtes allé trop loin.",
		changed = "Ce n'est plus le même véhicule.",
		asked = "Les mécaniciens regardent ça.",
		offerTitle = "Une réparation",
		offer = "{name} veut faire réparer un véhicule ici. Votre prix, de {min} à {max} ?",
		price = "Prix",
		taken = "Quelqu'un d'autre s'en occupe, ou la personne est partie.",
		nobody = "Aucun mécanicien ne s'en occupe.",
		busy = "Les mécaniciens sont déjà occupés. Réessayez dans un instant.",
		away = "Un mécanicien est en service, mais pas ici. Il sait que vous attendez.",
		waiting = "{name} attend un mécanicien ici : {place}",
		quoteTitle = "{name} : {price}",
		quoteHelp = "Vous payez une fois le travail fait",
		autoTitle = "Aucun mécanicien en service : {price}",
		autoHelp = "L'atelier s'en charge sans lui, pour plus cher",
		cash = "Payer en liquide",
		bank = "Payer par la banque",
		refused = "{name} n'est pas d'accord.",
		agreed = "{name} est d'accord. Restez à côté.",
		mechanicGone = "Le mécanicien a arrêté. Vous n'avez rien payé.",
		paid = "Vous avez payé {price}.",
		refunded = "La réparation n'a pas pu se faire. Votre argent vous a été rendu.",
		notRepaired = "La réparation n'a pas pu se faire. Personne n'a été payé.",
		earned = "{amount} pour votre travail.",
		reason = "Réparation",
		refundReason = "Réparation : remboursement",
		companyReason = "Réparation par {name}",
		reasons = {
			not_enough_money = "Vous n'avez pas de quoi payer.",
			timeout = "Pas de réponse. Vérifiez votre argent avant de réessayer.",
			other = "Ça n'a pas marché.",
		},
	},
}
