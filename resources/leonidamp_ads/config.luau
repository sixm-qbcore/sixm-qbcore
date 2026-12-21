-- Settings of leonidamp_ads. `restart leonidamp_ads` after a change: the list of ads is empty then.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"

	price = 50, -- for an ad of a player. 0: free
	accounts = { "bank", "cash" }, -- where it is taken, tried in this order
	length = 150, -- characters in an ad
	gap = 20, -- seconds between two ads, whoever they are from
	most = 3, -- ads of one person, or of one company...
	minutes = 60, -- ...in this many minutes
	keep = 20, -- how many /ads shows, 60 at most

	color = { 214, 158, 46 }, -- behind the word "Ad", in the chat: {red, green, blue}, 0 to 255

	legacyAnnounce = false, -- use /announce only on standalone servers without moderation
	-- Who may speak for their company with /companyad: the name of the job, then the lowest
	-- grade, what the company pays each time, and the colour of its name.
	companies = {
		mechanic = { grade = 1, price = 20, color = { 240, 140, 60 } },
		taxi = { grade = 0, price = 20, color = { 250, 210, 70 } },
		cardealer = { grade = 0, price = 20, color = { 120, 200, 140 } },
		ambulance = { grade = 2, price = 0, color = { 240, 110, 110 } },
		police = { grade = 2, price = 0, color = { 110, 160, 250 } },
	},
	onDuty = true, -- only on duty

	-- Who may take any ad down: this staff group and the ones above it, and any group that
	-- has the permission. group = nil: only the permission.
	group = "mod",
	permission = "command.ads.remove",
	log = true, -- write each ad in the server's console
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpAd = "A small ad, to everyone, for {price}: /ad Red bicycle for sale",
		helpAdFree = "A small ad, to everyone: /ad Red bicycle for sale",
		helpAnnounce = "An ad in the name of your company",
		helpAds = "The last ads",

		tag = "Ad",
		author = "{name} (#{source})",
		reason = "Small ad",
		sent = "Your ad is out.",
		sentPaid = "Your ad is out, for {price}.",
		sentCompany = "The ad of {company} is out.",
		sentCompanyPaid = "The ad of {company} is out. The company paid {price}.",

		empty = "Write what it should say.",
		tooLong = "That is too long: {max} characters at most.",
		gap = "Somebody just put out an ad. Try again in {seconds} seconds.",
		tooMany = "{count} ads in {minutes} minutes is the most. The next one in {left} min.",
		noMoney = "An ad costs {price}. You don't have it.",
		companyPoor = "The company can't pay the {price}.",
		noCompany = "Your job has no ads of its own. Use /ad",
		lowGrade = "Your grade doesn't let you speak for {company}.",
		offDuty = "You are off duty.",
		unable = "You can't do that in your state.",
		failed = "That didn't work.",

		title = "Ads",
		none = "There are no ads.",
		justNow = "just now",
		minutesAgo = "{count} min",
		hoursAgo = "{count} h",
		reach = "Write to them: /w {source}",
		away = "They are not here now.",
		remove = "Take it down",
		removed = "The ad of {name} is off the list.",
		youRemoved = "The staff took your ad down.",
		already = "That ad is gone already.",
		notAllowed = "You are not allowed to do that.",
	},
	fr = {
		helpAd = "Une petite annonce, à tout le monde, pour {price} : /ad Vélo rouge à vendre",
		helpAdFree = "Une petite annonce, à tout le monde : /ad Vélo rouge à vendre",
		helpAnnounce = "Une annonce au nom de votre entreprise",
		helpAds = "Les dernières annonces",

		tag = "Annonce",
		author = "{name} (#{source})",
		reason = "Petite annonce",
		sent = "Votre annonce est passée.",
		sentPaid = "Votre annonce est passée, pour {price}.",
		sentCompany = "L'annonce de {company} est passée.",
		sentCompanyPaid = "L'annonce de {company} est passée. L'entreprise a payé {price}.",

		empty = "Écrivez ce qu'elle doit dire.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		gap = "Une annonce vient de passer. Réessayez dans {seconds} secondes.",
		tooMany = "{count} annonces en {minutes} minutes au plus. La prochaine dans {left} min.",
		noMoney = "Une annonce coûte {price}. Vous ne les avez pas.",
		companyPoor = "L'entreprise ne peut pas payer les {price}.",
		noCompany = "Votre métier n'a pas d'annonces à lui. Utilisez /ad",
		lowGrade = "Votre grade ne vous permet pas de parler pour {company}.",
		offDuty = "Vous n'êtes pas en service.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		failed = "Ça n'a pas marché.",

		title = "Annonces",
		none = "Il n'y a pas d'annonces.",
		justNow = "à l'instant",
		minutesAgo = "{count} min",
		hoursAgo = "{count} h",
		reach = "Lui écrire : /w {source}",
		away = "Cette personne n'est pas là.",
		remove = "La retirer",
		removed = "L'annonce de {name} n'est plus dans la liste.",
		youRemoved = "L'équipe a retiré votre annonce.",
		already = "Cette annonce n'y est déjà plus.",
		notAllowed = "Vous n'avez pas le droit de faire ça.",
	},
}
