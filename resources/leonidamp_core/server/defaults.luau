-- The settings as they ship. An owner's config.luau is kept when LeonidaMP is updated, so it
-- may lack what came since: whatever is missing there is taken from here.
-- `node tools/defaults.mjs` writes this file from config/config.luau.

local Defaults = {
	locale = "en",
	currency = "$",
	debug = false,
	legacyKill = false,
	ui = { customize = true },
	theme = {
	},
	hud = "auto",
	hudShift = 0,
	speedometer = {
		enabled = true,
		style = "dial",
		side = "map",
		unit = "kmh",
		passengers = true,
		full = { car = 260, boat = 120, air = 500, pedal = 60 },
	},
	start = {
		money = { cash = 500, bank = 2500, dirty = 0 },
		items = { { name = "water", count = 2 }, { name = "bread", count = 2 }, { name = "phone", count = 1 }, { name = "idcard", count = 1 } },
		job = { name = "unemployed", grade = 0 },
	},
	characters = {
		slots = 3,
		canDelete = true,
		uniqueNames = true,
		isolate = true,
		minAge = 18,
		maxAge = 90,
		spawn = nil,
		scene = {
			lastPlace = true,
			at = { x = -1502.90, y = 166.93, z = 17.51 },
			heading = 123.2,
			camera = { distance = 4, height = -0.5, side = 0.7, fov = 40 },
		},
		skyCamera = true,
		logoutSeconds = 0,
		logoutBar = true,
		fightSeconds = 60,
		switchSeconds = 0,
	},
	money = {
		max = 1000000000000,
		keepDays = 60,
		giveDistance = 5,
	},
	paycheck = {
		minutes = 15,
		account = "bank",
		fromSociety = false,
	},
	inventory = {
		slots = 30,
		maxWeight = 30000,
		layout = "stacked",
		walk = true,
		stillView = true,
		quickKeys = { "1", "2", "3", "4", "5" },
		drop = { enabled = true, minutes = 15, perPlayer = 8 },
	},
	needs = {
		enabled = true,
		hungerMinutes = 100,
		thirstMinutes = 70,
		deadly = true,
		hurt = 10,
	},
	death = {
		enabled = true,
		seconds = 180,
		fee = 500,
		account = "bank",
		loseItems = false,
		rejoinDead = true,
	},
	vehicles = {
		plate = "AAA 000",
		onLeave = "garage",
		impoundFee = 500,
	},
	weapons = {
		enforce = true,
		blockUnknown = false,
	},
	keys = { inventory = "i", interact = "e", hud = "u", cancel = "x" },
	pad = { inventory = "rb+down", interact = "right" },
	blips = { enabled = true, max = 70, style = "icon", listed = true },
	people = {
		"s_m_x_aa_shopkeeperbodega_00", "s_f_x_aa_shopkeeperbodega_00", "s_m_x_aa_shopkeepercarsales_00",
		"s_f_x_aa_shopkeepercarsales_00", "s_f_x_aa_shopkeeperclothingmid_00", "s_m_x_aa_gasstation_00",
		"s_f_x_aa_gasstation_uniform_mixed_mid_00", "s_m_x_aa_carrentalstaff_00", "s_f_x_aa_carrentalstaff_00",
		"a_m_x_kl_genshopkeeper_00", "a_f_x_kl_genshopkeeper_00",
	},
	markers = { enabled = true, distance = 25, kind = "cylinder", colour = "blue", scale = 0.3 },
	saveSeconds = 60,
}

local function fill(into, from)
	for key, value in from do
		if into[key] == nil then
			into[key] = value
		elseif type(value) == "table" and type(into[key]) == "table" and #value == 0 then
			fill(into[key], value)
		end
	end
end

fill(Config, Defaults)
