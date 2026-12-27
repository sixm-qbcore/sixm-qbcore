if not D.settings.enabled then return end
local function say(id, key, ...)
	local text = D.text(key, ...)
	if id == 0 then print(text) else net.emit(id, "leonidamp:discord:notice", text) end
end

local function refresh(id)
	local queued = identity.refresh(id)
	return D.api.RefreshDiscordRoles(id) or queued
end

register_command("discordhelp", function(id) say(id, "help") end)
local function botStatus(id)
	local bot = D.bot.status()
	local state = bot.state
	local details = {}
	local function explain(why)
		local key = "bot_" .. (why or "outage")
		return D.text(if D.locales.en[key] then key else "bot_outage")
	end
	for _, field in D.settings.errors do table.insert(details, D.text("bot_invalid", field)) end
	local explained = false
	for _, guild in D.settings.guilds do
		local result = bot.guilds[guild.id]
		if result and not result.ok then
			local name = guild.name:gsub("%c", " ")
			if name == "" or D.snowflake(name) then name = D.text("community") end
			table.insert(details, name .. " - " .. explain(result.why))
			if result.why == bot.why then explained = true end
		end
	end
	if #details > 0 and state == "ready" then state = "degraded" end
	if not explained and (bot.why or (#details == 0 and state ~= "ready")) then
		table.insert(details, 1, explain(bot.why or state))
	end
	if id == 0 then
		print(state .. (if #details > 0 then " - " .. table.concat(details, " ") else ""))
	else
		-- Keep in-game notices readable even on large multi-guild servers.
		local summary = table.concat(details, " ", 1, math.min(3, #details))
		if #details > 3 then summary ..= " " .. D.text("bot_more", #details - 3) end
		say(id, "bot_status", state, summary)
	end
end

register_command("discordstatus", function(id)
	if id ~= 0 then
		local status = D.api.GetDiscordSyncStatus(id)
		say(id, "status", status.status, #D.api.GetDiscordRoles(id), status.group or D.text("none"))
		if not is_admin(id) and call("leonidamp_staff", "can", id, "panel") ~= true then return end
	end
	botStatus(id)
end)
register_command("refreshroles", function(id, args)
	local target = if args[1] then tonumber(args[1]) else id
	if args[2] or not target or not D.sessions[target] then return say(id, "usage") end
	if id ~= 0 then
		local s = D.sessions[id]
		if not s then return end
		if target ~= id and not is_admin(id) and call("leonidamp_core", "hasPermission", id, "command.refreshroles") ~= true then
			return say(id, "refused")
		end
		if s.nextRefresh and os.clock() < s.nextRefresh then return say(id, "cooldown") end
		s.nextRefresh = os.clock() + Config.refreshCooldownSeconds
	end
	say(id, if refresh(target) then "refresh" else "retry")
end, { usage = "/refreshroles [id]" })

local function preview(roles)
	if not D.array(roles, 512) then return nil end
	local index = D.index({})
	for _, key in roles do
		if type(key) ~= "string" or #key > 41 then return nil end
		local guild, role = key:match("^(%d+):(%d+)$")
		if guild then
			if not D.settings.byId[guild] or not D.snowflake(role) then return nil end
			index.roles[key], index.roles[role] = true, true
		elseif D.snowflake(key) then
			index.roles[key] = true
			for _, g in D.settings.guilds do index.roles[g.id .. ":" .. key] = true end
		else return nil end
	end
	return index
end

local function panel(op, args, answer)
	if op == "test" then
		return D.rest.get("/users/@me", 2, function(user, why)
			if not user or not user.bot or not D.snowflake(user.id) then return answer(nil, why or "unavailable") end
			panel("status", {}, answer)
		end)
	elseif op == "status" then
		local result = D.bot.status()
		result.enabled, result.errors, result.tracked = true, D.settings.errors, 0
		for _ in D.sessions do result.tracked += 1 end
		return answer(result)
	elseif op == "players" then
		local rows = {}
		for id, s in D.sessions do
			local row = D.api.GetDiscordSyncStatus(id)
			row.id, row.name, row.discord = id, s.name, D.api.GetDiscordIdentifier(id)
			table.insert(rows, row)
		end
		return answer(rows)
	elseif op == "refresh" then
		local count = 0
		if args.id ~= nil and not D.sessions[args.id] then return answer(nil, "invalid_request") end
		for id in D.sessions do
			if (args.id == nil or args.id == id) and refresh(id) then count += 1 end
		end
		return answer({ queued = count })
	elseif op == "roles" and D.settings.byId[args.guild] then
		return D.bot.guild_roles(args.guild, answer)
	elseif op == "preview" then
		local index = if args.id ~= nil then D.sessions[args.id] and D.current(args.id) else preview(args.roles)
		if index then return answer({ group = D.group(index), permissions = D.sorted(D.permissions(index)) }) end
	elseif op == "audit" then
		return answer(D.history(args.limit))
	elseif op == "reload" then
		local ok, restart = discord.reload()
		if not ok then return answer(nil, "invalid_settings") end
		-- The runtime delivers discord_settings_changed after returning.
		return set_timeout(0, function()
			answer({ enabled = D.settings.enabled, errors = D.settings.errors, restart = restart ~= nil })
		end)
	end
	answer(nil, "invalid_request")
end

register_command("discord_panel", function(source, args, raw, line)
	if source ~= 0 then return end
	local request = args[1]
	if not request or #request ~= 32 or not request:match("^[0-9a-f]+$") then return end
	local prefix = "@leonidamp_discord " .. request .. " "
	local sent = false
	local function answer(data, err)
		if sent then return end
		sent = true
		local result = if data then { ok = true, data = data } else { ok = false, error = err or "unavailable" }
		local ok, value = pcall(json.encode, result)
		if not ok or #prefix + #value >= 65536 then value = '{"ok":false,"error":"too_large"}' end
		print(prefix .. value)
	end
	local text = if type(line) == "string" then line else raw
	local body = type(text) == "string" and text:match("(%b{})%s*$") or table.concat(args, " ", 3)
	if #body > 32768 or body:sub(1, 1) ~= "{" then return answer(nil, "invalid_request") end
	local ok, data = pcall(json.decode, body)
	if not ok or type(data) ~= "table" then return answer(nil, "invalid_request") end
	if not pcall(panel, args[2], data, answer) then return answer(nil, "unavailable") end
	if not sent then set_timeout(6500, function() answer(nil, "timeout") end) end
end, { restricted = true })
