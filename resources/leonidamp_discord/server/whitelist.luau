local pending = {}

function D.cancelJoins()
	for _, join in pending do join.finish(D.text("retry")) end
end

local function name(guild)
	if guild.name == "" or D.snowflake(guild.name) then return D.text("community") end
	return guild.name
end

local function communities(settings, list, index)
	local names = {}
	for _, g in settings.guilds do
		local include = not list
		for _, role in list or {} do
			local guild = role:match("^(%d+):")
			if (not guild or guild == g.id) and (not index or not index.roles[role]) then include = true break end
		end
		if include then table.insert(names, name(g)) end
		if #names >= 3 then break end
	end
	return table.concat(names, ", ")
end

local function unavailable(why)
	if why == "no_access" or why == "bad_token" or why == "missing_intent" then return D.text("setup") end
	return D.text("retry")
end

local function decide(settings, map, errors)
	if not map then return unavailable(errors) end
	if #settings.guilds == 0 then return D.text("setup") end
	local w = settings.whitelist
	local missing, anyMissing = {}, nil
	for _, g in settings.guilds do
		local row = map[g.id]
		if not row or not row.fresh then
			local why = (row and row.why) or (type(errors) == "table" and errors[g.id])
			missing[g.id] = unavailable(why)
			if g.required then return missing[g.id] end
			anyMissing = anyMissing or missing[g.id]
		elseif g.required and not row.member then
			return D.text("guild", name(g))
		end
	end
	local index = D.index(map)
	-- A positive match is proof. A missing role is conclusive only if every
	-- community that could supply it was readable.
	local function unresolved(roles)
		for _, role in roles do
			if index.roles[role] then continue end
			local guild = role:match("^(%d+):")
			if not guild and anyMissing then return anyMissing end
			if guild and missing[guild] then return missing[guild] end
		end
		return nil
	end
	if settings.require_membership and not index.member then
		return anyMissing or D.text("guild", communities(settings))
	end
	if w.maintenance and not D.group(index) then
		for group, roles in settings.staff do
			if D.levels[group] then
				local reason = unresolved(roles)
				if reason then return reason end
			end
		end
		return D.text("maintenance")
	end
	if not w.enabled then return nil end
	if D.matches(index, w.denied) then return D.text("denied", communities(settings, w.denied)) end
	local unknownDenial = unresolved(w.denied)
	if unknownDenial then return unknownDenial end
	if #w.roles > 0 and not D.matches(index, w.roles, w.mode == "all") then
		return unresolved(w.roles) or D.text(w.mode, communities(settings, w.roles, index))
	end
	return nil
end

local function needsLookup(settings)
	local w = settings.whitelist
	if settings.require_membership or w.maintenance or w.enabled then return true end
	for _, g in settings.guilds do if g.required then return true end end
	return false
end

function D.refreshJoins(previous)
	if not next(pending) then return end
	local changed = #previous.guilds ~= #D.settings.guilds
	for id in previous.byId do
		if not D.settings.byId[id] then changed = true break end
	end
	-- A pending lookup covers every configured guild. Only changing that set
	-- requires another lookup. The original hold and deadline never restart.
	for _, join in pending do join.review(changed) end
end

function D.connect(p)
	local settings = D.settings
	if not settings.invalid and not needsLookup(settings) and not settings.require_account then return end
	if not connecting.hold(p) then return end
	local who = p.identity
	local join = {}
	pending[p] = join
	local function finish(reason)
		if pending[p] ~= join then return end
		pending[p] = nil
		local w = D.settings.whitelist
		if reason and w.message ~= "" and (utf8.len(w.message) or math.huge) <= 200 then reason ..= " " .. w.message end
		if reason then
			local cut = utf8.offset(reason, 201)
			if cut then reason = reason:sub(1, cut - 1) end
		end
		connecting.done(p, reason)
	end
	join.finish = finish
	function join.review(start)
		local current = D.settings
		if current.invalid then return finish(D.text("setup")) end
		local lookup = needsLookup(current)
		if not lookup and not current.require_account then return finish() end
		if not who or who.status == "pending" or who.status == "unavailable" then return finish(D.text("retry")) end
		if who.status ~= "linked" or not D.snowflake(who.discord) then return finish(D.text("account")) end
		if not lookup then return finish() end
		if not start then return end
		join.request = current
		local ok = pcall(D.roles.lookup, who.discord, function(map, why)
			if pending[p] ~= join or join.request ~= current then return end
			local success, reason = pcall(decide, D.settings, map, why)
			finish(if success then reason else D.text("retry"))
		end)
		if not ok then finish(D.text("retry")) end
	end
	-- Identity can use 3 s of the 8 s deadline. Allow the REST queue's
	-- 4.5 s expiry to deliver a partial result before the admission watchdog.
	set_timeout(4700, function() finish(D.text("retry")) end)
	join.review(true)
end
