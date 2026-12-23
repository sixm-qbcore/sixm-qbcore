-- For a config.luau from an earlier version: what has come since. Change config.luau, not this file.
Config = Config or {}
for key, value in {
	ring = 25, contacts = 100, groups = 10, members = 24, message = 300, photos = 24, days = 30, transfer = 250000, share = 4,
	look = {}, show = "game", off = {},
} do
	if Config[key] == nil then Config[key] = value end
end
for key, value in { theme = "dark", wall = "leonida", side = "right", size = 1, tile = 1 } do
	if Config.look[key] == nil then Config.look[key] = value end
end
