-- Items. weight in grams. stack = false: one per slot (for things with their own
-- history). use: what the core does when a player uses it:
--   hunger / thirst: added to the need      health = true: full health
--   weapon: puts that weapon in hand (a name from config/weapons.luau)
--   anim: the gesture meanwhile (a name from config/anims.luau)
--   keep = true: not used up
-- For anything else, LeonidaMP.registerUsableItem("name", function(player, item) ... end).
-- Another resource can add items with LeonidaMP.registerItem(name, {...}) in the same shape.

Config.items = {
	-- Food and drink
	bread = { label = "Bread", weight = 250, description = "A soft roll.", use = { hunger = 20 } },
	sandwich = { label = "Cuban sandwich", weight = 350, description = "Ham, cheese, pickles, pressed flat.", use = { anim = "sandwich", hunger = 40 } },
	burger = { label = "Burger", weight = 350, description = "Still warm.", use = { anim = "burger", hunger = 45 } },
	orange = { label = "Orange", weight = 180, description = "Local.", use = { hunger = 8, thirst = 10 } },
	water = { label = "Water", weight = 500, description = "Half a litre.", use = { thirst = 35 } },
	cola = { label = "Cola", weight = 350, description = "Cold can.", use = { anim = "can", thirst = 25 } },
	coffee = { label = "Coffee", weight = 250, description = "Short and strong.", use = { anim = "coffee", thirst = 15 } },

	-- Everyday
	phone = { label = "Phone", weight = 190, description = "Cracked in one corner.", stack = false },
	idcard = { label = "ID card", weight = 10, description = "State identification.", stack = false },
	lighter = { label = "Lighter", weight = 20 },
	radio = { label = "Radio", weight = 400, description = "Short range.", stack = false },
	lockpick = { label = "Lockpick", weight = 60 },
	rope = { label = "Rope", weight = 900 },

	-- Care
	bandage = { label = "Bandage", weight = 80, description = "For someone trained to use it." },
	medkit = { label = "First aid kit", weight = 900, description = "Full health.", use = { health = true } },
	defib = { label = "Defibrillator", weight = 2500, description = "For paramedics.", stack = false },

	-- Work
	repairkit = { label = "Repair kit", weight = 2500 },
	handcuffs = { label = "Handcuffs", weight = 300 },
	evidencebag = { label = "Evidence bag", weight = 20 },
	fish = { label = "Fish", weight = 800 },
	scrap = { label = "Scrap metal", weight = 1000 },

	-- Trouble
	weed = { label = "Weed", weight = 5 },
	coke = { label = "Coke", weight = 5 },
	goldwatch = { label = "Gold watch", weight = 150 },

	-- Weapons and tools in hand. One per slot, each with a serial number.
	pistol = { label = "Pistol", weight = 1000, stack = false, use = { weapon = "pistol", keep = true } },
	rifle = { label = "Rifle", weight = 3800, stack = false, use = { weapon = "rifle", keep = true } },
	bat = { label = "Baseball bat", weight = 900, stack = false, use = { weapon = "bat", keep = true } },
	golfclub = { label = "Golf club", weight = 450, stack = false, use = { weapon = "golf-club", keep = true } },
	sledgehammer = { label = "Sledgehammer", weight = 4500, stack = false, use = { weapon = "sledgehammer", keep = true } },
	machete = { label = "Machete", weight = 700, stack = false, use = { weapon = "machete", keep = true } },
	knife = { label = "Hunting knife", weight = 300, stack = false, use = { weapon = "hunting-knife", keep = true } },
	crowbar = { label = "Crowbar", weight = 1800, stack = false, use = { weapon = "crowbar", keep = true } },
	molotov = { label = "Molotov", weight = 700, use = { weapon = "molotov" } },
	stickybomb = { label = "Sticky bomb", weight = 900, use = { weapon = "sticky-bomb" } },
	grenade = { label = "Frag grenade", weight = 400, use = { weapon = "frag-grenade" } },
	flashbang = { label = "Flash grenade", weight = 300, use = { weapon = "flash-grenade" } },
	flashlight = { label = "Flashlight", weight = 350, stack = false, use = { weapon = "flashlight", keep = true } },
	binoculars = { label = "Binoculars", weight = 600, stack = false, use = { weapon = "binoculars", keep = true } },
	fishingrod = { label = "Fishing rod", weight = 800, stack = false, use = { weapon = "fishing-rod", keep = true } },
}
