-- Settings of leonidamp_mechanic. `restart leonidamp_mechanic` after a change. What there is to fit, and its price, is in lines.luau.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	jobs = "mechanic", -- type of the jobs (leonidamp_core/config/jobs.luau) that do this work
	bay = 12, -- metres around the workshop where a vehicle is in the bay
	distance = 25, -- metres from the workshop: further away, the mechanic or the client has left
	accounts = { "cash", "bank" }, -- how a client may pay, in the order shown
	wait = 90, -- seconds the client has to answer a quote
	ms = 8000, -- how long the mechanic works once the client has said yes

	-- What a repair costs. Each thing that is broken adds to it.
	repair = { base = 100, body = 900, window = 60, door = 120 }, -- body: for a body that is all gone

	labour = { min = 0, max = 2000, usual = 100, step = 50 }, -- what the mechanic asks for the work, on top

	-- Where the client's money goes. Parts and repairs have to be bought: `supplier` percent of their price leaves the
	-- server. Of what is left, labour included, `company` percent go to the company account, the rest to the mechanic.
	money = { supplier = 40, company = 50, account = "bank" },

	-- What a paid repair leaves the mechanic to take along, for the benches of leonidamp_craftbench: up to `body` pieces for a
	-- body that is all gone, less for less damage, and `door` for each broken door. nil: nothing.
	scrap = { item = "scrap", body = 3, door = 1 },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		empty = "No vehicle in the bay. Its driver has to stop here and stay at the wheel.",
		which = "Which vehicle?",
		busyCar = "Somebody is already working on it.",
		busyClient = "{name} is with another mechanic.",
		slowDown = "One moment.",
		asking = "You offer {name} to look at the vehicle.",
		offerTitle = "{name}, mechanic",
		offer = "offers to look at your vehicle. Nothing is paid before you have seen a total and said yes.",
		declined = "{name} doesn't want to.",
		accepted = "{name} looks at your vehicle. Stay close.",
		noPage = "Your game can't show the job sheet. Please update LeonidaMP.",
		papers = "Plate {plate}",
		noPapers = "No papers",

		old = "The game at the wheel can't change parts. LeonidaMP has to be updated.",
		noCar = "Nobody is at the wheel any more.",
		moving = "The vehicle has to stand still.",
		cant = "That can't be done on this vehicle now.",
		other = "Only {name} or you may sit at the wheel during the work.",
		needDriver = "{name} or you must be at the wheel to finish.",
		refusedPart = "This vehicle doesn't take it.",
		again = "Wait until the part is on.",
		nothing = "There is nothing to bill yet.",

		quoteTitle = "{name}: {price}",
		quoteHelp = "Paid once the work is done",
		line = "{part}: {what}",
		labour = "Labour",
		repair = "Repair",
		cash = "Pay in cash",
		bank = "Pay by bank",
		no = "{name} said no.",
		gone = "That quote isn't good any more.",
		agreed = "{name} agreed. Stay close, and leave the vehicle where it is.",
		working = "Working on the vehicle",
		stopped = "The work was stopped. Nobody was paid.",
		failed = "The work couldn't be finished. Nobody was paid.",
		cantPay = "{name} couldn't pay.",
		noMoney = "You couldn't pay. Nothing was taken.",
		unsure = "No answer about the payment. Check your money, and tell the staff if some is missing.",
		paid = "The work is done. You paid {price}.",
		repairBack = "The repair didn't work: you got {price} back.",
		earned = "{amount} for your work.",
		done = "Done, and paid: {price}.",
		scrap = "The broken parts are yours: {count} x {item}.",
		scrapLeft = "Your pockets are too full for the broken parts.",
		reason = "Workshop",
		backReason = "Workshop: money back",
		companyReason = "Work by {name}",

		overSelf = "You have left the workshop. The work is over.",
		overClientSelf = "You went too far from your vehicle: the work is over.",
		overMechanic = "The mechanic has gone. Your vehicle gets its own parts back.",
		overClient = "{name} has gone. The work is over.",
		overCar = "The vehicle has left the bay. The work is over.",
		overCarClient = "Your vehicle left the bay: it gets its own parts back.",
		overEnd = "The mechanic gives you your vehicle back as it was.",

		drawers = { repair = "Repairs", paint = "Paint", livery = "Liveries", wheels = "Wheels", body = "Body", materials = "Materials", lights = "Lights", inside = "Interior", power = "Engine" },
		parts = {
			main = "Main", mainFinish = "Finish", second = "Second", secondFinish = "Finish", third = "Third", thirdFinish = "Finish", roofColour = "Roof",
			wrap = "Wrap", livery = "Design", livery2 = "Stripes",
			rims = "Rims", rimSize = "Rim size", rimColour = "Rim colour", rimFinish = "Finish", rimColour2 = "Second colour", rimColour3 = "Third colour", tyres = "Tyres", sidewall = "Tyre lettering", calipers = "Calipers", caliperColour = "Caliper colour", discs = "Brake discs",
			bonnet = "Bonnet", bumperFront = "Front bumper", splitter = "Splitter", bullbar = "Bull bar", skidplate = "Skid plate", intakes = "Intakes", skirts = "Side skirts", mirrors = "Mirrors", roof = "Roof", bumperRear = "Rear bumper", diffuser = "Diffuser", exhaust = "Exhaust", spoiler = "Spoiler", truckbed = "Truck bed", towing = "Towing",
			ofBonnet = "Bonnet", ofBumperFront = "Front bumper", ofBumperRear = "Rear bumper", ofMirrors = "Mirrors", ofTrim = "Trim", ofSpoiler = "Spoiler", ofExhaust = "Exhaust tips",
			headlights = "Headlights", neonSide = "Side neons", neonFront = "Front neon", neonBack = "Rear neon", tint = "Windows", roofLights = "Roof lights", flames = "Exhaust flames",
			inside1 = "Main trim", inside2 = "Second trim", inside3 = "Third trim", inside4 = "Fourth trim", stitching = "Stitching", seats = "Seats", steering = "Steering wheel", shifter = "Gear knob", cage = "Roll cage",
			engine = "Engine", boost = "Turbo", airFilter = "Air filter",
		},
		full = { main = "Main paint", second = "Second paint", third = "Third paint", roofColour = "Roof colour" }, -- on the bill, where the category isn't there to help
		styles = { plain = "Standard", street = "Street", offroad = "Off-road", retro = "Retro", muscle = "Muscle", hotrod = "Hot rod", lowrider = "Lowrider", race = "Racing", highend = "Luxury", donk = "Donk", classic = "Classic", sports = "Sports", alloy = "Alloy", suv = "SUV", wire = "Wire", steel = "Steel", truck = "Truck", abstract = "Abstract", camo = "Camouflage", fade = "Fade", graphic = "Graphic", hunter = "Hunting camo", skin = "Animal", bars = "Light bars", spots = "Spotlights", gloss = "Gloss", matte = "Matte", met = "Metallic", chrome = "Chrome", flip = "Colour shift" },
		choices = { gloss = "Gloss", metallic = "Metallic", metallic_premium = "Deep metallic", pearl = "Pearl", satin_solid = "Satin", satin_metallic = "Satin metallic", matte_solid = "Matte", matte_metallic = "Matte metallic", metal_brushed = "Brushed metal", metal_chrome = "Chrome", glitter_small_flake = "Fine flakes", glitter_medium_flake = "Flakes", glitter_large_flake = "Large flakes", colorshift = "Colour shift", anodized = "Anodised", turbo_1 = "Turbo 1", turbo_2 = "Turbo 2", turbo_3 = "Turbo 3", supercharger_1 = "Supercharger 1", supercharger_2 = "Supercharger 2", supercharger_3 = "Supercharger 3" },
		hues = { black = "Black", white = "White", blue = "Blue", cyan = "Cyan", mint = "Mint", green = "Green", lime_green = "Lime", yellow = "Yellow", gold = "Gold", orange = "Orange", red = "Red", hotpink = "Hot pink", pink = "Pink", purple = "Purple", violet = "Violet", halogen = "Halogen", halogen_warm = "Warm halogen", halogen_white = "White halogen", led_white = "White LED", led_cool_white = "Cool white LED" },
		groups = { black = "Blacks", grey = "Greys", silver = "Silvers", white = "Whites", red = "Reds", orange = "Oranges", yellow = "Yellows", beige = "Beiges", brown = "Browns", pink = "Pinks", purple = "Purples", blue = "Blues", green = "Greens" },
		page = {
			title = "Job sheet", client = "Client: {name}", self = "You work for yourself", body = "Body", windows = "Windows broken", doors = "Doors broken",
			repairAll = "Repair everything", whole = "Nothing is broken", unread = "The state can't be read", own = "As it came", none = "None", option = "No. {n}", all = "All",
			noLooks = "The parts of this kind of vehicle can't be changed. It can be repaired.",
			wheel = "{name} is at the wheel and sees it live. You see it once nobody sits inside.", wheelYou = "The others see it once nobody sits inside.", wheelNone = "Nobody inside: everyone around sees it.",
			fitting = "Fitting...", labour = "Labour", total = "Total", send = "Show the quote", waiting = "{name} is reading the quote", withdraw = "Take it back",
			fold = "Fold the sheet", ["end"] = "Undo all", sure = "Undo everything?", turn = "Turn", zoom = "Zoom", change = "Choose", category = "Category", hintSend = "Quote", hintFold = "Fold", drag = "Drag", wheelKey = "Wheel",
		},
	},
	fr = {
		empty = "Aucun véhicule dans l'atelier. La personne qui conduit doit s'arrêter ici et rester au volant.",
		which = "Quel véhicule ?",
		busyCar = "Quelqu'un travaille déjà dessus.",
		busyClient = "{name} est avec un autre mécanicien.",
		slowDown = "Un instant.",
		asking = "Vous proposez à {name} de regarder son véhicule.",
		offerTitle = "{name}, mécanique",
		offer = "propose de regarder votre véhicule. Rien n'est payé avant que vous ayez vu un total et dit oui.",
		declined = "{name} ne veut pas.",
		accepted = "{name} s'occupe de votre véhicule. Restez à côté.",
		noPage = "Votre jeu ne peut pas afficher la fiche de travail. Mettez LeonidaMP à jour.",
		papers = "Plaque {plate}",
		noPapers = "Sans papiers",

		old = "Le jeu de la personne au volant ne sait pas changer les pièces. Il faut mettre LeonidaMP à jour.",
		noCar = "Il n'y a plus personne au volant.",
		moving = "Le véhicule doit rester à l'arrêt.",
		cant = "C'est impossible sur ce véhicule pour le moment.",
		other = "Pendant le travail, seuls {name} ou vous pouvez être au volant.",
		needDriver = "{name} ou vous devez être au volant pour finir.",
		refusedPart = "Ce véhicule ne la prend pas.",
		again = "Attendez que la pièce soit posée.",
		nothing = "Il n'y a encore rien à facturer.",

		quoteTitle = "{name} : {price}",
		quoteHelp = "À payer une fois le travail fait",
		line = "{part} : {what}",
		labour = "Main-d'œuvre",
		repair = "Réparation",
		cash = "Payer en liquide",
		bank = "Payer par la banque",
		no = "{name} a dit non.",
		gone = "Ce devis n'est plus valable.",
		agreed = "{name} est d'accord. Restez à côté, et laissez le véhicule où il est.",
		working = "Travail sur le véhicule",
		stopped = "Le travail a été arrêté. Personne n'a été payé.",
		failed = "Le travail n'a pas pu être fini. Personne n'a été payé.",
		cantPay = "{name} n'a pas pu payer.",
		noMoney = "Vous n'avez pas pu payer. Rien n'a été pris.",
		unsure = "Pas de réponse pour le paiement. Vérifiez votre argent, et prévenez l'équipe s'il en manque.",
		paid = "Le travail est fini. Vous avez payé {price}.",
		repairBack = "La réparation n'a pas marché : {price} vous ont été rendus.",
		earned = "{amount} pour votre travail.",
		done = "Fini, et payé : {price}.",
		scrap = "Les pièces cassées sont à vous : {count} x {item}.",
		scrapLeft = "Vos poches sont trop pleines pour les pièces cassées.",
		reason = "Atelier",
		backReason = "Atelier : remboursement",
		companyReason = "Travail de {name}",

		overSelf = "Vous avez quitté l'atelier. Le travail est terminé.",
		overClientSelf = "Vous êtes allé trop loin de votre véhicule : le travail est terminé.",
		overMechanic = "Plus de mécanicien à côté. Votre véhicule retrouve ses pièces.",
		overClient = "{name} n'est plus là. Le travail est terminé.",
		overCar = "Le véhicule a quitté l'atelier. Le travail est terminé.",
		overCarClient = "Votre véhicule a quitté l'atelier : il retrouve ses pièces.",
		overEnd = "Votre véhicule vous est rendu comme il était.",

		drawers = { repair = "Réparer", paint = "Peinture", livery = "Décors", wheels = "Roues", body = "Caisse", materials = "Matières", lights = "Lumières", inside = "Intérieur", power = "Moteur" },
		parts = {
			main = "Principale", mainFinish = "Finition", second = "Deuxième", secondFinish = "Finition", third = "Troisième", thirdFinish = "Finition", roofColour = "Toit",
			wrap = "Film", livery = "Décor", livery2 = "Bandes",
			rims = "Jantes", rimSize = "Taille des jantes", rimColour = "Couleur des jantes", rimFinish = "Finition", rimColour2 = "Deuxième couleur", rimColour3 = "Troisième couleur", tyres = "Pneus", sidewall = "Inscription des pneus", calipers = "Étriers", caliperColour = "Couleur des étriers", discs = "Disques de frein",
			bonnet = "Capot", bumperFront = "Pare-chocs avant", splitter = "Lame avant", bullbar = "Pare-buffle", skidplate = "Protection de carter", intakes = "Prises d'air", skirts = "Bas de caisse", mirrors = "Rétroviseurs", roof = "Toit", bumperRear = "Pare-chocs arrière", diffuser = "Diffuseur", exhaust = "Échappement", spoiler = "Aileron", truckbed = "Benne", towing = "Remorquage",
			ofBonnet = "Capot", ofBumperFront = "Pare-chocs avant", ofBumperRear = "Pare-chocs arrière", ofMirrors = "Rétroviseurs", ofTrim = "Garnitures", ofSpoiler = "Aileron", ofExhaust = "Sorties d'échappement",
			headlights = "Phares", neonSide = "Néons de côté", neonFront = "Néon avant", neonBack = "Néon arrière", tint = "Vitres", roofLights = "Feux de toit", flames = "Flammes d'échappement",
			inside1 = "Garniture principale", inside2 = "Deuxième garniture", inside3 = "Troisième garniture", inside4 = "Quatrième garniture", stitching = "Coutures", seats = "Sièges", steering = "Volant", shifter = "Pommeau", cage = "Arceau",
			engine = "Moteur", boost = "Turbo", airFilter = "Filtre à air",
		},
		full = { main = "Peinture principale", second = "Deuxième peinture", third = "Troisième peinture", roofColour = "Couleur du toit" },
		styles = { plain = "De série", street = "Rue", offroad = "Tout-terrain", retro = "Rétro", muscle = "Muscle", hotrod = "Hot rod", lowrider = "Lowrider", race = "Course", highend = "Luxe", donk = "Donk", classic = "Classique", sports = "Sport", alloy = "Alliage", suv = "SUV", wire = "Rayons", steel = "Acier", truck = "Camion", abstract = "Abstrait", camo = "Camouflage", fade = "Dégradé", graphic = "Graphique", hunter = "Chasse", skin = "Animal", bars = "Rampes", spots = "Projecteurs", gloss = "Brillant", matte = "Mat", met = "Métallisé", chrome = "Chrome", flip = "Changeant" },
		choices = { gloss = "Brillant", metallic = "Métallisé", metallic_premium = "Métallisé profond", pearl = "Nacré", satin_solid = "Satiné", satin_metallic = "Métallisé satiné", matte_solid = "Mat", matte_metallic = "Métallisé mat", metal_brushed = "Métal brossé", metal_chrome = "Chrome", glitter_small_flake = "Paillettes fines", glitter_medium_flake = "Paillettes", glitter_large_flake = "Grosses paillettes", colorshift = "Changeant", anodized = "Anodisé", turbo_1 = "Turbo 1", turbo_2 = "Turbo 2", turbo_3 = "Turbo 3", supercharger_1 = "Compresseur 1", supercharger_2 = "Compresseur 2", supercharger_3 = "Compresseur 3" },
		hues = { black = "Noir", white = "Blanc", blue = "Bleu", cyan = "Cyan", mint = "Menthe", green = "Vert", lime_green = "Citron vert", yellow = "Jaune", gold = "Or", orange = "Orange", red = "Rouge", hotpink = "Rose vif", pink = "Rose", purple = "Violet", violet = "Indigo", halogen = "Halogène", halogen_warm = "Halogène chaud", halogen_white = "Halogène blanc", led_white = "LED blanche", led_cool_white = "LED blanc froid" },
		groups = { black = "Noirs", grey = "Gris", silver = "Argents", white = "Blancs", red = "Rouges", orange = "Oranges", yellow = "Jaunes", beige = "Beiges", brown = "Bruns", pink = "Roses", purple = "Violets", blue = "Bleus", green = "Verts" },
		page = {
			title = "Fiche de travail", client = "Client : {name}", self = "Vous travaillez pour vous", body = "Carrosserie", windows = "Vitres cassées", doors = "Portes abîmées",
			repairAll = "Tout réparer", whole = "Rien n'est cassé", unread = "L'état ne peut pas être lu", own = "D'origine", none = "Aucun", option = "N° {n}", all = "Tout",
			noLooks = "Les pièces de ce genre de véhicule ne se changent pas. Il peut être réparé.",
			wheel = "{name} est au volant et voit le résultat en direct. Vous le voyez quand il n'y a personne à bord.", wheelYou = "Les autres voient le résultat quand il n'y a personne à bord.", wheelNone = "Personne à bord : tout le monde autour voit le résultat.",
			fitting = "Pose en cours...", labour = "Main-d'œuvre", total = "Total", send = "Montrer le devis", waiting = "{name} lit le devis", withdraw = "Reprendre le devis",
			fold = "Replier la fiche", ["end"] = "Tout défaire", sure = "Tout défaire ?", turn = "Tourner", zoom = "Zoom", change = "Choisir", category = "Catégorie", hintSend = "Devis", hintFold = "Replier", drag = "Glisser", wheelKey = "Molette",
		},
	},
}
