-- /shout <text>: a message to everybody, for one Discord role. Without the framework, only with what the server itself has.
local ROLE = "123456789012345678" -- in Discord: Developer Mode on, right click on the role, Copy ID

register_command("shout", function(source, words)
	-- From the server's console (0) it always works.
	if source ~= 0 and call("leonidamp_discord", "HasDiscordRole", source, ROLE) ~= true then
		return notice(source, "You need a role in our Discord for this.")
	end
	local text = table.concat(words, " "):sub(1, 200)
	if text == "" then
		return
	end
	for _, p in players() do
		notice(p.id, text)
	end
end)
