-- Opens the menus and carries out what was chosen. The game of a player only says which menu they want; everything
-- else is looked up here, and once more after the choice.

local function dictionary()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local word = LM.messages(dictionary, Config.text.en)

---------------------------------------------------------------------------
-- The lines that come with this resource
---------------------------------------------------------------------------

local builtin = {}
for _, b in Builtin do
	if not Config.hide[b.id] then
		local jobs, types = nil, nil
		if b.jobs then
			jobs = {}
			for _, name in b.jobs do jobs[name] = true end
		end
		if b.types then
			types = {}
			for _, name in b.types do types[name] = true end
		end
		builtin[b.id] = {
			id = b.id, icon = b.icon, menu = b.menu, order = b.order, jobs = jobs, types = types, minGrade = b.minGrade or 0,
			duty = if b.duty == nil then b.menu == "job" else b.duty, target = b.target, needs = b.needs, line = b.line, billing = b.billing,
			with = b.with, boss = b.boss, tied = b.tied, choose = b.choose,
		}
	end
end

-- Which resource has which command, and which exports are there. Asked again when a resource starts or stops.
local commandsOf, offers = nil, {}
local function forget_what_runs()
	commandsOf = nil
	table.clear(offers)
end

local function has_command(needs): boolean
	if not commandsOf then
		commandsOf = {}
		for _, c in commands() do
			commandsOf[c.resource .. "/" .. c.name] = true
		end
	end
	return commandsOf[needs[1] .. "/" .. needs[2]] == true
end

-- For our own lines only: nobody has the number -1, so the export finds no player and does nothing.
local function has_export(target): boolean
	local key = target.resource .. "/" .. target.export
	if offers[key] == nil then
		local _, why = call(target.resource, target.export, -1)
		offers[key] = not (type(why) == "string"
			and (why:find("is not running", 1, true) or why:find(" provides no ", 1, true)) ~= nil)
	end
	return offers[key]
end

local function may_bill(p): boolean
	local status = call("leonidamp_bills", "phoneStatus", p.source, p.citizenid)
	return type(status) == "table" and status.issue == true
end

---------------------------------------------------------------------------
-- Who may do what
---------------------------------------------------------------------------

-- `entry`: whether they are in a state to use this line. Without one: to open a menu at all.
local function able(p, entry): boolean
	if p == nil or p.source == nil or LM.player(p.source) ~= p or p.metadata.isDead then
		return false
	end
	local tied = p.metadata.cuffed == "rope"
	if entry then
		return if entry.tied then tied else not p.metadata.cuffed
	end
	return tied or not p.metadata.cuffed
end

local function usable(p, entry): boolean
	if not Registry.suits(entry, p.job) or (entry.boss and not p.job.grade.isBoss) then
		return false
	elseif entry.with and not Registry.running(entry.with) then
		return false
	elseif entry.needs then
		return has_command(entry.needs) and (not entry.billing or may_bill(p))
	elseif not entry.owner then
		return has_export(entry.target)
	end
	return Registry.running(entry.owner)
end

local function lines(p, menu: string)
	local rows = {}
	for _, list in { builtin, Registry.all() } do
		for _, entry in list do
			if entry.menu == menu and able(p, entry) and usable(p, entry) then
				table.insert(rows, {
					label = entry.label or word(entry.id), icon = entry.icon, order = entry.order,
					value = (entry.owner and "x:" or "b:") .. entry.id, entry = entry,
				})
			end
		end
	end
	table.sort(rows, function(a, b)
		return if a.order == b.order then a.value < b.value else a.order < b.order
	end)
	return rows
end

local function current(entry): boolean
	return (if entry.owner then Registry.get(entry.id) else builtin[entry.id]) == entry
end

-- Two lists of config.luau. Nil when they change their mind.
local function sentence(p): (number?, number?)
	local minutes, reasons = {}, {}
	for i, n in Config.jail.minutes do
		table.insert(minutes, { label = word("minutes", { n = n }), icon = "clock", value = i })
	end
	for i, reason in Config.jail.reasons do
		table.insert(reasons, { label = reason, icon = "paper", value = i })
	end
	local first = LM.ui.menu(p, { title = word("jailMinutes"), items = minutes, timeout = 60 })
	local second = first and LM.ui.menu(p, { title = word("jailReason"), items = reasons, timeout = 60 })
	if second then
		return first, second
	end
	return nil
end

local function carry_out(p, entry, first, second)
	if not able(p, entry) then
		if p.source and LM.player(p.source) == p then
			LM.ui.notify(p, word("unable"), "error")
		end
		return
	elseif not current(entry) or not usable(p, entry) then
		return LM.ui.notify(p, word("changed"), "error")
	end
	if entry.choose and not first then
		first, second = sentence(p)
		if first then
			carry_out(p, entry, first, second) -- all of it is asked again
		end
		return
	elseif not LM.events.cooldown(p.source, "action", Config.pause) then
		return LM.ui.notify(p, word("slow"), "warning")
	end
	if entry.line then
		LM.network.send(p.source, "leonidamp_quickmenu:run", entry.id, first, second)
		return
	end
	local target = entry.target
	local done, why = call(target.resource, target.export, p.source)
	-- `false, reason` is the export's own refusal, and it tells the player. Nil and a reason: it failed.
	if done == nil and type(why) == "string" then
		print(`{entry.id}: {target.resource}.{target.export}: {why}`)
		LM.ui.notify(p, word("failed"), "error")
	end
end

local function open(p, menu: string)
	if not able(p) then
		return LM.ui.notify(p, word("unable"), "error")
	end
	local rows = lines(p, menu)
	if #rows == 0 then
		return LM.ui.notify(p, word(menu == "job" and "nothingJob" or "nothing"), "info")
	end
	local _, row = LM.ui.menu(p, {
		title = word(menu), subtitle = menu == "job" and p.job.label .. " / " .. word(p.job.onDuty and "onDuty" or "offDuty") or nil,
		items = rows, timeout = 120, back = false,
	})
	if row then
		carry_out(p, row.entry)
	end
end

local function ask(p, menu: string)
	if p and LM.events.cooldown(p.source, "open", 0.3) then
		LM.events.thread(open, p, menu)
	end
end

LM.network.limit("leonidamp_quickmenu:open", 8, 4000)
-- Their game can't see an answer that its core gave, and keeps the keys still until it hears of it. Each is passed on:
-- remembering some here instead would forget a menu after a few bars, or call one closed that is not.
LM.network.listen("leonidamp:ui:result", function(source, id)
	if type(id) == "string" and #id <= 64 then
		LM.network.send(source, "leonidamp_quickmenu:answered", id)
	end
end)
LM.network.listen("leonidamp:inv:close", function(source)
	LM.network.send(source, "leonidamp_quickmenu:closed")
end)
LM.network.listen("leonidamp_quickmenu:open", function(source, menu)
	if menu == "actions" or menu == "job" then
		ask(LM.player(source), menu)
	end
end)
for menu, help in { actions = "helpActions", job = "helpJob" } do
	local name = Config.commands[menu]
	if name and name ~= "" then
		LM.events.registerCommand(name, { playersOnly = true, help = function() return word(help) end }, function(ctx)
			LM.network.send(ctx.source, "leonidamp_quickmenu:ask", menu) -- their game knows whether a page is open
		end)
	end
end

-- On what they look at, a person or a vehicle (Config.look): a line of leonidamp_spotlight while that runs, which has the
-- key then, else on the game's own list. Never on both. Who stands where is checked there; what they may do is asked by
-- the menu, as ever.
local function works(p): boolean
	return p ~= nil and p.job.name ~= "unemployed"
end
-- Whether leonidamp_spotlight took them.
local function in_focus(): boolean
	local took = type(Config.look) == "table"
	for kind, menu in if took then { player = Config.look.player, vehicle = Config.look.vehicle } else {} do
		if menu == "actions" or menu == "job" then
			local ok, why = call("leonidamp_spotlight", "add", {
				id = "look_" .. kind, kind = kind, distance = tonumber(Config.look.distance), title = word(menu),
				options = { { id = "open", label = word(menu), icon = if menu == "job" then "work" else "star",
					when = if menu == "job" then function(source) return works(LM.player(source)) end else nil } },
				handler = function(source) ask(LM.player(source), menu) end,
			})
			took = took and ok == true
			if not ok and not (type(why) == "string" and why:find("is not running", 1, true)) then
				print(`look in config.luau: {why}`)
			end
		end
	end
	return took
end
local focused = false
local looks = {} -- action -> menu
local function at_work()
	local list = {}
	for _, p in LM.players.getPlayers() do
		if works(p) then
			table.insert(list, p.source)
		end
	end
	table.sort(list)
	return list
end
local again = function() end
if type(Config.look) == "table" and type(target) == "table" and type(target.add) == "function" then
	local shown = ""
	local function add()
		if focused or next(looks) then
			return -- the core started again: they are still there
		end
		local seers = at_work()
		shown = table.concat(seers, ",")
		for kind, menu in { player = Config.look.player, car = Config.look.vehicle } do
			if menu == "actions" or menu == "job" then
				local called, id, why = pcall(target.add, {
					kind = kind, label = word(menu), distance = tonumber(Config.look.distance), can_see = if menu == "job" then seers else nil,
				})
				if called and id then
					looks[id] = menu
				else
					print(`look in config.luau: {if called then why else id}`)
				end
			end
		end
	end
	again = function()
		if focused then
			for id in looks do target.remove(id) end
			table.clear(looks)
		elseif LM.ready() then
			add()
		end
	end
	LM.events.on("ready", add)
	-- Whoever has no job isn't shown the menu of one.
	LM.lifecycle.every(2000, function()
		local seers = next(looks) and LM.ready() and at_work()
		if seers and table.concat(seers, ",") ~= shown then
			shown = table.concat(seers, ",")
			for id, menu in looks do
				if menu == "job" and target.can_see(id, seers) ~= true then
					shown = "?" -- too many changes in a second: again
				end
			end
		end
	end)
	LM.lifecycle.listen("target_selected", function(source, id)
		if looks[id] then
			ask(LM.player(source), looks[id])
		end
	end)
end

-- It asks for its lines when it starts; when it stops they are the game's list's again.
if type(Config.look) == "table" then
	local function settle()
		focused = in_focus()
		again()
	end
	LM.lifecycle.listen("resource_started", settle)
	LM.lifecycle.listen("leonidamp:spotlight:ready", settle)
	LM.lifecycle.listen("other_resource_stopping", function(name)
		if name == "leonidamp_spotlight" and focused then
			focused = false
			again()
		end
	end)
end

provide("register", function(def)
	return Registry.add(def)
end)
provide("remove", function(id, owner)
	return Registry.remove(id, owner)
end)

LM.lifecycle.listen("other_resource_started", forget_what_runs)
LM.lifecycle.listen("other_resource_stopping", function(name)
	forget_what_runs()
	Registry.dropOwner(name)
end)
-- Those who had lines here before a restart add them again when they hear this.
LM.lifecycle.listen("resource_started", function()
	emit("leonidamp:quickmenu:ready")
end)
