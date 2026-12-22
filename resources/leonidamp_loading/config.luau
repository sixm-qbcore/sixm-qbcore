-- Settings of leonidamp_loading. `restart leonidamp_loading` after a change: players see it the next
-- time they join.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	name = "LeonidaMP", -- your server's name, in large letters. 60 characters at most

	-- WHAT SHOWS ------------------------------------------------------------------------------
	show = "both", -- "logo": the logo, without the clip. "clip": the clip, without the logo. "both"
	waves = true, -- the logo in a circle, with the waves of the song around it. false: the logo as it is
	loadingLine = false, -- the word "Loading" too, until the game is ready. The steps say it already
	buttons = true, -- pause, mute and volume, bottom right. false: none; the keys still work

	-- Files of this folder that resource.toml's `files` lists too, or "" for none. The clip plays
	-- without its own sound. With none of them, and no clip in parts (tools/loading-clip.mjs),
	-- there is no loading screen.
	logo = "ui/leonidamp.webp", -- LeonidaMP's. Or yours: "media/logo.png"
	video = "", -- "media/clip.webm"
	music = "", -- "media/song.ogg"

	-- HOW IT LOOKS. Colours are written "#rrggbb"; sizes are 1 for the usual one, 2 for double ---
	accent = nil, -- the bands, the step being waited for and the waves. nil: the colour of the server, from leonidamp_core
	background = nil, -- behind it all without a clip. nil: LeonidaMP's, dark or light as the player's system.
	-- Or one to three colours, from the middle to the edges: { "#1c1c1f", "#101012", "#0b0b0c" }
	logoSize = 1, -- 0.2 to 3
	circleSize = 1, -- 0.4 to 2
	circleColour = "#101012", -- inside the circle, behind the logo
	waveColours = nil, -- four, from the outside to the inside: { "#4a4d8f", "#c2557d", "#f29cbd", "#ffffff" }.
	-- nil: made from the accent
	waveHeight = 1, -- how far the waves reach, 0 to 3
	pulse = 1, -- how much the logo moves to the bass, 0 (still) to 3
	fit = "cover", -- "cover": the clip fills the screen, its edges cut. "contain": all of it, with bars
	dim = 0.2, -- how much darker the clip is, from 0 to 1, so that the words read on it

	-- HOW IT SOUNDS ---------------------------------------------------------------------------
	volume = 0.5, -- of the song, from 0 to 1, the first time; each player's own after that
	quiet = 300, -- metres above the street the camera waits while the screen shows, so that the
	-- game's people and cars aren't heard under the song: no script can mute the game. 0: heard

	-- GOING IN --------------------------------------------------------------------------------
	countdown = 0, -- 0: the screen stays, in a loop, until the player presses Enter. More: it goes by
	-- itself that many seconds after the game is ready, and a button lets them keep watching
	alone = 1.5, -- seconds the logo stays after the game is ready when there is no clip and no song,
	-- before it goes by itself, 0 to 60
	arrive = 5, -- seconds from Enter to the game, in one shot: the clip dissolves, the music drifts
	-- off, the camera comes down from above. 10 at most; 0: a short fade
	bars = true, -- a thin line at the top and the bottom
	most = 120, -- seconds at most before the way in shows, even if the game hasn't said it is ready. It says so (`late`)
	giveUp = 150, -- seconds at most the screen stays while the game isn't ready. Then it goes by itself, the player
	-- reads `gaveUp` below and which step never came, and the server's console says who and why. Always at least 15 after `most`. 0: never
}

-- What players read: the words in the corner, and the tooltips of the buttons.
Config.text = {
	en = {
		loading = "Loading", -- with loadingLine
		ready = "Ready",
		enter = "Enter",
		keep = "Keep watching, in a loop", -- the loop button's tooltip
		play = "Play",
		pause = "Pause",
		mute = "Mute",
		unmute = "Sound on",
		volume = "Volume",
		sound = "Click for sound",
		gaveUp = "The server didn't finish loading for you. Try to join again, and tell its staff if it goes on.",
		late = "This takes longer than usual", -- after `most`, with the word Enter
		failed = "Not loaded", -- after `giveUp`, with the step that never came
		tip = "Tip",
		-- What the player waits for, in this order. Each is ticked off once it has really happened.
		stepCore = "Starting the city",
		stepServer = "Asking the server",
		stepCharacters = "Fetching your characters",
		-- Shown one after the other while it loads. Yours, as many as you like; { }: none.
		tips = {
			"Press T to talk to those near you. A line that starts with / is a command.",
			"/me shows those nearby what your character does. /do says what can be seen or heard.",
			"/help lists the commands you may use.",
		},
	},
	fr = {
		loading = "Chargement",
		ready = "Prêt",
		enter = "Entrer",
		keep = "Continuer à regarder, en boucle",
		play = "Lecture",
		pause = "Pause",
		mute = "Couper le son",
		unmute = "Remettre le son",
		volume = "Volume",
		sound = "Cliquez pour le son",
		gaveUp = "Le serveur n'a pas fini de charger pour vous. Reconnectez-vous, et prévenez l'équipe si cela continue.",
		late = "C'est plus long que d'habitude",
		failed = "Chargement interrompu",
		tip = "Astuce",
		stepCore = "Démarrage de la ville",
		stepServer = "Réponse du serveur",
		stepCharacters = "Chargement de vos personnages",
		tips = {
			"Appuyez sur T pour parler à ceux qui sont autour. Une ligne qui commence par / est une commande.",
			"/me montre à ceux qui sont autour ce que fait votre personnage. /do dit ce qu'on peut voir ou entendre.",
			"/help donne la liste des commandes que vous pouvez utiliser.",
		},
	},
}
