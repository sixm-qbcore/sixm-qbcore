-- Settings of leonidamp_banking. `restart leonidamp_banking` after a change.

Config = {
	locale = nil, -- nil: the language of leonidamp_core. Or a table of Config.text below: "en", "fr"
	reach = 5, -- metres: someone who walks further away from the counter is done
	atmLimit = 2000, -- most per deposit or withdrawal at a cash machine (0: no limit)
	transferMax = 1000000, -- most per transfer (0: no limit)
	history = 20, -- movements shown
	dateFormat = "%d/%m %H:%M", -- "%m/%d %I:%M %p" for month first, 12 hours
	pause = 1, -- seconds between two operations of the same player
	-- The cash machines of the game's own world open the cash machine menu too. Needs a player's game that can say where
	-- they are (`atm.near`, not in build 196). "auto": only on a server that can switch the game's own cash machine off
	-- from here, so there is one bank and not two; elsewhere nothing changes. true: also on a server that can't, then set
	-- block_atms = true in server.toml. false: never, and the game's own are left as they are. The server only checks
	-- that the player stands near the point their game names.
	gameAtms = "auto",
	gameAtmReach = 2.5, -- metres between the player and that point
}

-- What players read. {words in braces} are filled in: keep them as they are.
Config.text = {
	en = {
		bank = "Bank",
		bankPrompt = "Open your account",
		atm = "Cash machine",
		atmPrompt = "Use the cash machine",
		balances = "Bank {bank}, cash {cash}",
		deposit = "Deposit",
		depositHelp = "From your pocket to the account",
		withdraw = "Withdraw",
		withdrawHelp = "From the account to your pocket",
		transfer = "Transfer",
		transferHelp = "To someone else's account",
		history = "Recent movements",
		upTo = "Up to {amount} at a time",
		amount = "Amount",
		to = "Their citizen ID",
		deposited = "{amount} paid in.",
		withdrawn = "{amount} taken out.",
		confirmTransfer = "Send {amount} to {name}?",
		sent = "{amount} sent to {name}.",
		received = "{name} sent you {amount}.",
		noCash = "You have no cash on you.",
		noBank = "Your account is empty.",
		noMovements = "Nothing yet",
		walkedAway = "You walked away.",
		slowDown = "One moment.",
		transferReason = "Transfer: {from} to {to}",
		depositReason = "Deposit",
		withdrawReason = "Withdrawal",
		-- The core's own reasons, as the list of movements shows them. One that
		-- isn't here is shown as it was written.
		movements = {
			["starting money"] = "Opening balance",
			salary = "Salary",
			["hospital bill"] = "Hospital bill",
			["company account"] = "Company account",
			unspecified = "Other",
		},
		-- Why the core said no.
		reasons = {
			not_enough_money = "There isn't enough money for that.",
			account_full = "That account can't hold any more.",
			invalid_amount = "That amount isn't valid.",
			same_person = "That is your own account.",
			not_found = "No account has that citizen ID.",
			offline = "They are not here any more.",
			timeout = "The bank didn't answer. Check your balance before trying again.",
			other = "That didn't work.",
		},
	},
	fr = {
		bank = "Banque",
		bankPrompt = "Ouvrir votre compte",
		atm = "Distributeur",
		atmPrompt = "Utiliser le distributeur",
		balances = "Banque {bank}, liquide {cash}",
		deposit = "Déposer",
		depositHelp = "De votre poche vers le compte",
		withdraw = "Retirer",
		withdrawHelp = "Du compte vers votre poche",
		transfer = "Virement",
		transferHelp = "Vers le compte de quelqu'un d'autre",
		history = "Derniers mouvements",
		upTo = "{amount} au plus à la fois",
		amount = "Montant",
		to = "Son numéro de citoyen",
		deposited = "{amount} déposés.",
		withdrawn = "{amount} retirés.",
		confirmTransfer = "Envoyer {amount} à {name} ?",
		sent = "{amount} envoyés à {name}.",
		received = "{name} vous a envoyé {amount}.",
		noCash = "Vous n'avez pas de liquide sur vous.",
		noBank = "Votre compte est vide.",
		noMovements = "Rien pour l'instant",
		walkedAway = "Vous vous êtes éloigné.",
		slowDown = "Un instant.",
		transferReason = "Virement : {from} à {to}",
		depositReason = "Dépôt",
		withdrawReason = "Retrait",
		movements = {
			["starting money"] = "Solde de départ",
			salary = "Salaire",
			["hospital bill"] = "Frais d'hôpital",
			["company account"] = "Compte d'entreprise",
			unspecified = "Autre",
		},
		reasons = {
			not_enough_money = "Il n'y a pas assez d'argent pour ça.",
			account_full = "Ce compte ne peut pas contenir plus.",
			invalid_amount = "Ce montant n'est pas valable.",
			same_person = "C'est votre propre compte.",
			not_found = "Aucun compte n'a ce numéro de citoyen.",
			offline = "Cette personne n'est plus là.",
			timeout = "La banque n'a pas répondu. Vérifiez votre solde avant de réessayer.",
			other = "Ça n'a pas marché.",
		},
	},
}
