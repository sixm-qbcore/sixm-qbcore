-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Server only: players' games never receive this file.
Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	command = "heist", -- starts one at the nearest place, the general shops included. false: only at "heist" places
	officers = { "law" }, -- job types that count as police
	entry = 5, -- metres from the place to start or to join
	reach = 2.5, -- metres from a till, a showcase, a strongbox to work on it
	-- On the map, like every place of the core: staff hide one with /place. false: none of a type.
	blips = { heist = "blip_cash_robbery", buyer = "blip_store_pawn" },
	pause = 1, -- seconds between two tries of one player
	-- Seconds someone must point a gun at the person who stands at such a place to start one there, as with the prompt or
	-- the command. false: no such start. This and the next need LeonidaMP after build 196 on the server and in the game.
	aim = 1.5,
	-- That person raises their hands when it starts and cowers once the police are called. false: they stand still, as
	-- they do in a game of build 196.
	reaction = true,

	-- Weapons that do it: item -> the hash of the weapon in hand, as in the core's config/weapons.luau.
	weapons = { pistol = "362c337e", rifle = "13a8dc79" },

	-- General shops (leonidamp_shops) that can be hit: their `stock` -> a score below. {} for none.
	counters = { general = "cornerstore" },

	incident = { seconds = 300, radius = 60 }, -- what the police get through leonidamp_incidents
}

-- officers: police on duty before it can start. hands: armed people it takes. rest: seconds before the same place
-- again. area: metres; leaving it ends it for you. callAfter: seconds until the police hear. lasts: seconds at most.
-- stages, in order: `follows` another one, `delay` seconds after that one is done. `ms` is by the server's clock.
-- takings are dirty money. goods are drawn once for each spot.
Config.scores = {
	cornerstore = {
		officers = 1, hands = 1, rest = 3000, area = 18, callAfter = 15, lasts = 480,
		stages = {
			{ what = "till", ms = 12000, takings = { 220, 520 } },
			{ what = "strongbox", ms = 40000, takings = { 550, 1100 } },
		},
	},
	pawnbroker = {
		officers = 1, hands = 1, rest = 4200, area = 18, callAfter = 12, lasts = 540,
		stages = {
			{ what = "till", ms = 12000, takings = { 180, 450 } },
			{ what = "showcase", ms = 9000, goods = { { name = "leonida_heirloom", count = { 1, 2 } } } },
			{ what = "strongbox", ms = 40000, takings = { 550, 1100 } },
		},
	},
	jeweller = {
		officers = 2, hands = 1, rest = 6000, area = 22, callAfter = 6, lasts = 540,
		stages = {
			{ what = "showcase", ms = 9000, goods = { { name = "leonida_gems", count = { 2, 5 } } } },
		},
	},
	bankbranch = {
		officers = 3, hands = 2, rest = 12000, area = 28, callAfter = 18, lasts = 1080,
		stages = {
			{ what = "till", ms = 12000, takings = { 350, 800 } },
			{ what = "strongroom", ms = 80000, delay = 45 },
			{ what = "trays", ms = 14000, follows = "strongroom", takings = { 2800, 5500 },
				goods = { { name = "leonida_ingot", count = { 0, 1 } } } },
		},
	},
}

Config.valuables = { leonida_heirloom = { weight = 90 }, leonida_gems = { weight = 40 }, leonida_ingot = { weight = 900 } }

-- What a "valuables_buyer" pays for one, in dirty money. Only what heists bring in: other goods have their own buyers. {} for no buyer.
Config.buyer = { leonida_gems = 150, leonida_ingot = 2200, leonida_heirloom = 220 }

Config.text = {
	en = {
		heist = "Heist",
		heistPrompt = "Start a heist",
		heistHelp = "A place a crew can hit. Its score: cornerstore, pawnbroker, jeweller or bankbranch",
		spot = "Heist point",
		spotHelp = "Where one stage happens: till, showcase, strongbox, strongroom or trays. With no points, every stage is at the heist itself",
		fieldScore = "cornerstore, pawnbroker, jeweller or bankbranch",
		fieldHeist = "name of the heist place this point is part of",
		fieldShop = "or the name of the shop it is part of",
		fieldStage = "till, showcase, strongbox, strongroom or trays",
		help = "Start a heist where you stand, or join your crew's",
		what = { till = "Clear out the till", showcase = "Empty the showcase", strongbox = "Get into the strongbox", strongroom = "Get into the strongroom", trays = "Load up the trays" },
		working = { till = "Clearing out the till", showcase = "Emptying the showcase", strongbox = "Getting into the strongbox", strongroom = "Getting into the strongroom", trays = "Loading up the trays" },
		names = { till = "the till", showcase = "the showcase", strongbox = "the strongbox", strongroom = "the strongroom", trays = "the trays" },
		started = "Heist under way: {place}. Stay close, walking off means you are out.",
		joined = "You joined the crew at {place}.",
		panel = "Still to do: {left}. Stay close",
		notReady = "Heists are still loading. Give it a moment.",
		notHere = "No heist can start at this spot.",
		missing = "The heist at {place} can't start: with /place, put down a heist_point with stage = {stage}.",
		notAble = "You have to be on your feet, with your hands free.",
		notArmed = "Draw a gun from your own pockets first: {guns}.",
		isPolice = "You are on duty for the other side.",
		cooldown = "This place was hit already. It will be worth it again in {minutes} min.",
		noPolice = "No heist now: at least {count} police must be on duty.",
		noCrew = "Too few of you. Bring {count} armed people.",
		busy = "One of the crew has that covered.",
		elsewhere = "Finish the heist you are in first.",
		notYet = "Start with {what}.",
		wait = "{seconds} s until it swings open.",
		stopped = "You let go of it.",
		opening = "The lock gives way in {seconds} s.",
		open = "The way in is clear.",
		taken = "In your pockets: {what}.",
		done = "That's taken care of.",
		held = "Your pockets are full. {what} waits for you until you make room.",
		heldFirst = "You still have to make room for {what}.",
		failed = "Something got in the way. Try once more.",
		left = "You are out of the heist.",
		over = "Heist finished: {place}.",
		alarm = "The police have been called.",
		alert = "Heist reported",
		alertText = "Heist reported at {place}.",
		reason = "Heist: {place}",
		buyer = "Valuables buyer",
		buyerPrompt = "Show your valuables",
		buyerHelp = "Pays dirty money for what heists bring in",
		buyerNothing = "Nothing on you is of interest here.",
		buyerOffer = "{money} for {what}. Deal?",
		buyerPaid = "The buyer hands you {money} in dirty money.",
		items = {
			leonida_heirloom = { "Unclaimed heirloom", "Somebody pledged this and never came back." },
			leonida_gems = { "Loose gems", "A pouch of cut stones without papers." },
			leonida_ingot = { "Stamped ingot", "Bullion with a branch's stamp still on it." },
		},
	},
	fr = {
		heist = "Coup",
		heistPrompt = "Lancer un coup",
		heistHelp = "Un lieu qu'une équipe peut viser. Son score : cornerstore, pawnbroker, jeweller ou bankbranch",
		spot = "Point d'un coup",
		spotHelp = "Où se passe une étape : till, showcase, strongbox, strongroom ou trays. Sans point, tout se passe au lieu du coup",
		fieldScore = "cornerstore, pawnbroker, jeweller ou bankbranch",
		fieldHeist = "nom du lieu du coup auquel ce point appartient",
		fieldShop = "ou le nom du magasin auquel il appartient",
		fieldStage = "till, showcase, strongbox, strongroom ou trays",
		help = "Lancer un coup là où vous êtes, ou rejoindre votre équipe",
		what = { till = "Prendre la recette", showcase = "Dégarnir le présentoir", strongbox = "Entrer dans le coffre-fort", strongroom = "Entrer dans la chambre forte", trays = "Charger les plateaux" },
		working = { till = "Vous prenez la recette", showcase = "Vous dégarnissez le présentoir", strongbox = "Vous entrez dans le coffre-fort", strongroom = "Vous entrez dans la chambre forte", trays = "Vous chargez les plateaux" },
		names = { till = "la recette", showcase = "le présentoir", strongbox = "le coffre-fort", strongroom = "la chambre forte", trays = "les plateaux" },
		started = "Coup en cours : {place}. Restez près, s'éloigner vous en exclut.",
		joined = "Vous avez rejoint l'équipe : {place}.",
		panel = "Reste à faire : {left}. Restez près",
		notReady = "Les coups se chargent encore. Un instant.",
		notHere = "Aucun coup ne peut commencer ici.",
		missing = "Le coup à {place} ne peut pas commencer : avec /place, posez un heist_point avec stage = {stage}.",
		notAble = "Il faut être debout, les mains libres.",
		notArmed = "Sortez d'abord une arme de vos poches : {guns}.",
		isPolice = "Vous êtes en service, dans l'autre camp.",
		cooldown = "Ce lieu a déjà été visé. Il vaudra de nouveau le coup dans {minutes} min.",
		noPolice = "Pas de coup maintenant : il faut au moins {count} policiers en service.",
		noCrew = "Vous êtes trop peu. Venez à {count}, armés.",
		busy = "Quelqu'un de l'équipe s'en charge.",
		elsewhere = "Finissez d'abord le coup en cours.",
		notYet = "Commencez par {what}.",
		wait = "Encore {seconds} s avant que ça s'ouvre.",
		stopped = "Vous avez lâché l'affaire.",
		opening = "La serrure cède dans {seconds} s.",
		open = "La voie est libre.",
		taken = "Dans vos poches : {what}.",
		done = "Voilà qui est réglé.",
		held = "Vos poches sont pleines. {what} vous attend jusqu'à ce que vous fassiez de la place.",
		heldFirst = "Il vous reste à faire de la place pour {what}.",
		failed = "Quelque chose a gêné. Essayez encore une fois.",
		left = "Vous ne faites plus partie du coup.",
		over = "Coup terminé : {place}.",
		alarm = "La police a été appelée.",
		alert = "Coup signalé",
		alertText = "Coup signalé : {place}.",
		reason = "Coup : {place}",
		buyer = "Acheteur d'objets de valeur",
		buyerPrompt = "Montrer vos objets de valeur",
		buyerHelp = "Paie en argent sale ce que rapportent les coups",
		buyerNothing = "Rien sur vous ne l'intéresse.",
		buyerOffer = "{money} pour {what}. D'accord ?",
		buyerPaid = "L'acheteur vous remet {money} en argent sale.",
		items = {
			leonida_heirloom = { "Bijou de famille", "Mis en gage, jamais repris." },
			leonida_gems = { "Pierres en vrac", "Une pochette de pierres taillées, sans papiers." },
			leonida_ingot = { "Lingot poinçonné", "De l'or qui porte encore le poinçon d'une agence." },
		},
	},
}
