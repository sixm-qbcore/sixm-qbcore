-- /eventmenu: heals people, for whoever has the right "staff.events" from Discord.
local RIGHT = "staff.events"

local function allowed(player): boolean
	local why = LM.discord.missing(player, RIGHT)
	if why then
		player:notify(why, "error")
	end
	return why == nil
end

LM.events.registerCommand("eventmenu", { help = "The menu of the event team", playersOnly = true }, function(ctx)
	local player = ctx.player
	if not allowed(player) then
		return
	end
	local choice = player:menu({
		title = "Event team",
		items = {
			{ label = "Heal me", value = "me" },
			{ label = "Heal everybody within 20 metres", value = "all" },
		},
	})
	-- The menu can have been open for minutes: ask again before doing anything.
	if not choice or not player.source or not allowed(player) then
		return
	end
	local people = if choice == "all" then LM.players.nearbyPlayers(player.source, 20) else {}
	table.insert(people, player)
	local healed = 0
	for _, other in people do
		-- Not for somebody who is down: they need a medic.
		if other:heal() then
			healed += 1
		end
	end
	player:notify(`{healed} healed.`, "success")
end)
