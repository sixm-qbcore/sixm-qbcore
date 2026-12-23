-- Settings of your server. Restart leonidamp_core (`restart leonidamp_core`) after a change.
-- Everything here stays on the server; players only receive what they need.

Config = {
	locale = "en", -- a file in locales/: "en", "fr"
	currency = "$",
	debug = false, -- true: more lines in the console
	legacyKill = false, -- use /kill for RP staff instead of /rpkill only without the stock god resource

	-- The look of the interface. Take the two dashes off a line to change it.
	ui = { customize = true }, -- Allow players to arrange their screen with /ui.
	theme = {
		-- style = "game", -- "game": the game's own tiles. "glass": rounded smoked glass
		-- accent = "#ff93b2", -- the chosen thing, the main button
		-- surface = "#30142a", text = "#ffffff", -- the panels, and what is written on them
		-- glass = 0.72, -- how solid the panels are, from 0 to 1
		-- radius = 26, -- round corners, with the style "glass"
		-- name = "My server", logo = "logo.png", -- shown when choosing a character
		-- displayFont = "fonts/mine.woff2", -- the numbers of the money
		-- A file you add goes in ui/ and in `files` of resource.toml.
	},

	-- The HUD carries on the game's own: money and job under its stars, hunger and
	-- thirst under its bars. "auto": each shows when it changes or runs low, and all of
	-- them while the key below is held. "always": all the time. "off": never.
	hud = "auto",
	hudShift = 0, -- moves the money down, in pixels of a 1080-line screen, if the game's own gets in the way

	-- What is shown at the wheel: speed, fuel (with leonidamp_fuel), lights, and what is wrong. Part of the HUD:
	-- with hud = "off" there is none.
	speedometer = {
		enabled = true,
		style = "dial", -- "dial": round, with the fuel at its foot. "bars": the number over straight bars
		side = "map", -- "map": beside the mini-map. "right": above the button prompts
		unit = "kmh", -- "kmh" or "mph". Boats and aircraft show knots
		passengers = true, -- false: only the driver sees it
		full = { car = 260, boat = 120, air = 500, pedal = 60 }, -- km/h at which the band is full, by kind of vehicle
	},

	-- What a new character starts with.
	start = {
		money = { cash = 500, bank = 2500, dirty = 0 },
		items = { { name = "water", count = 2 }, { name = "bread", count = 2 }, { name = "phone", count = 1 }, { name = "idcard", count = 1 } },
		job = { name = "unemployed", grade = 0 },
	},

	characters = {
		slots = 3, -- characters per player
		canDelete = true, -- players may delete their own (kept in the database, hidden)
		uniqueNames = true, -- no two characters with the same first and last name
		isolate = true, -- nobody sees a player who is still choosing
		minAge = 18,
		maxAge = 90,
		-- Where characters without a saved position start: {x=, y=, z=}. nil leaves
		-- them where the game puts them. `/setspawn` in game sets it for you.
		spawn = nil,
		-- Where someone stands while choosing, and the still camera on them. `/startspot`
		-- in game sets the place and the way they face. false: where they are, with the
		-- game's own camera. camera: metres in front of them, up (below: negative), to the
		-- side (they stand right of the middle when it is positive), and the field of view.
		-- lastPlace: at the last place of the character in front (the first of the list, or the one
		-- just left with /logout), and `at` only for a new player. false: always at `at`.
		scene = {
			lastPlace = true,
			at = { x = -1502.90, y = 166.93, z = 17.51 },
			heading = 123.2,
			camera = { distance = 4, height = -0.5, side = 0.7, fov = 40 },
		},
		skyCamera = true, -- a character who is somewhere else: there through the clouds, with the game's own camera (false: a black screen)
		logoutSeconds = 0, -- /logout takes this long, standing still (0: at once)
		logoutBar = true, -- shows that time as a bar
		fightSeconds = 60, -- no /logout for this long after a hit given or taken
		switchSeconds = 0, -- after /logout, this long before a character can be played again
	},

	money = {
		max = 1000000000000, -- most an account may hold
		keepDays = 60, -- days the list of money movements is kept (0: for ever)
		giveDistance = 5, -- metres, for handing over cash or items
	},

	paycheck = {
		minutes = 15, -- 0: no salaries
		account = "bank",
		fromSociety = false, -- true: a job with a shared account pays from it, while it can
	},

	inventory = {
		slots = 30,
		maxWeight = 30000, -- grams
		layout = "stacked", -- from the older screen; changes nothing any more
		walk = true, -- mouse and keyboard, on foot
		stillView = true, -- keep the viewing direction while using the cursor
		-- The keys of the first five slots, also with the inventory closed. {}: none. Only while nothing else is
		-- open: a menu, the chat, the console, the phone and the quick actions keep their number keys.
		quickKeys = { "1", "2", "3", "4", "5" },
		-- Shared until expiry or restart. Each character can start up to perPlayer piles.
		drop = { enabled = true, minutes = 15, perPlayer = 8 },
	},

	needs = {
		enabled = true,
		hungerMinutes = 100, -- minutes from full to empty
		thirstMinutes = 70,
		deadly = true,
		hurt = 10, -- percent of maximum health per minute at zero
	},

	death = {
		enabled = true, -- false: the game's own respawn
		seconds = 180, -- before they may respawn on their own
		fee = 500, -- taken from the bank when they do (never below zero)
		account = "bank",
		loseItems = false, -- true: pockets are emptied on respawn
		rejoinDead = true, -- leaving while down doesn't save you
	},

	vehicles = {
		plate = "AAA 000", -- A: a letter, 0: a digit
		onLeave = "garage", -- where a vehicle left out goes: "garage" or "impound"
		impoundFee = 500,
	},

	weapons = {
		-- The server cancels the damage of a weapon that isn't in the attacker's
		-- pockets: the game itself gives weapons away.
		enforce = true,
		blockUnknown = false, -- also cancel weapons this server has no item for
	},

	keys = { inventory = "i", interact = "e", hud = "u", cancel = "x" },
	-- The same on a controller, or "" for none: a, b, x, y, up, down, left, right, lb, rb,
	-- lb+left, lb+right, rb+up, rb+down. The game keeps its own use of the button too.
	pad = { inventory = "rb+down", interact = "right" },

	-- The nearest interactive places use the slots left after map-only icons.
	-- Choose "icon" for place icons, "dot" for plain points or "race" for flags.
	-- Set listed to false to leave the shared map list free for other resources.
	blips = { enabled = true, max = 70, style = "icon", listed = true },

	-- Who stands at a place set in /place to "someone" without a model: one of these, by the place's number, so
	-- the same one for everyone and after a restart. Names of config/peds.luau, or hashes.
	people = {
		"s_m_x_aa_shopkeeperbodega_00", "s_f_x_aa_shopkeeperbodega_00", "s_m_x_aa_shopkeepercarsales_00",
		"s_f_x_aa_shopkeepercarsales_00", "s_f_x_aa_shopkeeperclothingmid_00", "s_m_x_aa_gasstation_00",
		"s_f_x_aa_gasstation_uniform_mixed_mid_00", "s_m_x_aa_carrentalstaff_00", "s_f_x_aa_carrentalstaff_00",
		"a_m_x_kl_genshopkeeper_00", "a_f_x_kl_genshopkeeper_00",
	},

	-- A mark on the ground at places within `distance` metres (75 at most), and none where
	-- someone stands. After LeonidaMP build 192. kind: "cylinder", "chevron" or "pink_cylinder".
	markers = { enabled = true, distance = 25, kind = "cylinder", colour = "blue", scale = 0.3 },

	saveSeconds = 60, -- positions and needs; money and items are saved at once
}
