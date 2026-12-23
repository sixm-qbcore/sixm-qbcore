-- LeonidaOS, the phone. An update leaves this file as you made it; what came later is filled in by defaults.luau.
Config = {
	locale = nil, -- "en" or "fr". Nil: the server's language
	ring = 25, -- seconds a call rings
	contacts = 100, -- most contacts of a character
	groups = 10, -- most groups somebody may own
	members = 24, -- most people invited to a group
	message = 300, -- most characters of a message or a chirp
	photos = 24, -- most photos kept of a character, about 0.2 MB each; the oldest go first
	days = 30, -- messages, chirps and chats are deleted after so many days
	transfer = 250000, -- most in one payment from the phone
	share = 4, -- metres to somebody who gets your number
	-- What players find when they take the phone out the first time. Each may change it in Settings.
	-- size: of the phone, 0.75 to 1.35. tile: of the icons, 0.8 to 1.25. side: "left", "middle" or "right" of the screen.
	look = { theme = "dark", wall = "leonida", side = "right", size = 1, tile = 1 },
	-- "game": beside the game, with the mouse. "hand": the screen of the phone in the character's hand, where the game
	-- can do it. Players may choose; not checked in the game yet, so "game" is the sure one.
	show = "game",
	-- Apps nobody gets, by id: "games", "chirps", ...
	off = {},
}
