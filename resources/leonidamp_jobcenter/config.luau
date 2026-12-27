-- Settings of leonidamp_jobcenter. `restart leonidamp_jobcenter` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	jobless = { name = "unemployed", grade = 0 }, -- what someone who resigns becomes
	reach = 4, -- metres: someone who walks further away is done
	pause = 300, -- seconds between two changes of job of the same character, here. Resigning is free
	command = "applications", -- opens them for a boss from anywhere; nil: only in the job center

	length = 300, -- characters in an application, or in the line of a company
	applications = 3, -- one person can wait for answers from this many companies
	perCompany = 30, -- applications one company can have at once
	days = 14, -- an application nobody answered is forgotten after this, and so is an offer not taken
}

-- The jobs shown here, in this order: names of leonidamp_core/config/jobs.luau.
-- open = true: anyone takes it, at `grade` (0 unless given), as long as nobody is its boss. When someone
-- gets a grade with `isBoss`, the job is theirs: one applies, as for the others, until they leave.
-- about: what players read under it, or a table by language.
-- requires: a right of [discord.permissions] in server.toml, needed to apply and to start, such as "job.police".
-- Without it as today. Whoever has the job keeps it when they lose the right.
Config.jobs = {
	{ name = "fisher", open = true, about = { en = "Catch fish and sell them at the market", fr = "Pêcher et vendre au marché" } },
	{ name = "courier", open = true, about = { en = "Take parcels from the depot to their doors", fr = "Porter les colis du dépôt à leur adresse" } },
	{ name = "taxi", open = true, about = { en = "Drive people where they want to go", fr = "Conduire les gens où ils veulent" } },
	{ name = "mechanic", about = { en = "Repair vehicles at a workshop", fr = "Réparer les véhicules à l'atelier" } },
	{ name = "cardealer", about = { en = "Sell vehicles", fr = "Vendre des véhicules" } },
	{ name = "police", about = { en = "Keep the law", fr = "Faire respecter la loi" } },
	{ name = "ambulance", about = { en = "Save lives", fr = "Sauver des vies" } },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		center = "Job center",
		centerPrompt = "Look for work",
		commandHelp = "The applications to your company (for its boss)",
		now = "You work as: {job}",
		public = "Public jobs",
		private = "Companies that hire",
		pay = "{amount} per paycheck",
		take = "Take this job",
		takeConfirm = "You will leave your job: {job}. Are you sure?",
		taken = "You work as {job} now. Type /duty to start.",
		resign = "Leave my job",
		resignConfirm = "Leave your job: {job}?",
		resigned = "You have no job any more.",
		mine = "This is your job",
		apply = "Apply",
		applyText = "Say who you are and why you want to work here",
		applied = "Your application went to {job}. You will be told.",
		waiting = "You applied. They have not answered yet.",
		withdraw = "Take back my application",
		withdrawn = "Your application to {job} is taken back.",
		accepted = "They want you. Start now",
		acceptedNews = "{job} wants to hire you! Come to the job center to start.",
		refusedNews = "{job} did not keep your application.",
		closed = "They are not hiring now.",
		noBoss = "Nobody runs it yet. Ask the staff.",
		full = "They have too many applications. Try again later.",
		tooMany = "You wait for answers from {count} companies already.",
		tooLong = "That is too long: {max} characters at most.",
		slowDown = "You changed jobs a moment ago. Try again in {minutes} min.",
		walkedAway = "You walked away.",

		-- For a boss
		company = "My company: {job}",
		newOne = "{name} applied to your company.",
		pending = "Applications to your company: {count}. See /{command}",
		none = "No application.",
		applicants = "Applications",
		accept = "Hire as {grade}",
		refuse = "Refuse",
		hired = "{name} was told. They start when they come to the job center.",
		refused = "You refused {name}.",
		offered = "Accepted, has not started",
		hiring = "We are hiring",
		notHiring = "We are not hiring",
		line = "What people read about us",
		lineSaved = "Changed.",
		notBoss = "Only the boss of a company can do that.",
		gone = "That application is gone.",
		failed = "That didn't work.",
	},
	fr = {
		center = "Pôle emploi",
		centerPrompt = "Chercher du travail",
		commandHelp = "Les candidatures pour votre entreprise (pour son patron)",
		now = "Votre métier : {job}",
		public = "Métiers publics",
		private = "Entreprises qui recrutent",
		pay = "{amount} par paie",
		take = "Prendre ce travail",
		takeConfirm = "Vous allez quitter votre travail : {job}. C'est sûr ?",
		taken = "Vous travaillez maintenant comme {job}. Tapez /duty pour commencer.",
		resign = "Quitter mon travail",
		resignConfirm = "Quitter votre travail : {job} ?",
		resigned = "Vous n'avez plus de travail.",
		mine = "C'est votre travail",
		apply = "Postuler",
		applyText = "Dites qui vous êtes et pourquoi vous voulez travailler ici",
		applied = "Votre candidature est partie chez {job}. Vous serez prévenu.",
		waiting = "Vous avez postulé. Pas encore de réponse.",
		withdraw = "Retirer ma candidature",
		withdrawn = "Votre candidature chez {job} est retirée.",
		accepted = "Vous êtes pris. Commencer maintenant",
		acceptedNews = "{job} veut vous embaucher ! Passez au pôle emploi pour commencer.",
		refusedNews = "{job} n'a pas retenu votre candidature.",
		closed = "Cette entreprise ne recrute pas en ce moment.",
		noBoss = "Personne ne la dirige encore. Demandez au staff.",
		full = "Cette entreprise a trop de candidatures. Réessayez plus tard.",
		tooMany = "Vous attendez déjà la réponse de {count} entreprises.",
		tooLong = "C'est trop long : {max} caractères au plus.",
		slowDown = "Vous venez de changer de travail. Réessayez dans {minutes} min.",
		walkedAway = "Vous vous êtes éloigné.",

		company = "Mon entreprise : {job}",
		newOne = "{name} a postulé dans votre entreprise.",
		pending = "Candidatures pour votre entreprise : {count}. Voir /{command}",
		none = "Aucune candidature.",
		applicants = "Candidatures",
		accept = "Embaucher comme {grade}",
		refuse = "Refuser",
		hired = "{name} est prévenu. Le travail commence à son passage au pôle emploi.",
		refused = "Vous avez refusé {name}.",
		offered = "Accepté, n'a pas commencé",
		hiring = "Nous recrutons",
		notHiring = "Nous ne recrutons pas",
		line = "Ce que les gens lisent sur nous",
		lineSaved = "C'est changé.",
		notBoss = "Seul le patron d'une entreprise peut faire ça.",
		gone = "Cette candidature n'est plus là.",
		failed = "Ça n'a pas marché.",
	},
}
