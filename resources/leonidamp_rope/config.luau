-- Settings of leonidamp_rope. `restart leonidamp_rope` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	item = "rope", -- the item that ties someone up when used
	comesBack = true, -- untied by hand, the rope goes to who undid it. false: used up. Cut or torn, it is always lost
	range = 3, -- metres between the two
	ms = 5000, -- how long it takes to tie someone up, in thousandths of a second

	askSeconds = 15, -- how long the question stays, for someone who isn't down
	pause = 10, -- seconds between two questions by the same player
	askedPause = 20, -- seconds before someone can be asked again, by anyone

	untieMs = 6000, -- how long it takes to untie someone
	cutMs = 1500, -- the same with one of these in the pockets
	knives = { "knife", "machete" },

	struggle = {
		after = 60, -- seconds tied up before the first try. Starts again when they leave and come back
		every = 30, -- seconds between two tries
		ms = 8000, -- how long a try takes
		chance = 0.25, -- from 0, never, to 1, always
	},
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpUntie = "Unties someone close to you",
		helpStruggle = "Tries to get out of the rope",

		tieWhom = "Tie up whom?",
		tieThem = "Tie up",
		untieWhom = "Untie whom?",
		down = "down",
		askTitle = "Let yourself be tied up?",
		askText = "{name} wants to tie you up.",
		asked = "{name} is asked.",
		refused = "{name} doesn't let you.",
		tying = "Tying up {name}",
		tied = "{name} is tied up.",
		youTied = "{name} tied you up. /struggle to try to get free.",
		already = "{name} is already tied up, or in handcuffs.",

		untying = "Untying {name}",
		cutting = "Cutting the rope",
		untied = "{name} is free.",
		youUntied = "{name} untied you.",
		ropeBack = "You keep the rope.",
		notTied = "{name} isn't tied up.",
		handcuffs = "Those are handcuffs, not a rope: that takes the police.",
		noneTied = "Nobody close to you is tied up.",

		youNotTied = "You aren't tied up.",
		yourHandcuffs = "Those are handcuffs. They don't give.",
		struggling = "Pulling at the rope",
		struggles = "{name} pulls at the rope.",
		wait = "The knots are tight. Try again in {seconds} seconds.",
		holds = "The rope holds.",
		youFree = "The rope gives. You are free.",
		gotFree = "{name} got out of the rope.",

		needRope = "You don't have a rope any more.",
		inVehicle = "Not in a vehicle.",
		unable = "You can't do that in your state.",
		nobody = "There is nobody close to you.",
		tooFar = "{name} isn't close to you any more.",
		slowDown = "One moment.",
		busy = "Somebody is busy with {name} already.",
		stopped = "You stopped.",
		failed = "That didn't work.",
	},
	fr = {
		helpUntie = "Détache quelqu'un à côté de vous",
		helpStruggle = "Essaie de se libérer de la corde",

		tieWhom = "Attacher qui ?",
		tieThem = "Attacher",
		untieWhom = "Détacher qui ?",
		down = "à terre",
		askTitle = "Vous laisser attacher ?",
		askText = "{name} veut vous attacher.",
		asked = "On demande à {name}.",
		refused = "{name} ne se laisse pas faire.",
		tying = "Vous attachez {name}",
		tied = "{name} est attaché.",
		youTied = "{name} vous a attaché. /struggle pour essayer de vous libérer.",
		already = "{name} est déjà attaché, ou menotté.",

		untying = "Vous détachez {name}",
		cutting = "Vous coupez la corde",
		untied = "{name} est libre.",
		youUntied = "{name} vous a détaché.",
		ropeBack = "Vous gardez la corde.",
		notTied = "{name} n'est pas attaché.",
		handcuffs = "Ce sont des menottes, pas une corde : il faut la police.",
		noneTied = "Personne n'est attaché à côté de vous.",

		youNotTied = "Vous n'êtes pas attaché.",
		yourHandcuffs = "Ce sont des menottes. Elles ne cèdent pas.",
		struggling = "Vous tirez sur la corde",
		struggles = "{name} tire sur la corde.",
		wait = "Les nœuds sont serrés. Réessayez dans {seconds} secondes.",
		holds = "La corde tient.",
		youFree = "La corde cède. Vous êtes libre.",
		gotFree = "{name} s'est libéré de la corde.",

		needRope = "Vous n'avez plus de corde.",
		inVehicle = "Pas dans un véhicule.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		nobody = "Il n'y a personne à côté de vous.",
		tooFar = "{name} n'est plus à côté de vous.",
		slowDown = "Un instant.",
		busy = "Quelqu'un s'occupe déjà de {name}.",
		stopped = "Vous avez arrêté.",
		failed = "Ça n'a pas marché.",
	},
}
