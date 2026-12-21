-- Settings of leonidamp_dice. `restart leonidamp_dice` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	range = 20, -- metres around that read it: as /me of leonidamp_chat
	dice = "1d6", -- what /roll alone rolls: how many dice, "d", how many sides
	maxDice = 10,
	maxSides = 100,
	pause = 2, -- seconds between two throws of the same player
	color = { 98, 92, 190 }, -- behind the word "Dice": {red, green, blue}, 0 to 255
	log = true, -- write each throw in the server's console
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpRoll = "Rolls dice, seen by those nearby: /roll 2d6 for two dice of six sides",
		helpCoin = "Tosses a coin, seen by those nearby",
		tag = "Dice",
		coinTag = "Coin",
		rolls = "rolls {dice}: {result}",
		tosses = "tosses a coin: {side}",
		heads = "heads",
		tails = "tails",
		how = "Type /roll 2d6: up to {dice} dice, with 2 to {sides} sides.",
		slowDown = "One moment.",
		unable = "You can't do that in your state.",
	},
	fr = {
		helpRoll = "Lance des dés, vus par ceux qui sont autour : /roll 2d6 pour deux dés à six faces",
		helpCoin = "Lance une pièce, vue par ceux qui sont autour",
		tag = "Dés",
		coinTag = "Pièce",
		rolls = "lance {dice} : {result}",
		tosses = "lance une pièce : {side}",
		heads = "face",
		tails = "pile",
		how = "Tapez /roll 2d6 : {dice} dés au plus, de 2 à {sides} faces.",
		slowDown = "Un instant.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
	},
}
