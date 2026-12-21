-- Settings of leonidamp_chat. `restart leonidamp_chat` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- What a line without a command is: "near", speech heard by those around, or "ooc",
	-- out of character and to everyone.
	plain = "near",
	range = 20, -- metres speech, /me and /do carry
	length = 200, -- characters in one line
	pause = 0.6, -- seconds between two lines of the same player

	fadeSeconds = 8, -- how long a line stays while the chat is closed
	tags = true, -- the staff group of who speaks out of character, before their name
	joinLeave = false, -- say when a character arrives or leaves
	log = true, -- write what is said in the server's console
}

Config.text = {
	en = {
		helpMe = "What you do, seen by those nearby: /me looks around",
		helpDo = "What can be seen or heard: /do The door is locked",
		helpOoc = "Out of character, to everyone",
		helpWhisper = "To one player, wherever they are",
		helpReply = "Answers the last one who whispered to you",
		helpPlayers = "Who is here",
		helpSay = "An announcement to everyone",
		helpClear = "Empties your chat",
		helpHelp = "The commands you may use, or how to use one: /help givecash",

		choose = "Choose a character first.",
		tooLong = "That is too long: {max} characters at most.",
		slowDown = "One moment.",
		nobody = "Nobody whispered to you yet.",
		gone = "They are not here any more.",
		yourself = "That is you.",
		online = "{count} here: {list}",
		joined = "{name} is here.",
		left = "{name} left.",
		commands = "Commands: {list}. More about one: /help <command>",
		unknown = "There is no command /{name}.",
		-- The page's own words.
		page = {
			placeholder_chat = "Say something to those nearby",
			placeholder_command = "Type a command",
			paste_again = "once more to paste",
			copy_again = "once more to copy",
			ooc = "OOC",
			whisper_from = "From {name}",
			whisper_to = "To {name}",
			server = "Announcement",
		},
	},
	fr = {
		helpMe = "Ce que vous faites, vu par ceux qui sont autour : /me regarde autour de lui",
		helpDo = "Ce qu'on peut voir ou entendre : /do La porte est fermée à clé",
		helpOoc = "Hors RP, à tout le monde",
		helpWhisper = "À un joueur, où qu'il soit",
		helpReply = "Répond au dernier qui vous a chuchoté",
		helpPlayers = "Qui est là",
		helpSay = "Une annonce à tout le monde",
		helpClear = "Vide votre chat",
		helpHelp = "Les commandes que vous pouvez utiliser, ou comment en utiliser une : /help givecash",

		choose = "Choisissez d'abord un personnage.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		slowDown = "Un instant.",
		nobody = "Personne ne vous a encore chuchoté.",
		gone = "Cette personne n'est plus là.",
		yourself = "C'est vous.",
		online = "{count} ici : {list}",
		joined = "{name} est là.",
		left = "{name} est parti.",
		commands = "Commandes : {list}. Pour en savoir plus : /help <commande>",
		unknown = "Il n'y a pas de commande /{name}.",
		page = {
			placeholder_chat = "Parlez à ceux qui sont autour",
			placeholder_command = "Tapez une commande",
			paste_again = "encore une fois pour coller",
			copy_again = "encore une fois pour copier",
			ooc = "HRP",
			whisper_from = "De {name}",
			whisper_to = "À {name}",
			server = "Annonce",
		},
	},
}
