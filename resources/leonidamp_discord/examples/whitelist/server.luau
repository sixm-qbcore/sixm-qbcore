-- Only these Discord accounts may join. For a whitelist by role you need no script: [discord.whitelist] in server.toml.
local MAY_JOIN = {
	["123456789012345678"] = true, -- a comment on who it is
}

-- `discord` is there only when the website has vouched for this very connection. A game can't make it up.
on("player_connecting", function(p)
	if not p.discord then
		return false, "Sign in with Discord in the LeonidaMP launcher, then join again."
	end
	if not MAY_JOIN[p.discord] then
		return false, "You are not on the list of this server."
	end
	return -- nothing: they may join
end)
