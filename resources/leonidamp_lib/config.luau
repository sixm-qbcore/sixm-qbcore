-- Texts of leonidamp_lib. `restart leonidamp_lib` after a change.
-- What players read when something asks for a right from Discord (`requires` in the settings of a resource) that they
-- don't have. {right} is its name as in [discord.permissions] of server.toml. Give a right a name for people in `rights`.

Config = {
	-- ["vip.vehicles"] = "VIP vehicles"
	rights = {},
}

Config.text = {
	en = {
		missing = "This needs a role in our Discord: {right}. You don't have it.",
		missingOf = "{name} can't have this: it needs a role in our Discord ({right}).",
		notLinked = "This needs a role in our Discord: {right}. Sign in with Discord in the LeonidaMP launcher first.",
		pending = "Your Discord roles are still being checked. Try again in a moment.",
		stale = "Your Discord roles can't be checked right now. Try again later.",
		off = "This needs a role in our Discord ({right}), but this server isn't connected to Discord. Tell the staff.",
		wrong = "This isn't set up correctly. Tell the staff.",
	},
	fr = {
		missing = "Il faut un rôle sur notre Discord : {right}. Vous ne l'avez pas.",
		missingOf = "{name} n'y a pas droit : il faut un rôle sur notre Discord ({right}).",
		notLinked = "Il faut un rôle sur notre Discord : {right}. Connectez-vous d'abord avec Discord dans le launcher LeonidaMP.",
		pending = "Vos rôles Discord sont encore en cours de vérification. Réessayez dans un instant.",
		stale = "Vos rôles Discord ne peuvent pas être vérifiés pour le moment. Réessayez plus tard.",
		off = "Il faut un rôle sur notre Discord ({right}), mais ce serveur n'est pas relié à Discord. Prévenez le staff.",
		wrong = "Ce n'est pas bien réglé. Prévenez le staff.",
	},
}
