-- Jobs ready to place, offered by /farm. They are data like any job made in the game: the same fields, the same checks.
-- None has a point: nobody could give the coordinates for your map. /farm asks for them one by one while you walk. What has
-- no point of its own is done at the start, and what says `map` goes to the banks, shops and garages you have already: so
-- the post and the pizzas run as soon as the start is down.
--
-- A text is {en = "...", fr = "..."}: a new job takes the server's language.

local function T(en: string, fr: string)
	return { en = en, fr = fr }
end

Templates = {
	{
		label = T("Postal round", "Tournée postale"),
		about = T("Load the van and bring the parcels round the city.", "Chargez la camionnette et distribuez les colis en ville."),
		icon = "blip_ambient_vehicle_truck", colour = "blue",
		crew = 2, cooldown = 2, minutes = 45, bonus = 60,
		levelXp = 25, levelMax = 10, levelPay = 4,
		car = "efbde46d13a6e565", carLabel = "Boxville", deposit = 250,
		steps = {
			{ kind = "load", label = T("Load the parcels", "Chargez les colis"), prompt = T("Take parcels", "Prendre des colis"), cargo = T("Parcels", "Colis"), per = 2, count = 3, seconds = 4, gesture = "pickup" },
			{ kind = "deliver", label = T("Bring the parcels round", "Distribuez les colis"), prompt = T("Hand over the parcel", "Remettre le colis"), cargo = T("Parcels", "Colis"), map = true, pick = "random", count = 6, seconds = 3, gesture = "putdown", pay = 25, perKm = 45 },
			{ kind = "go", label = T("Bring the van back", "Ramenez la camionnette"), radius = 12 },
		},
	},
	{
		label = T("Pizza delivery", "Livraison de pizzas"),
		about = T("Hot pizzas, and people who tip when they are still hot.", "Des pizzas chaudes, et un pourboire tant qu'elles le sont."),
		icon = "blip_store_food", colour = "red",
		cooldown = 1, levelXp = 20, levelMax = 10, levelPay = 4,
		car = "2c2aed8cdc208c27", carLabel = "Blista 2", deposit = 150,
		steps = {
			{ kind = "load", label = T("Take the pizzas at the counter", "Prenez les pizzas au comptoir"), prompt = T("Take the pizzas", "Prendre les pizzas"), cargo = T("Pizzas", "Pizzas"), per = 4, count = 1, seconds = 5, gesture = "pickup" },
			{ kind = "deliver", label = T("Deliver while they are hot", "Livrez tant qu'elles sont chaudes"), prompt = T("Hand over the pizza", "Remettre la pizza"), cargo = T("Pizzas", "Pizzas"), map = true, pick = "random", count = 4, seconds = 3, pay = 20, perKm = 40, tip = 40, limit = 240, late = 50, damage = 40, gesture = "putdown" },
			{ kind = "go", label = T("Back to the pizzeria", "Retour à la pizzeria"), radius = 12 },
		},
	},
	{
		label = T("Miner", "Mineur"),
		about = T("Break rock, melt the ore, sell the bars. The pickaxe wears out.", "Cassez la roche, fondez le minerai, vendez les lingots. La pioche s'use."),
		icon = "blip_ambient_toolbox", colour = "yellow",
		crew = 4, levelXp = 60, levelMax = 15, levelPay = 2,
		shop = { { name = "pickaxe", price = 60 } },
		steps = {
			{
				kind = "gather", label = T("Break the rock", "Cassez la roche"), prompt = T("Swing the pickaxe", "Donner un coup de pioche"),
				count = 12, seconds = 6, gesture = "hammer", tool = "pickaxe", wear = 2.5, stock = 5, back = 5,
				draw = {
					{ name = "stone", weight = 30 }, { name = "coal_ore", weight = 25 }, { name = "iron_ore", weight = 22 }, { name = "copper_ore", weight = 13 },
					{ name = "gold_ore", weight = 4, level = 3 }, { name = "gemstone", weight = 1, level = 5 }, { name = "", weight = 6 },
				},
			},
			{
				kind = "turn", label = T("Melt the ore in the furnace", "Fondez le minerai au four"), prompt = T("Fill the furnace", "Remplir le four"), seconds = 6, batch = 3, gesture = "search",
				recipes = {
					{ take = { { name = "gold_ore", count = 2 }, { name = "coal_ore", count = 1 } }, give = { { name = "goldbar", count = 1 } } },
					{ take = { { name = "copper_ore", count = 2 }, { name = "coal_ore", count = 1 } }, give = { { name = "copperbar", count = 1 } } },
					{ take = { { name = "iron_ore", count = 2 }, { name = "coal_ore", count = 1 } }, give = { { name = "ironbar", count = 1 } } },
				},
			},
			{
				kind = "sell", label = T("Sell what you have", "Vendez ce que vous avez"), prompt = T("Sell", "Vendre"),
				prices = {
					{ name = "goldbar", min = 180, max = 320, drop = 2, back = 1 }, { name = "gemstone", min = 250, max = 450, drop = 4, back = 0.5 },
					{ name = "copperbar", min = 45, max = 80, drop = 1, back = 2 }, { name = "ironbar", min = 35, max = 60, drop = 1, back = 2 },
					{ name = "stone", min = 2, max = 5, drop = 0.5, back = 5 },
					-- What the furnace couldn't take still sells, for less.
					{ name = "iron_ore", min = 8, max = 14, drop = 1, back = 3 }, { name = "copper_ore", min = 10, max = 18, drop = 1, back = 3 },
					{ name = "coal_ore", min = 4, max = 8, drop = 1, back = 3 }, { name = "gold_ore", min = 60, max = 110, drop = 2, back = 1 },
				},
			},
		},
	},
	{
		label = T("Scrap yard", "Casse automobile"),
		about = T("Pick good metal out of the heap. It isn't bought here: benches make things of it.", "Triez le bon métal dans le tas. On ne l'achète pas ici : il sert aux établis."),
		icon = "blip_ambient_toolbox", colour = "white",
		crew = 4, cooldown = 10, levelXp = 0,
		steps = {
			{ kind = "gather", label = T("Search the heap", "Fouillez le tas"), prompt = T("Search for metal", "Chercher du métal"),
				count = 8, seconds = 8, gesture = "search", stock = 4, back = 4,
				draw = { { name = "scrap", weight = 60 }, { name = "", weight = 40 } } },
		},
	},
	{
		label = T("County Water and Sewage", "Eaux et assainissement du comté"),
		about = T("Meters to read, drains to clear, tanks to empty, water to test.", "Compteurs à relever, égouts à déboucher, cuves à vider, eau à analyser."),
		icon = "blip_ambient_safehouse_repair", colour = "green",
		crew = 4, cooldown = 2, bonus = 120, levelXp = 40, levelMax = 10, levelPay = 4,
		car = "b1aabbe379e6c06b", carLabel = "Benson", deposit = 300,
		steps = {
			{ kind = "do", label = T("Read the valves", "Relevez les vannes"), prompt = T("Read the valve", "Relever la vanne"), pick = "random", count = 4, seconds = 5, gesture = "write", pay = 20, perKm = 30 },
			{ kind = "do", label = T("Clear the drains", "Débouchez les égouts"), prompt = T("Clear the blockage", "Déboucher"), pick = "random", count = 2, seconds = 12, gesture = "ground", pay = 45, perKm = 30 },
			{ kind = "load", label = T("Empty the tanks into the truck", "Videz les cuves dans le camion"), prompt = T("Start the pump", "Lancer la pompe"), cargo = T("Waste water", "Eaux usées"), into = "car", pick = "random", count = 2, per = 5, seconds = 12, gesture = "hose", pay = 40, perKm = 30 },
			{ kind = "gather", label = T("Take a sample of the water", "Prélevez un échantillon d'eau"), prompt = T("Take a sample", "Prélever"), pick = "random", count = 2, seconds = 6, gesture = "toolbox", pay = 15, perKm = 30, items = { { name = "watersample", count = 1 } } },
			{ kind = "unload", label = T("Empty the truck at the plant", "Videz le camion à la station"), prompt = T("Open the valve", "Ouvrir la vanne"), cargo = T("Waste water", "Eaux usées"), into = "car", per = 5, seconds = 10, gesture = "hose", pay = 8 },
			{ kind = "deliver", label = T("Have the samples tested", "Faites analyser les échantillons"), prompt = T("Test the water", "Analyser l'eau"), item = "watersample", pick = "free", count = 2, seconds = 8, gesture = "computer", pay = 35 },
		},
	},
	{
		label = T("Baggage handler", "Bagagiste"),
		about = T("From the belt to the plane, before it leaves.", "Du tapis à l'avion, avant qu'il parte."),
		icon = "blip_bag", colour = "purple",
		crew = 3, cooldown = 1, minutes = 12, bonus = 80, levelXp = 40, levelMax = 10, levelPay = 4,
		car = "f5ccdb992ca0bfd0", carLabel = "Airtug", deposit = 100,
		steps = {
			{ kind = "load", label = T("Take the bags off the belt", "Prenez les valises sur le tapis"), prompt = T("Take bags", "Prendre des valises"), cargo = T("Bags", "Valises"), into = "car", per = 2, count = 5, seconds = 3, gesture = "pickup" },
			{ kind = "go", label = T("Drive to the plane", "Roulez jusqu'à l'avion"), radius = 12 },
			{ kind = "unload", label = T("Load the hold", "Remplissez la soute"), prompt = T("Put bags in the hold", "Mettre des valises en soute"), cargo = T("Bags", "Valises"), into = "car", per = 2, seconds = 3, gesture = "putdown", pay = 12 },
			{ kind = "do", label = T("Sign the plane off", "Signez le départ de l'avion"), prompt = T("Sign", "Signer"), seconds = 4, gesture = "write", pay = 20 },
		},
	},
}
