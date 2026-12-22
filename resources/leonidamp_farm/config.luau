-- Settings of leonidamp_farm. `restart leonidamp_farm` after a change. The jobs themselves are made in the game, with /farm.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text (words.luau): "en", "fr"
	reach = 2.5, -- metres from a point to work there
	vehicleReach = 12, -- metres: how close the work vehicle has to be to load it
	maxSpeed = 70, -- metres a second, 70 is 250 km/h. Who got somewhere faster isn't paid for what they do there
	maxPay = 5000, -- the most one action may pay, whatever a job says
	crewCall = 15, -- metres: who is this close to someone who starts a crew, and could join, is told how
	crewWait = 180, -- seconds a crew waits for its people before it is dissolved
	spotRoom = 3.5, -- metres: a spot of the work vehicle with someone or a vehicle this close is taken
	carStays = 6, -- seconds the work vehicle stays once the round is over
}

-- The types of place a step may use besides its own points ("also the places of the map").
Config.mapTypes = { "bank", "atm", "shop", "garage", "clothing", "dealership", "fuel", "repair_shop" }

-- The items that the templates need. Their names and descriptions are in words.luau. weight: in grams.
Config.items = {
	stone = { weight = 800 },
	coal_ore = { weight = 500 },
	iron_ore = { weight = 700 },
	copper_ore = { weight = 700 },
	gold_ore = { weight = 600 },
	gemstone = { weight = 50 },
	ironbar = { weight = 900 },
	copperbar = { weight = 900 },
	goldbar = { weight = 800 },
	pickaxe = { weight = 3000, stack = false },
	watersample = { weight = 200 },
}
