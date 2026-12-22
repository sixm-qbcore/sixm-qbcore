-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Settings of leonidamp_carstorage. `restart leonidamp_carstorage` after a change. Weights are in grams.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	commands = { rear = "trunk", cabin = "glovebox" }, -- what one types

	reach = 4.5, -- metres from the middle of the vehicle to whoever opens its trunk
	leave = 6, -- metres from it at which an open trunk shuts
	behind = 0.8, -- metres one has to stand behind its middle. Only checked while the server knows which way it faces

	keyHolders = true, -- a key of leonidamp_keys (lent, or an ignition forced for this outing) opens it as well
	police = { "law" }, -- types of jobs that open any vehicle while on duty, to search it. {}: none
	staff = "admin.carstorage", -- staff with this permission open any vehicle. Admins have "admin.*". "": nobody

	-- Vehicles without papers (service vehicles, those of /car): storage that lasts as long as the vehicle does.
	-- What is still inside when it goes is lost. false: they have none.
	temporary = true,

	-- The boot opens in the game while somebody looks into it, and shuts after.
	boot = true,

	-- passenger = true lets anyone inside use it, given they have access. The server can only tell the driver
	-- from the rest, not the front seat from the back.
	cabin = { slots = 5, maxWeight = 4000, passenger = false },

	default = "car", -- the size of a vehicle that no list of Config.fleet names
}

-- The size of each class. false: neither trunk nor glovebox. In a class or a model, `cabin = false` is a trunk
-- only, `cabin = { slots = , maxWeight = }` a size of its own.
Config.room = {
	none = false,
	cycle = false,
	motorbike = { slots = 4, maxWeight = 8000, cabin = false },
	sportscar = { slots = 10, maxWeight = 25000 },
	car = { slots = 20, maxWeight = 50000 },
	offroad = { slots = 30, maxWeight = 100000 },
	van = { slots = 50, maxWeight = 250000 },
	boat = { slots = 10, maxWeight = 40000, cabin = false },
}

-- Which vehicles are of which kind: names of leonidamp_core/config/vehicles.luau, or a model's hash in hex.
Config.fleet = {
	none = {
		"buzzard", "maverick", "seasparrow", "supervolito", "swift", "volatus", "polmav", "cargobob", "valkyrie", "policebuzzard",
		"216cstreamer", "dodo", "duster", "duster2", "dzy200", "dzy80", "jet", "jet2", "mallard", "mammatus", "nimbus",
		"shamal", "lazer", "airtug", "bulldozer", "crane", "digger", "forklift", "telehandler", "tractor2", "golfcarthotrod",
		"baletrailer", "graintrailer", "muckspreader", "sprayer", "spreader", "furrowtc2350", "wheelchair", "mobilityscooter",
		"kayak", "inflatableflamingo", "inflatabletowring", "rhino", "apc", "policeapc",
	},
	cycle = { "bmx", "cruiser", "scorcher", "tribike", "eboost", "pulsebike", "lombike" },
	motorbike = {
		"alvinov1", "aphid", "avarus", "carbonrs", "cliffhanger", "crusher", "double", "enduro", "erode", "esskey", "fcr",
		"lectro", "manchez", "nightblade2", "nimbe", "ragno", "sanchez", "sfb1000", "sovereign107", "zombieb",
		"blazer4", "verus",
	},
	sportscar = {
		"coquettewrapped", "emerus", "furia", "tempesta", "tempestablack", "tempestawrapped", "thrax", "vitello", "zorrusso",
		"banshee", "carbonizzare", "comet7", "cometretro", "coquette", "coquette4", "elegy", "growler", "italirsx", "jugular",
		"neon", "cheetah2", "coquette2", "infernus2", "mambagt", "policecoquette", "valianttempestapolice",
	},
	offroad = {
		"aleutian", "allander", "astron", "baller2", "baller8", "bison", "bison1800", "bison3800", "bison900", "bobcatxl",
		"caracara4x4", "cavalcade3", "contender", "crawler", "declasse500", "dorado", "dubsta", "ganado", "granger",
		"granger3600lx", "gresleyxt", "hellion", "kamacho", "landstalker2", "montagne", "montagnepu", "montagnexl", "picador",
		"rancher", "rebel", "reblagts", "reclaimer", "reclaimerclassic", "riata", "riataclassic", "sandking4dr", "sandkingxt",
		"toros", "walton", "xls", "yosemite", "yosemite1500", "bandito", "bfinjection4", "bison4", "blast", "dominatorbuggy",
		"marshall", "mesa", "outlaw", "swamp", "wastelander", "patriot3", "ridgway", "militarypatriot", "policebison1800",
		"policeblast", "policegranger", "policelandstalker", "policemontagne", "coastguardgranger3600lx",
	},
	van = {
		"ambulance", "ambulance2", "brigade", "crake", "firetruk2", "gruppesechsstockade", "riot", "stockade", "policebrigade",
		"policeriot", "benson", "biff", "caddy", "caddy2", "dump", "guardiantx2", "hauler", "iota", "mb210", "mule", "packer",
		"phantom3", "ripley", "rubble", "tiptruck", "towtruck", "airbus", "boxville", "burrito", "bus2", "bus2dmg",
		"bus2frag", "coach", "journey", "minivan", "moocher", "rentalbus", "rumpo", "shifter", "shuttle", "speedo", "spritz",
		"taco", "trotter", "vivanite", "voyager", "youga2", "yougaxl", "taximinivan",
	},
	boat = {
		"airgator", "azure", "blade500", "bombora", "calder", "clarion", "cretacean", "dibnah", "dinghy", "flatdeck",
		"fortune", "hemming", "lurepredator", "marquis", "nepa", "pontoon", "rhode", "seacab", "seaenchantress", "seashark",
		"sedna", "shasa", "skivvy", "speeder700gt", "squalo", "tao", "torlan", "yakuruna", "coastguard",
		"policelurepredatorboat",
	},
}

-- One model's own size, before its class: a name or a hash as above. false: none.
Config.byModel = {
	-- stanier = { slots = 25, maxWeight = 70000 },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpRear = "Look into the trunk you are standing at",
		helpCabin = "Look into the glovebox in front of you",
		rear = "Trunk • {label}",
		cabin = "Glovebox • {label}",
		plain = "Unregistered vehicle",
		noVehicle = "No vehicle within arm's reach.",
		notBehind = "You need to stand at the rear end.",
		inVehicle = "Step out first.",
		notInVehicle = "You have to be in a vehicle for that.",
		frontSeat = "You can't reach it from your seat.",
		noRear = "Nothing to load on this one.",
		noCabin = "There's no glovebox in here.",
		unknown = "Nobody knows this vehicle yet. Take a seat in it for a moment, then come back.",
		locked = "Locked. You need the owner's key.",
		unable = "Not in your state.",
		failed = "The lid is stuck. Try once more.",
		slowDown = "Easy, one at a time.",
		shut = "Closed",
	},
	fr = {
		helpRear = "Regarder dans le coffre devant vous",
		helpCabin = "Regarder dans la boîte à gants devant vous",
		rear = "Coffre • {label}",
		cabin = "Boîte à gants • {label}",
		plain = "Véhicule non immatriculé",
		noVehicle = "Aucun véhicule à portée de main.",
		notBehind = "Placez-vous à l'arrière.",
		inVehicle = "Descendez d'abord.",
		notInVehicle = "Il faut être dans un véhicule pour ça.",
		frontSeat = "Vous ne l'atteignez pas depuis votre siège.",
		noRear = "Rien à charger sur celui-ci.",
		noCabin = "Pas de boîte à gants ici.",
		unknown = "Personne ne connaît encore ce véhicule. Installez-vous dedans un moment, puis revenez.",
		locked = "Verrouillé. Il faut la clé du propriétaire.",
		unable = "Pas dans votre état.",
		failed = "Ça coince. Essayez encore une fois.",
		slowDown = "Doucement, une chose à la fois.",
		shut = "Fermé",
	},
}
