-- LeonidaMP Staff settings. `restart leonidamp_staff` after a change.

Config = {
	serverName = "LeonidaMP", -- your server's name, in ban messages, notices and the Overview

	commands = { "staff", "ssm" },

	theme = "crimson", -- the panel's look until a staff member picks one: "crimson", "command", "mono" or "auto"
	maxPlayers = 32, -- shown on the Overview only (server.toml max_players)

	warnings = { limit = 3, days = 7 }, -- this many warnings in this many days kicks them
	durations = { 1, 6, 24, 72, 168, 720 }, -- ban lengths offered, in hours (Permanent too for who may)

	keep = { logs = 500, seen = 500, notes = 50, warnings = 50 },

	-- Resources shown on the Server page besides those with commands (LeonidaMP has no full list).
	watchResources = { "leonidamp_core", "leonidamp_banking", "leonidamp_report" },

	-- Resources the panel never stops (restart still works).
	protected = { "leonidamp_staff", "leonidamp_core", "leonidamp_character", "leonidamp_chat", "leonidamp_id", "chat", "voice" },

	-- What each staff group (LeonidaMP's, or standaloneGroups) may do in the panel. A group has everything of the groups before it.
	-- The server's own admins (admins.txt) and the group "owner" have all of it. A permission can also be
	-- given one by one in leonidamp_core/config/permissions.luau as "lmstaff.<name>" (e.g. "lmstaff.bans.perm").
	ranks = {
		helper = {
			"panel", "players.view", "players.teleport", "players.revive", "players.message", "players.notes",
			"players.warn", "logs.view", "tools.teleport", "reports.handle",
		},
		mod = {
			"players.freeze", "players.slap", "players.kick", "bans.view", "bans.temp", "bans.offline",
			"rp.view", "tools.noclip", "tools.godmode", "tools.vehicles", "server.announce", "server.cleanup",
		},
		admin = {
			"bans.perm", "bans.edit", "bans.remove", "rp.money", "rp.items", "rp.job", "players.identifiers",
			"server.world", "server.bringall", "server.resources", "audit.view", "access.manage",
		},
	},
	order = { "helper", "mod", "admin" }, -- the groups above, lowest first

	-- Server administrators remain managed separately.
	serverAdminGroups = {},

	-- Reports. LeonidaMP Staff has its own: /staffreport for players, the Reports tab for staff (permission reports.handle).
	-- With leonidamp_staff_reports running, LeonidaMP Staff uses that instead (its menu on /staffreport, its reports in the tab).
	reports = {
		command = "staffreport", -- false: no /staffreport from LeonidaMP Staff
		categories = { "Player", "Bug", "Help", "Other" },
		cooldown = 60, -- seconds between two reports of one player
		maxOpen = 3, -- open reports one player may have
		minText = 5,
		maxText = 600,
		keep = 300, -- reports kept (solved ones go first)
		useExternalReports = false, -- false: always LeonidaMP Staff's own, even with leonidamp_staff_reports running
	},
}
