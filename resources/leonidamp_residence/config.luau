-- Settings of leonidamp_residence. `restart leonidamp_residence` after a change. Players never receive this file.
-- The homes themselves are made in the game by staff (README.md): there are none to begin with.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or "en", "fr"
	staff = "admin.homes", -- the permission to make, change, give and empty homes. Admins have "admin.*"
	command = "home", -- what one types to see the home they are in or at, else their own. "": none

	account = "bank", -- what is paid from and paid into: "bank" or "cash"
	limits = { own = 2, rent = 1 }, -- homes of one character. Those staff gave them count, but aren't refused
	keys = 8, -- people with a key of one home, 0 to 16
	-- Rights of [discord.permissions] in server.toml that a new owner or tenant needs, for every home or for single ones
	-- by their number. Losing one takes nothing away: who has a home keeps it, its keys and what is in it, and goes on
	-- paying rent. Staff may give a home to anyone. { buy = "vip.homes", rent = nil, homes = { [12] = "vip.villa" } }
	requires = {},

	-- The city buys a home back for this share of the price its first owner paid, 0 to 1. 0: it doesn't.
	-- Homes that staff gave away, or that one player sold to another, keep the price the city was last paid for them.
	sellBack = 0.6,
	resale = 1000000000, -- the most one player may ask another for a home. 0: they can't sell to each other

	rent = {
		days = 7, -- what one rent pays for
		ahead = 4, -- rents that may be paid in advance, the running one included
		grace = 3, -- days from the first rent that couldn't be paid until the tenant is out
	},

	-- What is in the storage when somebody loses a home waits for them this long, at a "homeoffice" place
	-- (/place) or at the main door of that home. Then it is thrown away.
	holdDays = 14,

	-- A home whose owner's character was deleted: "heir" gives it to the first person who has every right on a key
	-- and room for one more home, with what is in it. "free": it is for sale again, as it also is without an heir.
	deleted = "heir",

	storage = { slots = 60, maxWeight = 300000 }, -- grams
	outfits = 10, -- in the wardrobe, for each character. 0: no wardrobes

	doors = {
		free = "open", -- homes nobody has: "open", "locked", or "game" for as the game has them
		relock = 10, -- minutes until an unlocked door locks by itself. 0: never
		-- The server keeps 256 rules for doors in all, for every resource together. Homes with somebody near have them, and
		-- with more doors than this, those nearest to players.
		most = 240,
	},

	-- Officers on duty: job types and lowest grade. They open the doors of a home for some minutes, which is written down
	-- and told to its owner. storage: as long as that lasts they may also search it.
	police = { types = { "law" }, grade = 2, minutes = 10, storage = true, pause = 30 },

	-- Medics on duty open the doors for some minutes when somebody lies down inside. Nothing else opens to them. {}: nobody.
	medics = { types = { "medical" }, grade = 0, minutes = 5 },

	-- Whoever chose to wake up at home does so when they come back after so many minutes away. false: nobody does.
	wake = { away = 10 },

	near = 60, -- metres from a door at which a player's game is told about a home, 20 to 150
	reach = 2.5, -- metres from a door, the storage and the rest
	leave = 5, -- metres from the storage at which it shuts
	garage = 6, -- metres from the garage bay
	remote = true, -- homes can be bought and rented from anywhere, such as by phone. false: only at their door
	-- Cars at home. spaces: in a garage for which staff set no number. keys: people with a key to one car.
	-- bring: the fee for one from another garage or from the street. back: from the street to a public garage.
	cars = { spaces = 4, keys = 3, bring = 250, back = 500 },
	abandoned = 0, -- days without its owner after which a home is given back for them, with the money for it. 0: never
	people = 4, -- metres to somebody who gets a key or is offered a home

	history = 90, -- days that what happened to a home is kept, 0: for ever
	settle = 3, -- seconds before a payment without an answer is looked up
	sweep = 60, -- seconds between two looks at rents, deleted characters and what is thrown away
}
Homes.locale = Config.locale
