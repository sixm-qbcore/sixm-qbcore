-- Settings of leonidamp_landmarks. `restart leonidamp_landmarks` after a change.
--
-- The game's own shops, petrol stations and the like as blips, for a server that hides the game's icons (server.toml:
-- empty_world = true; with them, its shops would show twice). These come back without its missions, houses and impounds. They
-- only show where something is. What players can use is what stands there by /place.
--
-- Every player chooses for themself, with /blips or the Map tab of /ui: what stands here is how it is until they do.

Config = {
	legacyHidden = false, -- only for older clients on servers that already hide the game icons
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- How many of a kind stay at the edge of the small map when they are far away: the nearest ones, as they change while
	-- a player moves. 0: none, icons show only when close. "all": every one. A kind may have an `always` of its own, and
	-- a player can pick "Always" for a kind in /ui.
	-- These turn pink: it is the only colour the game keeps at the edge. So give no kind pink, or all of it stays there.
	always = 0,

	-- on: whether it shows until a player chooses. Every kind is in their menu.
	-- colour: green, yellow, red, purple, teal, white or black. Blue ones turn into squares on the big map.
	-- at: where they are, east and north, and a name of its own if one has it: { 1200, -350, "Harbour store" }.
	--
	-- The positions come from a map its community fills in (CC BY 4.0), by way of Kerosene, whose file names its authors:
	-- https://github.com/ACDevkit/Kerosene/blob/main/data/locations.txt. Changed: rounded to a metre, without the names, and
	-- some left out. They were put there by hand, so a few are some metres off.
	kinds = {
		fuel = {
			on = true, icon = "blip_store_gas_station", colour = "yellow",
			at = {
				{ -3162, 6973 }, { -3634, 746 }, { -2698, 4179 }, { -6234, -763 }, { -3280, -2993 },
				{ -1305, 994 }, { -1558, -65 }, { -6378, -6400 }, { 171, 4021 }, { -2151, -5219 },
				{ -304, 4202 }, { -4836, -3389 }, { -5756, 6618 }, { -2568, -3617 }, { 1628, 130 },
			},
		},
		customs = {
			on = true, icon = "blip_store_mod_car_street", colour = "white",
			at = {
				{ -870, 973 }, { -2244, 288 },
			},
		},
		stores = {
			on = true, icon = "blip_store_convenience", colour = "teal",
			at = {
				{ 1731, 956 }, { 1690, 473 }, { -4930, -3430 }, { 1781, 658 }, { -5154, -3197 },
				{ -1993, -5345 }, { 1612, 114 }, { -1565, -91 }, { -1007, 1497 }, { -1077, 1240 },
				{ -617, 1916 }, { -1061, 1421 }, { -942, 1545 }, { 1598, 605 }, { -1124, 6475 },
				{ -3997, 2124 }, { -3713, 6971 }, { -3611, 8027 }, { -2594, -3152 }, { -428, 1636 },
				{ -659, 1210 }, { -400, 1255 }, { 1781, 1392 }, { -6360, -6458 }, { -284, 159 },
				{ -1275, -713 }, { -1390, 836 },
			},
		},
		guns = {
			on = true, icon = "blip_store_gun", colour = "red",
			at = {
				{ -1812, -2463 }, { -6760, -94 }, { -6345, 3367 }, { -1252, 642 }, { -6411, -6345 },
				{ -3162, 6954 },
			},
		},
		cars = {
			on = true, icon = "blip_tips_car_premium", colour = "white",
			at = {
				{ -1606, -1873 }, { -1987, -2339 }, { -1632, -1751 }, { -6320, 276 }, { -562, 1467 },
			},
		},
		banks = {
			on = false, icon = "blip_location_bank", colour = "green",
			at = {
				{ -1393, 2792 }, { -6935, 282 }, { 1707, 1361 }, { -526, -293 }, { -6883, 461 },
				{ -2694, -6148 }, { 1704, 58 }, { 1506, 1812 }, { -945, -1088 }, { 1751, 1309 }, { 1630, 37 },
				{ -1112, -1462 }, { -1210, -128 },
			},
		},
		clothes = {
			on = false, icon = "blip_store_clothes", colour = "purple",
			at = {
				{ -4921, -3382 }, { -437, 1696 }, { 1593, 548 }, { 1752, 1265 }, { 1707, 1094 },
				{ -6852, 234 }, { -1260, 1118 }, { -6747, 4031 }, { -1274, 2882 }, { -1680, -2092 },
				{ -210, 2235 },
			},
		},
		hospitals = {
			on = false, icon = "blip_marker_heart", colour = "red",
			at = {
				{ -2958, 4498 }, { -6876, -123 }, { -1418, 2873 }, { -1176, 1071 }, { 1037, 2106 },
				{ -1716, -2289 }, { -2004, -5190 },
			},
		},
		police = {
			on = false, icon = "blip_location_police_station", colour = "black",
			at = {
				{ -2839, 4266 }, { -1452, 2861 }, { -7042, 193 }, { -2646, -3531 }, { 144, 4021 },
				{ 1495, 400 }, { 1383, 2579 }, { -1253, -1412 }, { -4989, -3376 },
			},
		},
		barbers = {
			on = false, icon = "blip_store_barber", colour = "white",
			at = {
				{ -6715, -112 }, { -2573, -3556 }, { -1133, 6472 }, { -1011, 1363 }, { -1216, 89 },
				{ 1681, 486 }, { -1194, -1742 },
			},
		},
		tattoos = {
			on = false, icon = "blip_store_tattoo", colour = "white",
			at = {
				{ -6390, 3633 }, { 1687, 420 }, { 1775, 1028 }, { -379, 1840 }, { -1216, 678 },
			},
		},
		pawn = {
			on = false, icon = "blip_store_pawn", colour = "white",
			at = {
				{ -2640, -6252 }, { 1775, 1035 }, { 1588, 606 }, { -1119, 1320 }, { -1448, -606 },
				{ -660, 1163 },
			},
		},
	},
}

-- What players read: one of a kind, as the map says it, and the kind in the menu.
Config.text = {
	en = {
		title = "Around the city",
		fuel = { "Petrol station", "Petrol stations" },
		customs = { "Car customs", "Car customs" },
		stores = { "Store", "Stores" },
		guns = { "Gun shop", "Gun shops" },
		cars = { "Car dealer", "Car dealers" },
		banks = { "Bank", "Banks" },
		clothes = { "Clothes shop", "Clothes shops" },
		hospitals = { "Hospital", "Hospitals" },
		police = { "Police station", "Police stations" },
		barbers = { "Barber", "Barbers" },
		tattoos = { "Tattoo shop", "Tattoo shops" },
		pawn = { "Pawn shop", "Pawn shops" },
	},
	fr = {
		title = "En ville",
		fuel = { "Station-service", "Stations-service" },
		customs = { "Atelier de personnalisation", "Ateliers de personnalisation" },
		stores = { "Supérette", "Supérettes" },
		guns = { "Armurerie", "Armureries" },
		cars = { "Concessionnaire", "Concessionnaires" },
		banks = { "Banque", "Banques" },
		clothes = { "Magasin de vêtements", "Magasins de vêtements" },
		hospitals = { "Hôpital", "Hôpitaux" },
		police = { "Commissariat", "Commissariats" },
		barbers = { "Coiffeur", "Coiffeurs" },
		tattoos = { "Tatoueur", "Tatoueurs" },
		pawn = { "Prêteur sur gages", "Prêteurs sur gages" },
	},
}
