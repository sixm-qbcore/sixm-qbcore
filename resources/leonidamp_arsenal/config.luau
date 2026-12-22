-- Settings of leonidamp_arsenal. `restart leonidamp_arsenal` after a change.
-- The weapons and the ammunition themselves are in catalogue.luau.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- The game puts some rounds in a gun when it gives one. For a character whose rounds of that
	-- kind were never counted, the server believes at most this many of them.
	firstRounds = 30,
	perUse = 500, -- most rounds that go in at one use of the item
	answerMs = 3000, -- how long a player's game has to say what is in the gun

	-- "keep": what was left comes back after they get up. "clear": going down costs the rounds in the guns.
	onDeath = "keep",

	-- One thrown item used is one throw: hits of a second one are refused. false: only the core's own rules.
	countThrows = true,
	-- true: every gun in the pockets is in the game's own weapon wheel, and none that isn't. Only guns: what is held
	-- in both hands, such as a bat, falls to the ground when another weapon comes, so it stays an item to use. Needs
	-- LeonidaMP after build 196 on the server and in the player's game; elsewhere nothing changes.
	wheel = false,
	-- The game's own ways to a weapon that no item stands for, switched off in every player's game: picking things up
	-- from the ground and handing a weapon over. Names from the reference of `interaction.block`. {}: none. Needs
	-- LeonidaMP after build 196 on the server and in the player's game; elsewhere they stay.
	noGameActions = { "pickup", "hand_over_weapon" },
	-- A character who comes into the game has empty hands: what the body before them held is taken off.
	emptyHands = true,
}

Config.text = {
	en = {
		gunHelp = "{kind}. Takes {rounds}.",
		plainHelp = "{kind}. Takes no rounds.",
		roundsHelp = "Use them with a matching weapon in your hand.",
		unsupported = "{item} can't be taken in hand on this version of the game yet. You can keep, store or give it.",
		noGun = "Take one of your own guns in your hand first.",
		otherGun = "{item} don't fit the weapon in your hand.",
		full = "It doesn't take any more.",
		busy = "Your weapon isn't ready. Try again in a moment.",
		blocked = "This version of the game can't load rounds. Nothing was used.",
		noAnswer = "Your game didn't answer. Nothing was used.",
		failed = "That didn't work. Nothing was used.",
		loaded = "{count} x {item} loaded.",
	},
	fr = {
		gunHelp = "{kind}. Munitions : {rounds}.",
		plainHelp = "{kind}. Sans munitions.",
		roundsHelp = "À utiliser avec l'arme qui convient en main.",
		unsupported = "{item} : cette version du jeu ne permet pas encore de prendre cet objet en main. Vous pouvez le garder, le ranger ou le donner.",
		noGun = "Prenez d'abord une de vos armes en main.",
		otherGun = "{item} : ça ne va pas dans l'arme que vous tenez.",
		full = "Elle est déjà pleine.",
		busy = "Votre arme n'est pas prête. Réessayez dans un instant.",
		blocked = "Cette version du jeu ne permet pas de charger des munitions. Rien n'a été utilisé.",
		noAnswer = "Votre jeu n'a pas répondu. Rien n'a été utilisé.",
		failed = "Ça n'a pas marché. Rien n'a été utilisé.",
		loaded = "{count} x {item} chargées.",
	},
}
