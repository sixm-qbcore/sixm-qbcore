-- Settings of leonidamp_craftbench. `restart leonidamp_craftbench` after a change. Texts are in text.luau.
-- Benches are put on the map in the game: /place add craftbench <name>, then `bench` says which kind it is.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text (text.luau): "en", "fr"
	reach = 2, -- metres from a bench to work there, unless the place has a radius of its own
	queue = 6, -- pieces one person may have waiting at a bench, the one in hand included
	room = 2, -- people who can work at one bench at a time. 0: no limit
	shelf = 12, -- finished pieces that wait for one person when their pockets are full. Then the work stops
	settle = 2, -- seconds between two looks at a piece the core gave no answer about

	-- Recipes that other resources add with addRecipe.
	added = { most = 60, perHour = 10 }, -- how many in all, and pieces an hour for those that name no limit of their own

	-- Things in hand that a recipe may make although the core counts them as weapons (names of config/weapons.luau of the
	-- core). Everything else there, and all rounds of leonidamp_arsenal, are refused: no bench makes a weapon.
	harmless = { "fishing-rod", "flashlight", "binoculars" },
}

-- Things made at a bench that can be put up in a home (leonidamp_residence takes the item and gives it back; never money).
-- The bird house is not among them: no model of the game is known to be one.
Config.atHome = { "craft_lantern" }

-- The kinds of bench, by the `bench` of the place. "workshop" when a place has none.
-- jobs: {name = lowest grade}, only for these jobs. duty: and only while on duty.
-- requires: a right of [discord.permissions] in server.toml, such as "vip.bench". A piece that isn't finished when they
-- lose it costs nothing; finished ones stay theirs.
Config.benches = {
	hands = {}, -- what is made anywhere, in the Crafting tab of the pockets. No place needs this kind
	workshop = {},
	sewing = {},
	kitchen = {},
	garage = { jobs = { mechanic = 0 }, duty = true },
	infirmary = { jobs = { ambulance = 0 }, duty = true },
}

-- The groups of the list, in this order. Their names are in text.luau.
Config.categories = { "tools", "textiles", "food", "home", "repairs", "salvage" }

-- What this resource brings. weight in grams. stack = false: a tool, which wears. use: as in config/items.luau of the core.
Config.items = {
	-- Materials. The hardware stores of leonidamp_shops sell them, and scrap.
	craft_timber = { weight = 900 },
	craft_cloth = { weight = 150 },
	craft_fixings = { weight = 100 },
	craft_wiring = { weight = 120 },
	-- Tools
	craft_toolset = { weight = 2200, stack = false },
	craft_sewingkit = { weight = 150, stack = false },
	craft_pan = { weight = 900, stack = false },
	-- What only a bench makes
	craft_fishroll = { weight = 350, use = { anim = "sandwich", hunger = 45 } },
	craft_seasalad = { weight = 300, use = { hunger = 25, thirst = 5 } },
	craft_orangeade = { weight = 400, use = { anim = "drink", thirst = 40, hunger = 5 } },
	craft_lantern = { weight = 700 },
	craft_birdhouse = { weight = 1500 },
}

-- What can be made. The materials are taken when a piece is finished, never before.
--   id        its own name, never changed later: limits are kept under it
--   bench     the kind of bench, or a list of kinds
--   category  one of Config.categories
--   makes     the item, and count: how many of it one piece gives
--   mends     instead of makes: a worn item, and by: the percent it gets back. The most worn one is taken
--   seconds   for one piece
--   needs     {item = count} for one piece
--   tool      an item one must have. wear: the percent of it one piece costs. At nothing left it breaks
--   perHour   pieces one character can make in an hour. 0 or nil: no limit
--   requires  a right of [discord.permissions] in server.toml that one needs to make it
-- A recipe with an item that no resource has registered isn't shown: ironbar and pickaxe are leonidamp_farm's, oldboot and
-- seaweed leonidamp_fishing's, lm_daypack leonidamp_backpacks'.
-- After a change of prices or recipes run packaging/tests/leonidamp_simulation/resources/craftbench_economy.test.mjs.
Config.recipes = {
	{ id = "repairkit", bench = "workshop", category = "tools", makes = "repairkit", seconds = 60, perHour = 4,
		needs = { scrap = 5, craft_fixings = 4, craft_cloth = 2, craft_wiring = 2 }, tool = { item = "craft_toolset", wear = 5 } },
	{ id = "fishingrod", bench = "workshop", category = "tools", makes = "fishingrod", seconds = 45, perHour = 4,
		needs = { craft_timber = 2, rope = 1, craft_fixings = 1 }, tool = { item = "craft_toolset", wear = 3 } },
	{ id = "pickaxe", bench = "workshop", category = "tools", makes = "pickaxe", seconds = 45, perHour = 4,
		needs = { scrap = 1, craft_timber = 2 }, tool = { item = "craft_toolset", wear = 3 } },
	{ id = "lantern", bench = "workshop", category = "home", makes = "craft_lantern", seconds = 40, perHour = 6,
		needs = { scrap = 1, craft_wiring = 2, craft_cloth = 1 }, tool = { item = "craft_toolset", wear = 3 } },
	{ id = "birdhouse", bench = "workshop", category = "home", makes = "craft_birdhouse", seconds = 35, perHour = 6,
		needs = { craft_timber = 3, craft_fixings = 2 }, tool = { item = "craft_toolset", wear = 2 } },

	{ id = "bandage_hand", bench = "hands", category = "textiles", makes = "bandage", seconds = 25, perHour = 6, needs = { craft_cloth = 2 } },
	{ id = "bandage", bench = { "sewing", "infirmary" }, category = "textiles", makes = "bandage", count = 2, seconds = 20, perHour = 10,
		needs = { craft_cloth = 3 }, tool = { item = "craft_sewingkit", wear = 2 } },
	{ id = "rope", bench = "sewing", category = "textiles", makes = "rope", seconds = 25, perHour = 6,
		needs = { craft_cloth = 3 }, tool = { item = "craft_sewingkit", wear = 2 } },
	{ id = "daypack", bench = "sewing", category = "textiles", makes = "lm_daypack", seconds = 60, perHour = 2,
		needs = { craft_cloth = 9, rope = 1, craft_fixings = 2 }, tool = { item = "craft_sewingkit", wear = 6 } },

	{ id = "fishroll", bench = "kitchen", category = "food", makes = "craft_fishroll", count = 2, seconds = 20,
		needs = { fish = 1, bread = 2 }, tool = { item = "craft_pan", wear = 1 } },
	{ id = "seasalad", bench = { "kitchen", "hands" }, category = "food", makes = "craft_seasalad", count = 2, seconds = 12,
		needs = { seaweed = 3, orange = 1 } },
	{ id = "orangeade", bench = "kitchen", category = "food", makes = "craft_orangeade", count = 2, seconds = 12,
		needs = { orange = 4, water = 1 } },

	-- For mechanics at work: a kit for less, as they have the bench for it.
	{ id = "repairkit_garage", bench = "garage", category = "tools", makes = "repairkit", seconds = 40, perHour = 6,
		needs = { scrap = 4, craft_fixings = 4, craft_wiring = 2, craft_cloth = 1 }, tool = { item = "craft_toolset", wear = 4 } },

	{ id = "mend_toolset", bench = { "workshop", "garage" }, category = "repairs", mends = "craft_toolset", by = 50, seconds = 30,
		needs = { scrap = 1, craft_fixings = 2 } },
	{ id = "mend_sewingkit", bench = { "workshop", "sewing", "hands" }, category = "repairs", mends = "craft_sewingkit", by = 50, seconds = 20,
		needs = { craft_fixings = 2 } },
	{ id = "mend_pan", bench = "workshop", category = "repairs", mends = "craft_pan", by = 50, seconds = 20,
		needs = { scrap = 1 }, tool = { item = "craft_toolset", wear = 1 } },
	{ id = "mend_pickaxe", bench = "workshop", category = "repairs", mends = "pickaxe", by = 50, seconds = 25,
		needs = { scrap = 1 }, tool = { item = "craft_toolset", wear = 1 } },

	{ id = "cut_boot", bench = { "sewing", "hands" }, category = "salvage", makes = "craft_cloth", seconds = 10, needs = { oldboot = 1 } },
	{ id = "cut_ironbar", bench = { "workshop", "garage" }, category = "salvage", makes = "scrap", count = 2, seconds = 15,
		needs = { ironbar = 1 }, tool = { item = "craft_toolset", wear = 1 } },
	{ id = "draw_copper", bench = { "workshop", "garage" }, category = "salvage", makes = "craft_wiring", count = 4, seconds = 20,
		needs = { copperbar = 1 }, tool = { item = "craft_toolset", wear = 1 } },
}
