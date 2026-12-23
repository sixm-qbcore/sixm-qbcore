-- Settings of leonidamp_greenhouse. `restart leonidamp_greenhouse` after a change. Everything here is invented: no plant, thing or
-- recipe stands for a real one. Objects already in the world stay and follow the new numbers.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text (text.luau): "en", "fr"

	-- How fast the server's clock counts for plants and stations. 1 is real time. Only tests need another number.
	clock = 1,

	useDistance = 2, -- metres from an object to use it
	actionDelay = 1, -- seconds between two actions of one player
	placeAhead = 0.7, -- metres in front of the player where an object is put
	groundBelow = 0.92, -- metres from a player's measured position (the waist) to the ground
	view = 30, -- metres: a player's game only hears of objects this near
	shown = 24, -- at most this many of them, the nearest
	settle = 15, -- seconds before an exchange without an answer is looked up by its receipt

	-- Limits. The platform mixes up two objects of one model nearer than 2 m, so gap stays at 2 or more.
	quota = { plant = 6, station = 2 },
	crowd = { radius = 25, limit = 15 }, -- plants within so many metres of a new one, whoever owns them
	worldLimit = 400, -- plants and stations on the whole server
	gap = 2.2,
	blocked = {}, -- where nothing can be put down: { { x = 0, y = 0, z = 0, radius = 50 } }
	-- Inside the homes of leonidamp_residence. false: nowhere, as somebody else lives there later. true: whoever may enter.
	homes = false,

	-- Whether others may harvest a ripe plant or empty a finished station. The owner is told.
	openHarvest = true,
	-- What is cleared away by itself, so that it doesn't fill worldLimit. 0 turns a line off.
	clearHours = 6, -- a withered plant, so many hours later
	deletedHours = 24, -- everything of a deleted character, once they have been away so long
	-- Everything of a character who hasn't played for so many days, also what is in their stations. Only time while this
	-- server runs counts, and playing for a moment starts it again.
	abandonedDays = 30,
	sweep = 30, -- seconds between two looks for these

	-- On duty, these types of job (config/jobs.luau of the core) seize plants and stations. What was in them is gone.
	-- They get one `evidence`, an item of the core, with what it was and its number in it. false: nothing.
	lawmen = { types = { "law" }, grade = 0, evidence = "evidencebag" },

	-- The chance in percent that someone reports it to the police, through leonidamp_incidents where that runs.
	alert = { plant = 0, harvest = 10, craft = 5, sell = 15 },

	-- On the map: icons of the core's list. /place set blip none takes a single place off it.
	icons = { peddler = "blip_ambient_store_kiosk", collector = "blip_ambient_store_offer" },

	payInto = "dirty", -- where the money of a sale goes: "dirty", "cash" or "bank"

	-- Milliseconds of the bar for each action.
	bars = { plant = 4000, tend = 3000, harvest = 5000, clear = 3000, place = 4000, start = 3000, collect = 3000, seize = 6000 },

	-- The object in the world. props = false: ground marks only. The platform tells every game on the server about a prop,
	-- so one is only placed while somebody is within propDistance.
	props = true,
	propDistance = 50,
	marks = true, -- a coloured mark on the ground: blue grows, green is ready, red is withered
}

-- How good something is: the last line whose `at` its quality (0 to 100) reaches. `value`: percent of the price.
-- Each grade of a product is an item of its own, for example glow_fern_2.
Config.grades = {
	{ name = "faded", at = 0, value = 60 },
	{ name = "clear", at = 55, value = 100 },
	{ name = "radiant", at = 95, value = 150 },
}

-- Items that come in grades, and those that don't. weight in grams.
Config.products = {
	glow_fern = { weight = 40 },
	glow_moss = { weight = 30 },
	glow_prism = { weight = 60 },
	glow_echo = { weight = 60 },
}
Config.items = {
	glow_fern_spore = { weight = 10 },
	glow_moss_spore = { weight = 10 },
	glow_dust = { weight = 20 },
	glow_press = { weight = 6000 },
	glow_loom = { weight = 6000 },
}

-- What grows. minutes: from spore to ripe. wither: minutes it then waits, 0 for ever. looks: how many looks it has while it
-- grows. windows: its growing time in equal parts, and tending it once in each brings the quality from `base` to 100.
-- crop: how many, from the worst quality to the best. model: 16 hex digits, one for all looks or a list, the first to the ripe one.
Config.species = {
	fern = {
		spore = "glow_fern_spore", makes = "glow_fern",
		minutes = 60, wither = 720, looks = 3, windows = 4, base = 20, crop = { 3, 8 },
		model = "78dfdc93e45edef1", -- a clay pot
	},
	moss = {
		spore = "glow_moss_spore", makes = "glow_moss",
		minutes = 25, wither = 360, looks = 3, windows = 2, base = 30, crop = { 2, 5 },
		model = "78dfdc93e45edef1",
	},
}

-- Stations: the item one puts down, and the blends it makes.
Config.benches = {
	press = { item = "glow_press", blends = { "prism" }, model = "40764742e8a06839" }, -- a metal workbench
	loom = { item = "glow_loom", blends = { "echo" }, model = "2466f99dc4a79874" }, -- a wooden workbench
}

-- uses: products (the best grades first) and plain items, for one run. The grade that comes out is the average of the
-- products that went in, rounded down. most: runs at once. minutes: for all of them together.
Config.blends = {
	prism = { uses = { { "glow_fern", 2 }, { "glow_dust", 1 } }, makes = "glow_prism", count = 1, minutes = 8, most = 10 },
	echo = { uses = { { "glow_moss", 2 }, { "glow_prism", 1 } }, makes = "glow_echo", count = 2, minutes = 12, most = 10 },
}

-- Who sells and who buys, by the `stock` of the place (/place set stock). "main" when a place has none.
Config.peddlers = {
	main = {
		account = "cash",
		prices = { glow_fern_spore = 40, glow_moss_spore = 25, glow_dust = 15, glow_press = 2500, glow_loom = 2500 },
	},
}
-- For the grade with value = 100. A sale is worked out for everything in it and rounded down once at the end.
Config.collectors = {
	main = { prices = { glow_fern = 45, glow_moss = 32, glow_prism = 165, glow_echo = 175 } },
}
