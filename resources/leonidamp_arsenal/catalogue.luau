-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Every firearm of the game and what goes in it. Labels and weights are yours to change; take a
-- line away and that one is no item of this server.
--
-- A firearm: { item, label, the game's number for it, weight in grams }, and optionally
--   rounds = "smallbore"  other rounds than the rest of its group
--   platform = "name"     its name in the platform's weapons.txt and the core's config/weapons.luau, if not the item's
-- Nothing here says which ones work: that is found out while the server runs (see README.md).
-- An item the core or another resource already has ("pistol", "rifle") stays as it is there.

Config.firearms = {
	sidearms = {
		label = "Handgun", rounds = "sidearm",
		{ "pistol", "Service handgun", "362c337e", 1000 },
		{ "sidearm_mangrove", "Mangrove handgun", "b46f4efe", 1050 },
		{ "sidearm_seagrape", "Seagrape light handgun", "5875b5dc", 880 },
		{ "sidearm_squall", "Squall rapid handgun", "58a6daa2", 950 },
		{ "sidearm_boardwalk", "Boardwalk vintage handgun", "63701876", 1100 },
		{ "sidearm_lagoon", "Lagoon handgun", "9fcad864", 900 },
		{ "sidearm_minnow", "Minnow pocket handgun", "a0f6d6a7", 650 },
		{ "sidearm_thunderhead", "Thunderhead heavy handgun", "29eb8ae0", 2000 },
	},
	wheelguns = {
		label = "Wheelgun", rounds = "wheelgun",
		{ "wheelgun_cypress", "Cypress wheelgun", "b0942fb7", 800 },
		{ "wheelgun_sandbar", "Sandbar short wheelgun", "40c2bfb8", 600 },
		{ "wheelgun_sundown", "Sundown wheelgun", "63900e61", 1300 },
		{ "wheelgun_driftwood", "Driftwood long wheelgun", "796a1f2a", 1400 },
		{ "wheelgun_breakwater", "Breakwater heavy wheelgun", "a96d4140", 1600 },
	},
	compacts = {
		label = "Compact automatic", rounds = "compact",
		{ "compact_riptide", "Riptide compact automatic", "241c85a2", 2700 },
		{ "compact_snook", "Snook compact automatic", "817f229b", 1900 },
		{ "compact_causeway", "Causeway compact automatic", "9b877501", 2900 },
		{ "compact_jetty", "Jetty short automatic", "edda1bf8", 2200 },
		{ "compact_undertow", "Undertow compact automatic", "42a2194a", 2500 },
		{ "compact_tarpon", "Tarpon compact automatic", "3b209582", 2800 },
		{ "compact_saltmarsh", "Saltmarsh compact automatic", "5ea6e528", 3100 },
		{ "compact_wahoo", "Wahoo compact automatic", "78f78bad", 2600 },
	},
	carbines = {
		label = "Automatic carbine", rounds = "carbine",
		{ "carbine_sawgrass", "Sawgrass carbine", "5dd5e66d", 3900 },
		{ "carbine_egret", "Egret carbine", "01b42dd9", 3100 },
		{ "carbine_bayfront", "Bayfront carbine", "298d4e30", 3200 },
		{ "carbine_monsoon", "Monsoon carbine", "1cdd313e", 3600 },
		{ "carbine_levee", "Levee heavy carbine", "d20c3144", 4300 },
		{ "carbine_ibis", "Ibis carbine", "b371b958", 3700 },
	},
	marksman = {
		label = "Marksman gun", rounds = "marksman",
		{ "marksman_marshhare", "Marsh Hare small-game gun", "5694b416", 2400, rounds = "smallbore" },
		{ "marksman_hammock", "Hammock marksman gun", "77080f3e", 4100 },
		{ "marksman_pelican", "Pelican marksman gun", "e685e32f", 3300 },
		{ "marksman_tidewater", "Tidewater marksman gun", "acbf3e81", 4500 },
		{ "marksman_highwater", "High Water scoped marksman gun", "cf339c0d", 4900 },
	},
	scatterguns = {
		label = "Scattergun", rounds = "shell",
		{ "scatter_gator", "Gator scattergun", "f238661c", 3300 },
		{ "scatter_mullet", "Mullet scattergun", "73c0e6bd", 2500 },
		{ "scatter_canal", "Canal scattergun", "6ee185ac", 3200 },
		{ "scatter_conch", "Conch short scattergun", "dd26fa33", 2100 },
		{ "scatter_airboat", "Airboat scattergun", "3a7f4de1", 3000 },
		{ "scatter_castaway", "Castaway cut-down scattergun", "f6a49c8c", 1900 },
		{ "scatter_grouper", "Grouper scattergun", "2e40179c", 3600 },
		{ "scatter_coral", "Coral scattergun", "218cbd7d", 3000 },
		{ "scatter_stormwall", "Stormwall scattergun", "a4c51aae", 3700 },
		{ "scatter_manatee", "Manatee heavy scattergun", "8a47693c", 4600 },
		{ "scatter_surge", "Surge automatic scattergun", "62315124", 4200 },
	},
	longrange = {
		label = "Long-range gun", rounds = "longrange",
		{ "rifle", "Scoped long gun", "13a8dc79", 3800 },
		{ "longrange_horizon", "Horizon long-range gun", "3db03763", 5200 },
		{ "longrange_lighthouse", "Lighthouse long-range gun", "c4e9d4ed", 5600 },
		{ "longrange_moonrise", "Moonrise long-range gun", "2f824957", 6100 },
		{ "longrange_leviathan", "Leviathan anti-material gun", "f6f083a9", 12500 },
	},
	support = {
		label = "Support automatic", rounds = "belt",
		{ "support_cyclone", "Cyclone support automatic", "d1882243", 7800 },
		{ "support_landfall", "Landfall support automatic", "f2fb85f4", 10500 },
	},
	launchers = {
		label = "Launcher",
		{ "launch_cannonball", "Cannonball single launcher", "9a605b86", 3400, rounds = "shellburst" },
		{ "launch_drumbeat", "Drumbeat drum launcher", "7115d13a", 5300, rounds = "shellburst" },
		{ "launch_waterspout", "Waterspout shoulder launcher", "1fef3cbd", 7000, rounds = "missile" },
		{ "launch_reef", "Reef dive launcher", "9c7767fe", 2600, rounds = "harpoon" },
	},
	shockers = {
		label = "Shock device",
		{ "shock_jellyfish", "Jellyfish shock device", "f591e1d5", 400 },
	},
}

-- One item is one round, weight in grams. The game counts rounds by kind: all handguns share theirs.
-- max: the most of a kind a character has in their firearms. The game may take fewer.
Config.rounds = {
	sidearm = { item = "rounds_sidearm", label = "Handgun cartridges", weight = 12, max = 250 },
	wheelgun = { item = "rounds_wheelgun", label = "Wheelgun cartridges", weight = 16, max = 150 },
	compact = { item = "rounds_compact", label = "Compact automatic cartridges", weight = 12, max = 500 },
	carbine = { item = "rounds_carbine", label = "Carbine cartridges", weight = 16, max = 500 },
	marksman = { item = "rounds_marksman", label = "Marksman cartridges", weight = 24, max = 250 },
	smallbore = { item = "rounds_smallbore", label = "Small-bore cartridges", weight = 4, max = 300 },
	shell = { item = "rounds_shell", label = "Scattergun shells", weight = 45, max = 100 },
	longrange = { item = "rounds_longrange", label = "Long-range cartridges", weight = 40, max = 80 },
	belt = { item = "rounds_belt", label = "Belt cartridges", weight = 26, max = 600 },
	shellburst = { item = "rounds_shellburst", label = "Launcher charges", weight = 230, max = 20 },
	missile = { item = "rounds_missile", label = "Shoulder launcher missiles", weight = 2200, max = 10 },
	harpoon = { item = "rounds_harpoon", label = "Dive launcher harpoons", weight = 150, max = 20 },
}

-- Things to throw. All of them are items of leonidamp_core, which hands them out and uses them up.
-- By item: the weapon it is in the core's config/weapons.luau, the game's number, and burns: seconds in which one of them can go on hurting people.
Config.thrown = {
	molotov = { weapon = "molotov", hash = "517ab3f0", burns = 30 },
	stickybomb = { weapon = "sticky-bomb", hash = "25eae03c", burns = 4 },
	grenade = { weapon = "frag-grenade", hash = "c24e18bf", burns = 4 },
	flashbang = { weapon = "flash-grenade", hash = "82ace2d4", burns = 4 },
}

-- The other things leonidamp_core can put in a hand, by their names in its config/weapons.luau.
Config.handheld = {
	bat = "29e48687", ["golf-club"] = "0208ac5f", sledgehammer = "027df103", machete = "ed6e6008", ["hunting-knife"] = "6b992eee",
	crowbar = "d39bacd9", flashlight = "eba4bbde", binoculars = "9b1c613c", ["fishing-rod"] = "ccca787d",
}
