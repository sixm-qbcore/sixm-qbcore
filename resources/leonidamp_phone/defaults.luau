-- For a config.luau from an earlier version: what has come since. Change config.luau, not this file.
Config = Config or {}
for key, value in {
	ring = 25, contacts = 100, groups = 10, members = 24, message = 300, photos = 24, days = 30, transfer = 250000, share = 4,
	look = { theme = "dark", wall = "leonida", side = "right" }, show = "game", off = {},
} do
	if Config[key] == nil then Config[key] = value end
end
