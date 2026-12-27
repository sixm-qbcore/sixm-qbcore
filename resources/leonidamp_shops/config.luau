-- Settings of leonidamp_shops. `restart leonidamp_shops` after a change.
-- What dealerships sell is in vehicles.luau (models from Kerosene's list, MIT licence).

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 5, -- metres: someone who walks further away from the shop is done
	accounts = { "cash", "bank" }, -- how one may pay, in the order shown
	maxCount = 20, -- most of one item in one purchase, unless the item says otherwise
	pause = 1, -- seconds between two purchases of the same player
	-- true: whatever leonidamp_craftbench works with and no shop below sells is added to the hardware store. Without this
	-- line, as in a config.luau from an earlier version, it is as well. false: only what is listed.
	materials = false,

	dealership = {
		-- Part of each sale that goes to a job's shared account, in percent (0: none).
		share = 10,
		society = "cardealer",
		-- true: the vehicle stands there once it is paid, for its owner to drive away. Where:
		-- the first free `vehiclespawn` place with the dealership's name (then name-2, name-3...).
		-- None put down, or none free: it waits in the garage.
		-- The named garage or nearest public one is also recorded for immediate handover.
		handOver = true,
		-- Someone on duty for that society sells to the person next to them, who picks how to pay. margins: percent
		-- on top of the list price that the dealer can choose; they go to the society with its share.
		-- reach: metres between the two. wait: seconds an offer stands. pause: seconds before the same dealer may ask
		-- somebody again who said no. command: what the buyer types to see it, beside the counter's own menu.
		-- sale = false: only the counter sells.
		sale = { grade = 0, reach = 4, margins = { 0, 5, 10, 20 }, wait = 60, pause = 60, command = "offer" },
		spotRoom = 3.5, -- metres: someone, or a vehicle, this close to a spot makes it taken
	},
}

-- What shops sell. A place of type "shop" names one of these in its data:
-- stock = "general". Item names are those of leonidamp_core/config/items.luau.
-- licence: needed to buy (kept in the character's metadata, given by leonidamp_jobs'
-- /licence). On the whole shop, or on one item. max: most at once.
-- arsenal: a line of leonidamp_arsenal, on the shelf while that resource says the game has it. A line whose item no
-- resource has registered isn't shown; it comes back when that resource starts.
-- requires: a right of [discord.permissions] in server.toml needed to buy, such as "vip.shop". On the whole shop, or on
-- one item. The same in vehicles.luau, on a category or a vehicle. What somebody has bought stays theirs.
-- A shop's name is in Config.text, under `stock`.
Config.stock = {
	general = {
		items = {
			{ name = "water", price = 4 },
			{ name = "cola", price = 5 },
			{ name = "coffee", price = 6 },
			{ name = "bread", price = 5 },
			{ name = "orange", price = 3 },
			{ name = "sandwich", price = 14 },
			{ name = "burger", price = 12 },
			{ name = "lighter", price = 8 },
			{ name = "phone", price = 350, max = 1 },
			-- Those of leonidamp_phone.
			{ name = "leonida_phone_tide", price = 290, max = 1 },
			{ name = "leonida_phone_palmetto", price = 420, max = 1 },
			{ name = "leonida_phone_mangrove", price = 540, max = 1 },
			{ name = "leonida_phone_neon", price = 720, max = 1 },
			{ name = "leonida_phone_marlin", price = 980, max = 1 },
			-- Empty bags of leonidamp_backpacks.
			{ name = "lm_daypack", price = 140, max = 1 },
			{ name = "lm_haulbag", price = 190, max = 1 },
			{ name = "radio", price = 180, max = 1 },
		},
	},
	hardware = {
		items = {
			{ name = "repairkit", price = 250, max = 5 },
			{ name = "rope", price = 35 },
			{ name = "flashlight", price = 45, max = 1 },
			{ name = "binoculars", price = 120, max = 1 },
			{ name = "fishingrod", price = 95, max = 1 },
			{ name = "crowbar", price = 60, max = 1 },
			{ name = "sledgehammer", price = 110, max = 1 },
			-- What the benches of leonidamp_craftbench work with. After a change here run its economy test (see its README.md).
			{ name = "scrap", price = 20 },
			{ name = "craft_timber", price = 14 },
			{ name = "craft_cloth", price = 9 },
			{ name = "craft_fixings", price = 4 },
			{ name = "craft_wiring", price = 12 },
			{ name = "craft_toolset", price = 120, max = 1 },
			{ name = "craft_sewingkit", price = 40, max = 1 },
			{ name = "craft_pan", price = 55, max = 1 },
		},
	},
	clinic = {
		items = {
			{ name = "bandage", price = 25 },
			{ name = "medkit", price = 400, max = 3 },
			{ name = "water", price = 4 },
		},
	},
	guns = {
		items = {
			{ name = "knife", price = 180, max = 1 },
			{ name = "bat", price = 70, max = 1 },
			{ name = "pistol", price = 2500, max = 1, licence = "weapon" },
			{ name = "rifle", price = 9500, max = 1, licence = "weapon" },
			{ name = "sidearm_minnow", price = 1600, max = 1, licence = "weapon", arsenal = true },
			{ name = "sidearm_seagrape", price = 2300, max = 1, licence = "weapon", arsenal = true },
			{ name = "wheelgun_cypress", price = 2100, max = 1, licence = "weapon", arsenal = true },
			{ name = "marksman_marshhare", price = 3400, max = 1, licence = "weapon", arsenal = true },
			{ name = "scatter_mullet", price = 4200, max = 1, licence = "weapon", arsenal = true },
			{ name = "rounds_sidearm", price = 3, max = 100, licence = "weapon", arsenal = true },
			{ name = "rounds_wheelgun", price = 4, max = 60, licence = "weapon", arsenal = true },
			{ name = "rounds_carbine", price = 6, max = 120, licence = "weapon", arsenal = true },
			{ name = "rounds_smallbore", price = 2, max = 100, licence = "weapon", arsenal = true },
			{ name = "rounds_shell", price = 7, max = 40, licence = "weapon", arsenal = true },
		},
	},
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		shop = "Shop",
		shopPrompt = "See what they sell",
		dealership = "Dealership",
		dealershipPrompt = "See the vehicles",
		purse = "Cash {cash}, bank {bank}",
		each = "{price} each",
		count = "How many",
		payWith = "Pay with",
		cash = "Cash",
		bank = "Bank",
		payCash = "Pay in cash",
		payBank = "Pay by bank",
		bought = "{count} x {item} for {price}.",
		needsLicence = "Needs a licence: {licence}",
		closed = "This shop has nothing to sell yet.",
		walkedAway = "You walked away.",
		sellBeside = "Offer it to the person beside you",
		nobodyBeside = "There is no customer beside you.",
		listPrice = "At list price",
		listPlus = "List price and {percent}%",
		offerTo = "An offer for {name}",
		offerFrom = "{name} offers you this vehicle.",
		offered = "{name} has your offer.",
		offerArrived = "{name} offers you the {label} for {price}. See it at the counter, or type /{command}.",
		offerNo = "No, thanks",
		offerSure = "Pay {price} for the {label}?",
		offerNone = "Nobody has an offer for you.",
		offerPending = "{name} still has an offer to answer.",
		offerWait = "{name} said no a moment ago. Give them some time.",
		helpOffer = "See what a car dealer offers you",
		offerRefused = "No deal with {name}.",
		offerOff = "The offer no longer stands.",
		offerPaid = "{name} paid {price} for the {label}.",
		soldOut = "They don't have that any more.",
		slowDown = "One moment.",
		unable = "You can't do that in your state.",
		shopReason = "{shop}: {count} x {item}",
		vehicleReason = "Vehicle: {label}",
		shareReason = "Sale: {label}",
		boughtHere = "The {label} is yours. Your home garage is {garage}. You may also park it at another garage.",
		boughtVehicle = "The {label} is yours. It is stored at {garage}.",
		noGarage = "There is no garage to deliver to yet. Tell the staff.",
		-- Names of what is in Config.stock and vehicles.luau, and of the licences.
		stock = { general = "General store", hardware = "Hardware store", clinic = "Clinic supplies", guns = "Gun shop" },
		categories = {
			sedans = "Coupes & sedans",
			suvs = "SUVs & pickups",
			sports = "Sports",
			classics = "Sports classics",
			muscle = "Muscle",
			offroad = "Off-road",
			motorcycles = "Motorcycles",
			vans = "Vans",
		},
		licences = { weapon = "weapons" },
		-- Why the core said no.
		reasons = {
			not_enough_money = "You can't afford that.",
			no_room = "Your pockets are full.",
			too_heavy = "That is too heavy for you to carry.",
			unknown_item = "They are out of that.",
			unknown_model = "They are out of that one.",
			invalid_amount = "That number isn't valid.",
			offline = "You are not connected any more.",
			timeout = "No answer. Check your money before trying again.",
			other = "That didn't work.",
		},
	},
	fr = {
		shop = "Magasin",
		shopPrompt = "Voir ce qui est en vente",
		dealership = "Concession",
		dealershipPrompt = "Voir les véhicules",
		purse = "Liquide {cash}, banque {bank}",
		each = "{price} pièce",
		count = "Combien",
		payWith = "Payer avec",
		cash = "Liquide",
		bank = "Banque",
		payCash = "Payer en liquide",
		payBank = "Payer par la banque",
		bought = "{count} x {item} pour {price}.",
		needsLicence = "Permis nécessaire : {licence}",
		closed = "Ce magasin n'a encore rien à vendre.",
		walkedAway = "Vous vous êtes éloigné.",
		sellBeside = "Proposer à la personne près de vous",
		nobodyBeside = "Aucun client près de vous.",
		listPrice = "Au prix affiché",
		listPlus = "Prix affiché et {percent} %",
		offerTo = "Une offre pour {name}",
		offerFrom = "{name} vous propose ce véhicule.",
		offered = "{name} a reçu votre offre.",
		offerArrived = "{name} vous propose le véhicule {label} pour {price}. Voyez au comptoir, ou tapez /{command}.",
		offerNo = "Non merci",
		offerSure = "Payer {price} pour le véhicule {label} ?",
		offerNone = "Personne ne vous propose rien.",
		offerPending = "{name} n'a pas encore répondu à une offre.",
		offerWait = "{name} vient de refuser. Laissez passer un moment.",
		helpOffer = "Voir ce qu'un vendeur de voitures vous propose",
		offerRefused = "Pas d'accord avec {name}.",
		offerOff = "L'offre ne tient plus.",
		offerPaid = "{name} a payé {price} pour le véhicule {label}.",
		soldOut = "Il n'y en a plus.",
		slowDown = "Un instant.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		shopReason = "{shop} : {count} x {item}",
		vehicleReason = "Véhicule : {label}",
		shareReason = "Vente : {label}",
		boughtHere = "Le véhicule {label} est à vous. Votre garage est {garage}. Vous pouvez aussi le garer dans un autre garage accessible.",
		boughtVehicle = "Le véhicule {label} est à vous. Il est rangé ici : {garage}.",
		noGarage = "Aucun garage où livrer pour l'instant. Prévenez l'équipe.",
		stock = { general = "Épicerie", hardware = "Quincaillerie", clinic = "Fournitures médicales", guns = "Armurerie" },
		categories = {
			sedans = "Coupés et berlines",
			suvs = "SUV et pick-up",
			sports = "Sportives",
			classics = "Sportives anciennes",
			muscle = "Grosses cylindrées",
			offroad = "Tout-terrain",
			motorcycles = "Motos",
			vans = "Fourgons",
		},
		licences = { weapon = "armes" },
		reasons = {
			not_enough_money = "Vous n'avez pas de quoi payer.",
			no_room = "Vos poches sont pleines.",
			too_heavy = "C'est trop lourd pour vous.",
			unknown_item = "Il n'y en a plus.",
			unknown_model = "Il n'y en a plus.",
			invalid_amount = "Ce nombre n'est pas valable.",
			offline = "Vous n'êtes plus connecté.",
			timeout = "Pas de réponse. Vérifiez votre argent avant de réessayer.",
			other = "Ça n'a pas marché.",
		},
	},
}
