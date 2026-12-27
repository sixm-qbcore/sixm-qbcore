-- LeonidaMP Staff bridge. AGPL-3.0-or-later, see leonidamp_staff/NOTICE.txt
local function lmstaff_label(v)
	if type(v) == "function" then
		local ok, t = pcall(v)
		return ok and tostring(t) or nil
	end
	return v ~= nil and tostring(v) or nil
end

-- Staff mutations target a live character and run synchronously in the same
-- turn as authorization. Never queue an unrestricted SDK RPC behind a revoke.
local mutations = {
	["body.heal"] = true, ["body.revive"] = true, ["body.teleport"] = true,
	["meta.set"] = true, ["item.add"] = true, ["item.remove"] = true,
	["money.add"] = true, ["money.remove"] = true, ["money.set"] = true,
	["job.set"] = true, ["group.set"] = true,
}
provide("lmstaff", function(source, op, args)
	local s = Core.sessions[source]
	if s and Core.recheckStaff then Core.recheckStaff(source, s) end
	if op == "discordGroups" then
		Core.nativeDiscord()
		local levels, groups = {}, Core.shared.groups
		for _, name in { "helper", "mod", "admin" } do
			if groups[name] and groups.admin and name ~= Core.registry.highest and groups[name].level <= groups.admin.level then
				levels[name] = groups[name].level
			end
		end
		return levels, Config.locale
	end
	if op == "authority" then
		return Core.ready and s and s.character and {
			group = s.character.group, citizenid = s.character.citizenid, temporary = s.discordRank ~= nil,
		} or false
	end
	if op == "mutate" then
		if invoking() ~= "leonidamp_staff" or not Core.ready or type(args) ~= "table" or not mutations[args.method] then return false end
		local target = Core.sessions[args.target]
		if not target or not target.character or target.character.citizenid ~= args.citizenid then return false end
		if not is_admin(source) and (not s or not s.character or s.character.group ~= args.group
			or (s.discordRank and args.method == "group.set")) then return false end
		local ref = if args.method:sub(1, 5) == "body." then args.target else args.citizenid
		return Core.methods[args.method]("leonidamp_staff", ref, table.unpack(args.values))
	end
	args = type(args) == "table" and args or {}
	if op == "manualOnly" then
        local s = Core.sessions[source]
        return s ~= nil and s.discordRank == nil
    end
    if op == "lists" then
		local jobs, groups, items = {}, {}, {}
		for name, j in Config.jobs or {} do
			local grades = {}
			for i, g in j.grades or {} do
				table.insert(grades, { grade = i - 1, label = lmstaff_label(g.label) or g.name or tostring(i - 1) })
			end
			table.insert(jobs, { name = name, label = lmstaff_label(j.label) or name, grades = grades })
		end
		table.sort(jobs, function(a, b) return a.label < b.label end)
		for i, g in Config.groups or {} do
			table.insert(groups, { group = g.name, label = lmstaff_label(g.label) or g.name, level = i })
		end
		for name, it in Config.items or {} do
			table.insert(items, { name = name, label = lmstaff_label(it.label) or name })
		end
		table.sort(items, function(a, b) return a.label < b.label end)
		return { jobs = jobs, groups = groups, items = items }
	end
	local p = type(source) == "number" and LeonidaMP.getPlayer(source)
	if not p then
		return false, "no_character"
	end
	if op == "outranks" then
		local them = LeonidaMP.getPlayer(tonumber(args.target) or -1)
		return them ~= nil and Core.outranks(source, them)
	elseif op == "frozen" then
		local s = Core.sessions[tonumber(args.target) or -1]
		return s ~= nil and s.frozen == true
	elseif op == "rpmenu" then
		if not (p:can("command.admin") or is_admin(source)) then
			return false, "not_allowed"
		end
		LeonidaMP.thread(function()
			if Core.ready and p.source == source and p:can("command.admin") then
				Core.admin.open(p)
			end
		end)
		return true
	elseif op == "staff" then
		local name = type(args.name) == "string" and args.name or ""
		if name ~= "freeze" and name ~= "car" and name ~= "repair" and name ~= "dv" then
			return false, "unknown_command"
		end
		local fn = Core.staff[name]
		if not fn then
			return false, "unknown_command"
		end
		if not (p:can("command." .. name) or is_admin(source)) then
			return false, "not_allowed"
		end
		local a = type(args.args) == "table" and table.clone(args.args) or {}
		if a.player ~= nil then
			a.player = LeonidaMP.getPlayer(tonumber(a.player) or -1)
			if not a.player then
				return false, "offline"
			end
		end
		LeonidaMP.thread(function()
			if not Core.ready or p.source ~= source or not p:can("command." .. name) then
				return
			end
			fn({
				source = source,
				player = p,
				isConsole = false,
				reply = function(text)
					p:notify(tostring(text), "info", 7000)
				end,
			}, a)
		end)
		return true
	end
	return false, "unknown_op"
end)
