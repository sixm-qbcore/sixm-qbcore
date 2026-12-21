-- Staff groups, lowest first. A group has the permissions of those below it.
-- "command.*" covers commands. Menu actions have separate grants:
-- admin.kick, admin.world and admin.log. Scripts can ask for any name:
-- player:can("police.armoury").
-- The server's own admins (admins.txt) always have the last group.

Config.groups = {
	{ name = "user", label = "Player", permissions = {} },
	{
		name = "helper",
		label = "Helper",
		permissions = { "command.playerinfo", "command.revive", "command.heal", "command.tpto", "command.admin" },
	},
	{
		name = "mod",
		label = "Moderator",
		permissions = { "command.wp", "command.tpcoords", "command.repair", "command.tphere", "command.broadcast", "command.openinv", "command.vehicleinfo", "command.impound", "command.dv", "command.freeze", "command.dm" },
	},
	{
		name = "admin",
		label = "Admin",
		permissions = { "command.*", "admin.*" },
	},
	{ name = "owner", label = "Owner", permissions = { "*" } },
}
