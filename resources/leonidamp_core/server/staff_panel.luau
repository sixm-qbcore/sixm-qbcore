-- LeonidaMP Staff bridge. AGPL-3.0-or-later, see leonidamp_staff/NOTICE.txt
local function lmstaff_label(v)
	if type(v) == "function" then
		local ok, t = pcall(v)
		return ok and tostring(t) or nil
	end
	return v ~= nil and tostring(v) or nil
end

provide("lmstaff", function(source, op, args)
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
			if Core.ready then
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
			if not Core.ready then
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
