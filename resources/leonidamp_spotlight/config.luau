-- Settings of leonidamp_spotlight. `restart leonidamp_spotlight` after a change.
-- Players' games receive this file: nothing secret belongs here.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reduceMotion = false, -- true: nothing slides, for everybody. A player's own system setting counts either way

	-- The mouse. false: the camera stays free, a click takes the chosen line, and a right click brings the pointer for
	-- those who would rather point. true: the pointer comes by itself once they look at something for a quarter of a second.
	pointer = false,

	-- Who may use Focus in a state in which hands are not free. The server asks this again at every pick.
	allow = { down = false, cuffed = false, jailed = false },

	-- Metres added when the server measures a pick: the last place it heard of is a moment old.
	slack = 1.5,
	pause = 0.4, -- seconds between two picks of one player

	mostPerResource = 512, -- things one resource may add
	most = 4096, -- things all of them may add
	mostModels = 24, -- different models of objects: the game looks for each of them, and for 32 at most

	-- Built-in lines to leave out: { fine = true }. Those of vehicles and people by their id in builtin.luau, those of
	-- places by the type of the place, as in /place: { clothing = true }
	hide = {},

	-- The cash machines of the game's own world, by model. They answer only while leonidamp_banking has them
	-- (gameAtms in its config).
	machines = { "12a9c71ef5a236f6", "b04dc47d9f146a23", "be6c72b30fb3c7ad" },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		old = "Focus needs a newer version of LeonidaMP. The prompts and menus work as before.",
		pick = "Choose this",
		failed = "That isn't available right now.",
		far = "That is too far away.", changed = "That is no longer available to you.", unable = "You can't do that right now.",
		person = "Person", vehicle = "Vehicle", thing = "Here", machine = "Cash machine",
		useMachine = "Use the cash machine",
		rear = "Open the rear storage", keys = "Lend or take back a key",
		givecash = "Give cash", untie = "Untie",
		cuff = "Handcuff", uncuff = "Remove handcuffs", search = "Search", fine = "Fine",
		lead = "Lead or let go", putin = "Put in a vehicle", takeout = "Take out of the vehicle", licence = "Licences",
		rescue = "Revive", treat = "Treat", homerescue = "Open for a rescue",
		amount = "Amount", sure = "{what}: {amount}?",
		give = "Give", revoke = "Remove", which = "Which one?",
		driver = "Driver", bike = "Bike", truck = "Truck", weapon = "Weapon",
	},
	fr = {
		old = "Focus demande une version plus récente de LeonidaMP. Les invites et les menus marchent comme avant.",
		pick = "Choisir",
		failed = "Ce n'est pas disponible pour l'instant.",
		far = "C'est trop loin.", changed = "Cela ne vous est plus accessible.", unable = "Vous ne pouvez pas faire ça maintenant.",
		person = "Personne", vehicle = "Véhicule", thing = "Ici", machine = "Distributeur",
		useMachine = "Utiliser le distributeur",
		rear = "Ouvrir le rangement arrière", keys = "Prêter ou reprendre une clé",
		givecash = "Donner du liquide", untie = "Détacher",
		cuff = "Menotter", uncuff = "Retirer les menottes", search = "Fouiller", fine = "Mettre une amende",
		lead = "Emmener ou lâcher", putin = "Faire monter en voiture", takeout = "Faire descendre du véhicule", licence = "Permis",
		rescue = "Réanimer", treat = "Soigner", homerescue = "Ouvrir pour secourir",
		amount = "Montant", sure = "{what} : {amount} ?",
		give = "Donner", revoke = "Retirer", which = "Lequel ?",
		driver = "Voiture", bike = "Moto", truck = "Camion", weapon = "Arme",
	},
}
