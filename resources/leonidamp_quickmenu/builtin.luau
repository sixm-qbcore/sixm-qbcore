-- The lines that come with this resource, on both sides: the server decides who sees them, the game of the player
-- enters the command. Commands of other resources run only from the player's own game, as when they type them, so
-- each keeps its own checks. The server sends an id; the words of a command are only ever these.
--
-- needs: the command that must exist, and the resource it must belong to. `quick` is the core's own picker of the
-- people nearby: it asks who, and enters the command.
-- with: a resource that must run besides. boss: for the boss only. tied: only for somebody tied up with rope, who sees
-- nothing else. choose: what is asked first, from the lists in config.luau.
Builtin = {
	{ id = "rear", menu = "actions", icon = "car", order = 10, target = { resource = "leonidamp_carstorage", export = "openRear" } },
	{ id = "cabin", menu = "actions", icon = "toolbox", order = 11, target = { resource = "leonidamp_carstorage", export = "openCabin" } },
	{ id = "backpack", menu = "actions", icon = "bag", order = 12, target = { resource = "leonidamp_backpacks", export = "openMenu" } },
	{ id = "home", menu = "actions", icon = "home", order = 15, line = "home", needs = { "leonidamp_residence", "home" } },
	{ id = "givecash", menu = "actions", icon = "cash", order = 20, line = "quick givecash", needs = { "leonidamp_core", "givecash" } },
	{ id = "bills", menu = "actions", icon = "paper", order = 21, line = "bills", needs = { "leonidamp_bills", "bills" } },
	{ id = "taxi", menu = "actions", icon = "car", order = 22, line = "taxi", needs = { "leonidamp_taxi", "taxi" } },
	{ id = "emotes", menu = "actions", icon = "star", order = 30, line = "emotes", needs = { "leonidamp_emotes", "emotes" } },
	{ id = "work", menu = "actions", icon = "leaf", order = 31, line = "work", needs = { "leonidamp_farm", "work" } },
	{ id = "untie", menu = "actions", icon = "split", order = 32, line = "untie", needs = { "leonidamp_rope", "untie" } },
	{ id = "struggle", menu = "actions", icon = "rope", order = 33, tied = true, line = "struggle", needs = { "leonidamp_rope", "struggle" } },
	{ id = "jailtime", menu = "actions", icon = "clock", order = 80, line = "jailtime", needs = { "leonidamp_jail", "jailtime" } },

	{ id = "incidents", menu = "job", icon = "alert", order = 5, types = { "law", "medical" }, target = { resource = "leonidamp_incidents", export = "open" } },
	{ id = "cuff", menu = "job", icon = "cuffs", order = 10, types = { "law" }, line = "quick cuff", needs = { "leonidamp_jobs", "cuff" } },
	{ id = "uncuff", menu = "job", icon = "key", order = 11, types = { "law" }, line = "quick uncuff", needs = { "leonidamp_jobs", "uncuff" } },
	{ id = "search", menu = "job", icon = "pick", order = 12, types = { "law" }, line = "quick search", needs = { "leonidamp_jobs", "search" } },
	{ id = "fine", menu = "job", icon = "cash", order = 13, types = { "law" }, line = "quick fine", needs = { "leonidamp_jobs", "fine" } },
	{ id = "lead", menu = "job", icon = "person", order = 14, types = { "law" }, line = "lead", needs = { "leonidamp_jobs", "lead" } },
	{ id = "putin", menu = "job", icon = "car", order = 14, types = { "law" }, line = "quick putin", needs = { "leonidamp_jobs", "putin" } },
	{ id = "takeout", menu = "job", icon = "person", order = 15, types = { "law" }, line = "quick takeout", needs = { "leonidamp_jobs", "takeout" } },
	{ id = "licence", menu = "job", icon = "id", order = 16, types = { "law" }, minGrade = 1, line = "quick licence", needs = { "leonidamp_jobs", "licence" } },
	{ id = "jail", menu = "job", icon = "lock", order = 17, types = { "law" }, minGrade = 1, line = "jail", needs = { "leonidamp_jail", "jail" }, choose = "jail" },
	{ id = "checkrear", menu = "job", icon = "car", order = 18, types = { "law" }, target = { resource = "leonidamp_carstorage", export = "openRear" } },
	{ id = "checkcabin", menu = "job", icon = "toolbox", order = 19, types = { "law" }, target = { resource = "leonidamp_carstorage", export = "openCabin" } },
	{ id = "warrant", menu = "job", icon = "home", order = 20, types = { "law" }, minGrade = 2, line = "home", needs = { "leonidamp_residence", "home" } },
	{ id = "rescue", menu = "job", icon = "heart", order = 10, types = { "medical" }, line = "quick rescue", needs = { "leonidamp_jobs", "rescue" } },
	{ id = "homerescue", menu = "job", icon = "home", order = 12, types = { "medical" }, line = "home", needs = { "leonidamp_residence", "home" } },
	{ id = "treat", menu = "job", icon = "bandage", order = 11, types = { "medical" }, line = "quick treat", needs = { "leonidamp_jobs", "treat" } },
	{ id = "fares", menu = "job", icon = "car", order = 10, jobs = { "taxi" }, line = "fares", needs = { "leonidamp_taxi", "fares" } },
	{ id = "workshop", menu = "job", icon = "tool", order = 10, types = { "mechanic" }, line = "quick workshop", needs = { "leonidamp_core", "quick" }, with = "leonidamp_mechanic" },
	{ id = "bill", menu = "job", icon = "paper", order = 40, line = "bill", needs = { "leonidamp_bills", "bill" }, billing = true },
	{ id = "company", menu = "job", icon = "work", order = 50, duty = false, boss = true, line = "company", needs = { "leonidamp_society", "company" } },
	{ id = "duty", menu = "job", icon = "work", order = 90, duty = false, line = "duty", needs = { "leonidamp_jobs", "duty" } },
}
