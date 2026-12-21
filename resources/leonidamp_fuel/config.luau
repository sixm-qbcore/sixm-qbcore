-- Settings of leonidamp_fuel. `restart leonidamp_fuel` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	command = "fuel", -- what one types to read the gauge
	accounts = { "cash", "bank" }, -- how one may pay, in the order shown

	tank = 60, -- litres in a full tank, the same for every vehicle
	perKm = 1.5, -- litres used for each kilometre. Distances are short here: 40 km to a tank
	fresh = 100, -- percent in the tank of a vehicle that was never driven with this resource
	street = { low = 20, high = 90 }, -- percent in the tank of a car that is nobody's (stolen, from the street): at random between
	-- these two, and forgotten once the car is gone. nil: those cars need no fuel
	low = 15, -- percent: the driver is warned
	fastest = 150, -- metres a second: someone further away than that was moved, and didn't drive

	pump = {
		price = 3, -- for one litre. A place can have its own: /place set <number> price 4
		ms = 150, -- for one litre
		reach = 10, -- metres: someone who goes further away from the pump is done
	},

	jerrycan = {
		litres = 15,
		price = 60, -- at the pump, full. nil: pumps don't sell any
		weight = 12000, -- grams
		ms = 6000, -- how long emptying it into the tank takes
		reach = 5, -- metres from the vehicle, for someone on foot
	},
}

-- Models that need no fuel: those one pedals or pushes.
Config.without = {
	["70d54e4d43616bcb"] = true, -- bmx
	["c90b5928e300da7f"] = true, -- cruiser
	["b8a9409bd69c586c"] = true, -- scorcher
	["c6886898e7aae4af"] = true, -- tribike
	["7f6580222551992e"] = true, -- wheelchair
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		place = "Petrol station",
		prompt = "Fill up",
		help = "How much fuel is left",
		gauge = "Fuel: {level} of {tank} litres.",
		low = "Fuel is running low: {level} litres left.",
		empty = "The tank is empty.",
		old = "Your version of LeonidaMP is too old for this server's fuel. Please update it.",
		priceHelp = "{price} a litre",
		fill = "Fill up: {litres} litres",
		some = "Some litres",
		litres = "Litres, at {price} each",
		buyCan = "A full jerrycan",
		can = "Jerrycan",
		canHelp = "{litres} litres, for an empty tank by the road.",
		cash = "Pay in cash",
		bank = "Pay by bank",
		filling = "Filling the tank",
		filled = "{litres} litres for {price}.",
		poured = "{litres} litres more in the tank.",
		bought = "You took a jerrycan.",
		full = "There is no room for it in the tank.",
		noFuel = "This vehicle needs no fuel from you.",
		notDriver = "You have to be at the wheel.",
		noCar = "There is no vehicle of anybody's next to you.",
		busy = "Somebody is filling it already.",
		moved = "The vehicle moved, or you did.",
		walkedAway = "You went too far away.",
		unable = "You can't do that now.",
		stopped = "You stopped.",
		wait = "One moment.",
		reason = "Fuel",
		reasons = {
			not_enough_money = "You can't afford that.",
			not_enough_items = "You have no jerrycan any more.",
			no_room = "No pocket left for it.",
			too_heavy = "That is too heavy to carry.",
			timeout = "No answer. Check your money before trying again.",
			other = "That didn't work.",
		},
	},
	fr = {
		place = "Station-service",
		prompt = "Faire le plein",
		help = "Combien il reste de carburant",
		gauge = "Carburant : {level} litres sur {tank}.",
		low = "Il reste peu de carburant : {level} litres.",
		empty = "Le réservoir est vide.",
		old = "Votre version de LeonidaMP est trop ancienne pour le carburant de ce serveur. Mettez-la à jour.",
		priceHelp = "{price} le litre",
		fill = "Faire le plein : {litres} litres",
		some = "Quelques litres",
		litres = "Litres, à {price} chacun",
		buyCan = "Un jerrican plein",
		can = "Jerrican",
		canHelp = "{litres} litres, pour un réservoir vide au bord de la route.",
		cash = "Payer en liquide",
		bank = "Payer par la banque",
		filling = "Remplissage du réservoir",
		filled = "{litres} litres pour {price}.",
		poured = "{litres} litres de plus dans le réservoir.",
		bought = "Vous avez pris un jerrican.",
		full = "Il n'y a pas la place dans le réservoir.",
		noFuel = "Ce véhicule n'a pas besoin de votre carburant.",
		notDriver = "Il faut être au volant.",
		noCar = "Il n'y a aucun véhicule de quelqu'un à côté de vous.",
		busy = "Quelqu'un le remplit déjà.",
		moved = "Le véhicule a bougé, ou vous.",
		walkedAway = "Vous êtes allé trop loin.",
		unable = "Vous ne pouvez pas faire ça maintenant.",
		stopped = "Vous avez arrêté.",
		wait = "Un instant.",
		reason = "Carburant",
		reasons = {
			not_enough_money = "Vous n'avez pas de quoi payer.",
			not_enough_items = "Vous n'avez plus de jerrican.",
			no_room = "Plus de poche pour ça.",
			too_heavy = "C'est trop lourd à porter.",
			timeout = "Pas de réponse. Vérifiez votre argent avant de réessayer.",
			other = "Ça n'a pas marché.",
		},
	},
}
