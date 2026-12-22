-- Settings of leonidamp_character. `restart leonidamp_character` after a change. Players never receive this file.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	-- A new character whose look is "Your own face" (leonidamp_core/config/models.luau) starts here.
	-- false: only staff open it, with /face.
	onCreate = true,

	-- true: every player makes a face of their own. A character with a ready-made look comes to the screen the next time
	-- they play, once, and leaves it with a face. The page for a new character still offers the ready-made looks, which
	-- then last until this screen. false: only who chose "Your own face".
	everyone = false,

	drop = {}, -- pieces nobody may choose, by their hash: { ["c83bab95"] = true }
}

Config.text = {
	en = {
		title = "New character", ready = "Enter the city", keep = "Keep this face", old = "Your version of LeonidaMP can't make faces yet.",
		leave = "Leave", pay = "Pay {price}", bought = "Clothes", poor = "You don't have enough money.", saved = "It's you.", failed = "That didn't work. Try again in a moment.", command = "Opens the character screen for a player",
		face = "Face", skin = "Skin", hair = "Hair", haircolor = "Hair colour", brows = "Eyebrows", browscolor = "Eyebrow colour", beard = "Beard", beardcolor = "Beard colour",
		makeup = "Make-up", lips = "Lips", liner = "Eyeliner", shadow = "Eyeshadow", blush = "Blush", body = "Body", weight = "Weight", muscle = "Muscle", shoulders = "Shoulders", chest = "Chest", lift = "Chest height", belly = "Belly", arms = "Arms", forearms = "Forearms", hips = "Hips", butt = "Bottom", thighs = "Thighs", calves = "Calves",
		tattoos = "Tattoos", tattooneck = "Neck", tattooleft = "Left arm", tattooright = "Right arm", tattoohandl = "Left hand", tattoohandr = "Right hand", tattoochest = "Chest", tattooback = "Back", tattoolegl = "Left leg", tattoolegr = "Right leg",
		outfit = "Outfit", top = "Top", jacket = "Jacket", dress = "One-piece", legs = "Trousers", shoes = "Shoes", gloves = "Gloves",
		extras = "Extras", hat = "Hat", glasses = "Glasses", mask = "Mask", neck = "Necklace", piercing = "Piercing", watch = "Watch", bracelet = "Bracelet", ring = "Ring", nails = "Nails", toenails = "Toenails",
		page = {},
	},
	fr = {
		title = "Nouveau personnage", ready = "Entrer en ville", keep = "Garder ce visage", old = "Ta version de LeonidaMP ne sait pas encore faire de visages.",
		leave = "Sortir", pay = "Payer {price}", bought = "Vêtements", poor = "Tu n'as pas assez d'argent.", saved = "C'est bien toi.", failed = "Ça n'a pas marché. Réessaie dans un instant.", command = "Ouvre l'écran du personnage pour un joueur",
		face = "Visage", skin = "Peau", hair = "Cheveux", haircolor = "Couleur des cheveux", brows = "Sourcils", browscolor = "Couleur des sourcils", beard = "Barbe", beardcolor = "Couleur de la barbe",
		makeup = "Maquillage", lips = "Lèvres", liner = "Eye-liner", shadow = "Fard à paupières", blush = "Blush", body = "Corps", weight = "Poids", muscle = "Muscles", shoulders = "Épaules", chest = "Poitrine", lift = "Hauteur de poitrine", belly = "Ventre", arms = "Bras", forearms = "Avant-bras", hips = "Hanches", butt = "Fessier", thighs = "Cuisses", calves = "Mollets",
		tattoos = "Tatouages", tattooneck = "Cou", tattooleft = "Bras gauche", tattooright = "Bras droit", tattoohandl = "Main gauche", tattoohandr = "Main droite", tattoochest = "Torse", tattooback = "Dos", tattoolegl = "Jambe gauche", tattoolegr = "Jambe droite",
		outfit = "Tenue", top = "Haut", jacket = "Veste", dress = "Une pièce", legs = "Bas", shoes = "Chaussures", gloves = "Gants",
		extras = "Accessoires", hat = "Chapeau", glasses = "Lunettes", mask = "Masque", neck = "Collier", piercing = "Piercing", watch = "Montre", bracelet = "Bracelet", ring = "Bague", nails = "Ongles", toenails = "Ongles des pieds",
		page = {
			all = "Tous", none = "Aucun", undo = "Annuler", random = "Au hasard", before = "Avant", turn = "Tourner", zoom = "Zoomer", drag = "Glisser", wheel = "Molette",
			shaping = "Le visage prend forme", coloring = "La couleur prend", step = "{n} sur {max}", variant = "Coloris", natural = "Naturel", less = "Moins", more = "Plus", tag_young = "Jeune", tag_adult = "Adulte", tag_old = "Âgé",
		},
	},
}
