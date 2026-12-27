-- /joinpolice: joins the police at its lowest grade, with the right "job.police" from Discord.
local RIGHT = "job.police"

LM.events.registerCommand("joinpolice", { help = "Join the police", playersOnly = true }, function(ctx)
	local player = ctx.player
	-- nil when they have the right, else the words that say what is missing.
	local why = LM.discord.missing(player, RIGHT)
	if why then
		return player:notify(why, "error")
	end
	if player:hasJob("police") then
		return player:notify("You are with the police already.")
	end
	local ok, reason = player:setJob("police", 0)
	if not ok then
		return player:notify("That didn't work: " .. tostring(reason), "error")
	end
	player:notify("Welcome to the police.", "success")
end)

-- Whoever loses the role later keeps the job: nothing here takes it away.
