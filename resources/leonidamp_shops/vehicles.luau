-- What dealerships sell. Edit freely: add a line, change a price, remove a category.
-- `model` is the vehicle's 64-bit hash in hexadecimal. `id` is what a dealership's
-- `category` setting names, to sell that category only; its name for players is in
-- Config.text, under `categories`.
-- requires = "vip.vehicles", on a category or on one vehicle: only for people with that right of [discord.permissions] in
-- server.toml. Whoever bought it keeps it when they lose the right.
--
-- The models and their hashes come from Kerosene's vehicle list
-- (github.com/ACDevkit/Kerosene), MIT licence.

Config.vehicles = {
	{
		id = "sedans",
		vehicles = {
			{ label = "Emperor", model = "8db3b5e206eaca67", price = 6500 },
			{ label = "Primo", model = "334a71c4c0f2e29e", price = 8500 },
			{ label = "Blista 2", model = "2c2aed8cdc208c27", price = 9500 },
			{ label = "Stanier", model = "72373068d9e0599e", price = 11000 },
			{ label = "Intruder", model = "f859babfba9680c7", price = 13000 },
			{ label = "Futo", model = "4c4015feb328af2c", price = 14500 },
			{ label = "Asterope 2", model = "3e06c57806fdecd2", price = 18000 },
			{ label = "Sultan", model = "17e47fd641c94862", price = 27000 },
			{ label = "Tailgater 2", model = "973e6181f0d879dd", price = 52000 },
		},
	},
	{
		id = "suvs",
		vehicles = {
			{ label = "Rebel", model = "e6d023b848f1a02c", price = 12000 },
			{ label = "Bobcat XL", model = "5003005b5d442414", price = 19000 },
			{ label = "Bison", model = "81bdc927ee9c8d03", price = 22000 },
			{ label = "Granger", model = "1226efafee3cce80", price = 34000 },
			{ label = "Baller 2", model = "ac66da55bed1eb5f", price = 48000 },
			{ label = "Cavalcade 3", model = "e10ec77986103679", price = 56000 },
			{ label = "Landstalker 2", model = "0969e976d376e60b", price = 62000 },
		},
	},
	{
		id = "sports",
		vehicles = {
			{ label = "Elegy", model = "d3a19cece719c563", price = 82000 },
			{ label = "Banshee", model = "4892be1f9e76de37", price = 96000 },
			{ label = "Coquette", model = "eaaf21f38026627d", price = 110000 },
			{ label = "Comet Retro", model = "d13c87879edbae35", price = 118000 },
			{ label = "Jugular", model = "910b1f8191b0be04", price = 135000 },
			{ label = "Carbonizzare", model = "ab50f48174204e80", price = 145000 },
		},
	},
	{
		id = "classics",
		vehicles = {
			{ label = "Manana", model = "3ff96578a9e94cce", price = 24000 },
			{ label = "Lasso", model = "ebfc100021ce01e2", price = 38000 },
			{ label = "Coquette 2", model = "d71b36a1bd18a62c", price = 125000 },
			{ label = "Infernus 2", model = "541613f9417c82ba", price = 240000 },
			{ label = "Cheetah 2", model = "a7f6af9f0637077c", price = 260000 },
		},
	},
	{
		id = "muscle",
		vehicles = {
			{ label = "Buccaneer", model = "5e9e7a5f19dc7a1a", price = 21000 },
			{ label = "Tulip", model = "3d45e1e69ec09232", price = 23000 },
			{ label = "Stallion", model = "48ae8b3ad2bcf538", price = 25000 },
			{ label = "Ruiner", model = "fd7543f31248ca3a", price = 27000 },
			{ label = "Phoenix", model = "7d409a35dad5745b", price = 29000 },
			{ label = "Dominator", model = "01a1ae9ab2380f78", price = 42000 },
			{ label = "Gauntlet 4", model = "1e4c5b339626c217", price = 47000 },
		},
	},
	{
		id = "offroad",
		vehicles = {
			{ label = "Verus", model = "4b82320cc5293143", price = 16000 },
			{ label = "Mesa", model = "bfb1b6cf400d352a", price = 28000 },
			{ label = "Outlaw", model = "047f7e807b407545", price = 33000 },
			{ label = "Wastelander", model = "37bbc46694970469", price = 45000 },
		},
	},
	{
		id = "motorcycles",
		vehicles = {
			{ label = "Sanchez", model = "10d323d555ac74db", price = 7500 },
			{ label = "Enduro", model = "c63881012176a9d4", price = 8500 },
			{ label = "Manchez", model = "502184dcceadec47", price = 11000 },
			{ label = "Avarus", model = "94a0ad092c470c9d", price = 14000 },
			{ label = "Nightblade 2", model = "a31effe428b7274c", price = 19000 },
			{ label = "Carbon RS", model = "736d06980a834213", price = 26000 },
		},
	},
	{
		id = "vans",
		vehicles = {
			{ label = "Minivan", model = "afb9906d03f76a66", price = 12000 },
			{ label = "Rumpo", model = "f1f7ff01f23fe089", price = 15000 },
			{ label = "Speedo", model = "fbe64412fd712ce6", price = 16000 },
			{ label = "Burrito", model = "6d2e53bdc0867be1", price = 17000 },
		},
	},
}
