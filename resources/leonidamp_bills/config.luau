-- Settings of leonidamp_bills. `restart leonidamp_bills` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 4, -- metres between the two people
	min = 1, -- the smallest bill
	length = 40, -- characters of what it is for
	accounts = { "cash", "bank" }, -- what a bill can be paid from
	shareAccount = "bank", -- where the writer's share goes
	wait = 60, -- seconds someone has to answer. No answer is a no
	pause = 15, -- seconds between two bills by the same person
	refusedPause = 300, -- seconds before the same person can bill someone who said no
	open = 3, -- unpaid bills one person can have from one company
	written = 20, -- unpaid bills one person can have written
	keepDays = 60, -- an unpaid bill is forgotten after that. 0: never
}

-- Who writes bills: jobs of leonidamp_core/config/jobs.luau with `society = true`.
-- max: the largest bill. grade: the lowest grade that may, 0 unless given. share: percent of
-- it for who wrote it, 0 unless given. refuse = false: nobody can say no to it.
-- menu = false: no line to write a bill in the quick menu and the phone of that job; /bill still works. For police who
-- should use Fine there, say.
-- A fine that is paid on the spot is /fine of leonidamp_jobs. A bill by the police is for someone
-- who has to pay, and can't or won't do it now.
Config.jobs = {
	ambulance = { max = 5000 },
	mechanic = { max = 10000, share = 20 },
	taxi = { max = 1000, share = 50 },
	cardealer = { max = 1000000, share = 5 }, -- a vehicle with its margin has to fit
	police = { max = 10000, grade = 1, refuse = false },
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		helpBill = "Give a bill to someone near you, for your company",
		helpBills = "Your unpaid bills, and those you wrote",

		notYourJob = "Your job doesn't write bills.",
		offDuty = "You are off duty.",
		lowGrade = "Your grade doesn't allow that.",
		noCompany = "Your company has no account: tell the owner of the server.",
		unable = "You can't do that in your state.",
		nobodyNear = "Nobody is near you.",
		tooFar = "{name} is too far away.",
		isDown = "{name} is down.",
		slowDown = "One moment.",
		busy = "Somebody is giving {name} a bill already.",
		saidNo = "{name} has just refused a bill of yours. Wait a while.",
		tooMany = "{name} has {count} unpaid bills from your company. That is enough.",
		youTooMany = "{count} of your bills aren't paid yet. Cancel some first: /bills",
		noReason = "Say what it is for.",
		notReady = "Bills don't work right now.",

		form = "A bill",
		write = "Write a bill",
		who = "For",
		amount = "Amount",
		what = "What for",

		billTitle = "Bill: {amount}",
		billFrom = "{what}. {name}, {company}",
		payWith = { cash = "Pay in cash", bank = "Pay by bank" },
		later = "Pay later",
		laterHelp = "It stays in /bills",
		refuse = "Refuse",
		asked = "{name} has your bill in front of them.",
		refused = "{name} refuses the bill.",
		youRefused = "You refused the bill.",
		youKept = "The bill waits for you: /bills",
		kept = "{name} will pay later.",
		paid = "{name} paid {amount}.",
		youPaid = "You paid {amount} to {company}.",
		earned = "Your share of a bill: {amount}",
		unsure = "No answer about your payment yet. The bill settles by itself in a moment.",

		title = "Bills",
		toPay = "To pay: {amount}",
		nothing = "You have no bills.",
		owedCompany = "Owed to the company",
		owedYou = "Bills you wrote",
		being = "Being paid",
		today = "today",
		days = "{count} days ago",
		cancel = "Cancel this bill",
		cancelHelp = "{name} won't have to pay it",
		cancelled = "The bill is cancelled.",
		youCancelled = "{company} cancelled a bill of yours: {amount}, {what}",
		gone = "That bill is paid or cancelled.",
		waiting = "You have unpaid bills: {count}, {amount} in all. /bills",

		payReason = "Bill {id}: {what}",
		shareReason = "Share of bill {id}",

		reasons = {
			not_enough_money = "There isn't enough money on that account.",
			account_full = "The company can't hold more money.",
			other = "That didn't work.",
		},
	},
	fr = {
		helpBill = "Donner une facture à quelqu'un près de vous, pour votre entreprise",
		helpBills = "Vos factures à payer, et celles que vous avez faites",

		notYourJob = "Votre métier ne fait pas de factures.",
		offDuty = "Vous n'êtes pas en service.",
		lowGrade = "Votre grade ne le permet pas.",
		noCompany = "Votre entreprise n'a pas de compte : dites-le au propriétaire du serveur.",
		unable = "Vous ne pouvez pas faire ça dans votre état.",
		nobodyNear = "Il n'y a personne près de vous.",
		tooFar = "{name} est trop loin.",
		isDown = "{name} est à terre.",
		slowDown = "Un instant.",
		busy = "Quelqu'un donne déjà une facture à {name}.",
		saidNo = "{name} vient de refuser une facture de votre part. Attendez un peu.",
		tooMany = "{name} a {count} factures impayées de votre entreprise. C'est assez.",
		youTooMany = "{count} de vos factures ne sont pas encore payées. Annulez-en d'abord : /bills",
		noReason = "Dites pour quoi.",
		notReady = "Les factures ne marchent pas pour l'instant.",

		form = "Une facture",
		write = "Rédiger une facture",
		who = "Pour",
		amount = "Montant",
		what = "Motif",

		billTitle = "Facture : {amount}",
		billFrom = "{what}. {name}, {company}",
		payWith = { cash = "Payer en liquide", bank = "Payer par la banque" },
		later = "Payer plus tard",
		laterHelp = "Elle reste dans /bills",
		refuse = "Refuser",
		asked = "{name} a votre facture sous les yeux.",
		refused = "{name} refuse la facture.",
		youRefused = "Vous avez refusé la facture.",
		youKept = "La facture vous attend : /bills",
		kept = "{name} paiera plus tard.",
		paid = "{name} a payé {amount}.",
		youPaid = "Vous avez payé {amount} à {company}.",
		earned = "Votre part d'une facture : {amount}",
		unsure = "Pas encore de réponse pour votre paiement. La facture se réglera toute seule dans un moment.",

		title = "Factures",
		toPay = "À payer : {amount}",
		nothing = "Vous n'avez pas de factures.",
		owedCompany = "Dû à l'entreprise",
		owedYou = "Factures que vous avez faites",
		being = "En cours de paiement",
		today = "aujourd'hui",
		days = "il y a {count} jours",
		cancel = "Annuler cette facture",
		cancelHelp = "{name} n'aura pas à la payer",
		cancelled = "La facture est annulée.",
		youCancelled = "{company} a annulé une de vos factures : {amount}, {what}",
		gone = "Cette facture est payée ou annulée.",
		waiting = "Vous avez des factures impayées : {count}, {amount} en tout. /bills",

		payReason = "Facture {id} : {what}",
		shareReason = "Part de la facture {id}",

		reasons = {
			not_enough_money = "Il n'y a pas assez d'argent sur ce compte.",
			account_full = "L'entreprise ne peut pas recevoir plus d'argent.",
			other = "Ça n'a pas marché.",
		},
	},
}
