-- Settings of leonidamp_loading. `restart leonidamp_loading` after a change: players see it the next
-- time they join.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- WHAT SHOWS ------------------------------------------------------------------------------
	show = "both", -- "logo": the logo, without the clip. "clip": the clip, without the logo. "both"
	waves = true, -- the logo in a circle, with the waves of the song around it. false: the logo as it is
	loadingLine = false, -- a small "Loading" bottom left too, until the game is ready. The logo says it already
	buttons = true, -- pause, mute and volume, bottom right. false: none; the keys still work

	-- Files of this folder that resource.toml's `files` lists too, or "" for none. The clip plays
	-- without its own sound. With none of them, and no clip in parts (tools/loading-clip.mjs),
	-- there is no loading screen.
	logo = "ui/leonidamp.webp", -- LeonidaMP's. Or yours: "media/logo.png"
	video = "", -- "media/clip.webm"
	music = "", -- "media/song.ogg"

	-- HOW IT LOOKS. Colours are written "#rrggbb"; sizes are 1 for the usual one, 2 for double ---
	accent = nil, -- the dot, the word Enter and the waves. nil: the colour of the server, from leonidamp_core
	background = { "#343765", "#2b2d52", "#15162b" }, -- behind the logo without a clip, from the middle
	-- to the edges: one to three colours
	logoSize = 1, -- 0.2 to 3
	circleSize = 1, -- 0.4 to 2
	circleColour = "#15162b", -- inside the circle, behind the logo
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
	bars = true, -- film bars at the top and the bottom meanwhile
	most = 120, -- seconds at most before the way in shows, even if the game hasn't said it is ready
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
	},
}
