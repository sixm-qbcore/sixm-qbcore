-- Settings of leonidamp_jail. `restart leonidamp_jail` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	type = "law", -- jobs of this type put people in jail, on duty
	grade = 1, -- the lowest grade that may
	releaseGrade = 2, -- the lowest grade that may let someone out before the end
	permission = "command.unjail", -- staff with this permission may let anyone out
	reach = 4, -- metres between the two people
	min = 1, -- minutes of a sentence, from
	max = 60, -- to
	length = 60, -- characters of the reason
	pause = 10, -- seconds between two sentences by the same officer
	range = 40, -- metres a prisoner may go from the jail. A place can have its own: /place set 9 range 60
	uncuff = true, -- the handcuffs come off in there
	wounds = true, -- the wounds of leonidamp_bodycare are taken care of on the way in: no medic comes in there
	weapons = false, -- true: prisoners may use their weapons
	tell = 5, -- prisoners read what is left every so many minutes, and one minute before the end
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		jail = "Jail",
		exit = "Way out of jail",
		helpJail = "Send someone in handcuffs next to you to jail (police)",
		helpUnjail = "Let someone out of jail (police, staff)",
		helpTime = "How long you still have to stay in jail",

		usage = "Like this: /jail [player] <minutes> <reason>. Without a player: who is in handcuffs next to you.",
		minutesHow = "From {min} to {max} minutes.",
		tooLong = "That is too long: {max} characters at most.",
		notYourJob = "That isn't your job.",
		offDuty = "You are off duty.",
		lowGrade = "Your grade doesn't allow that.",
		unable = "You can't do that in your state.",
		notYourself = "Not yourself.",
		noPlayer = "No single player matches that.",
		nobodyCuffed = "Nobody in handcuffs is next to you.",
		notCuffed = "{name} isn't in handcuffs.",
		isDown = "{name} is down.",
		tooFar = "You have to stand next to {name}.",
		already = "{name} is in jail already, for {minutes} more min.",
		notInJail = "{name} isn't in jail.",
		noJail = "There is no jail on this server's map. Staff can put one down: /place add jail main",
		slowDown = "One moment.",
		send = "Send to jail",
		minutes = "Minutes",
		reason = "What for",
		failed = "That didn't work.",

		done = "{name} is in jail for {minutes} min.",
		youJailed = "{name} sent you to jail for {minutes} min: {reason}",
		back = "You are in jail: you can't leave.",
		left = "Jail: {minutes} min left. {reason}",
		notYou = "You aren't in jail.",
		over = "You have served your time. You are free.",
		letOut = "{name} is free.",
		youLetOut = "{name} let you out of jail.",
		escaped = "{name} is out of jail and doesn't come back!",
		staff = "The staff",
	},
	fr = {
		jail = "Prison",
		exit = "Sortie de prison",
		helpJail = "Envoyer en prison quelqu'un de menotté à côté de vous (police)",
		helpUnjail = "Faire sortir quelqu'un de prison (police, staff)",
		helpTime = "Combien de temps il vous reste en prison",

		usage = "Comme ceci : /jail [joueur] <minutes> <motif>. Sans joueur : la personne menottée à côté de vous.",
		minutesHow = "De {min} à {max} minutes.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		notYourJob = "Ce n'est pas votre métier.",
		offDuty = "Vous n'êtes pas en service.",
		lowGrade = "Votre grade ne le permet pas.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		notYourself = "Pas vous-même.",
		noPlayer = "Aucun joueur, ou plusieurs, ne correspondent.",
		nobodyCuffed = "Personne n'est menotté à côté de vous.",
		notCuffed = "{name} n'est pas menotté.",
		isDown = "{name} est à terre.",
		tooFar = "Il faut être à côté de {name}.",
		already = "{name} est déjà en prison, pour encore {minutes} min.",
		notInJail = "{name} n'est pas en prison.",
		noJail = "Il n'y a pas de prison sur la carte de ce serveur. Le staff peut en poser une : /place add jail main",
		slowDown = "Un instant.",
		send = "Envoyer en prison",
		minutes = "Minutes",
		reason = "Motif",
		failed = "Ça n'a pas marché.",

		done = "{name} est en prison pour {minutes} min.",
		youJailed = "{name} vous envoie en prison pour {minutes} min : {reason}",
		back = "Vous êtes en prison : vous ne pouvez pas sortir.",
		left = "Prison : encore {minutes} min. {reason}",
		notYou = "Vous n'êtes pas en prison.",
		over = "Vous avez fait votre temps. Vous êtes libre.",
		letOut = "{name} est libre.",
		youLetOut = "{name} vous a fait sortir de prison.",
		escaped = "{name} est sorti de prison et n'y revient pas !",
		staff = "Le staff",
	},
}
