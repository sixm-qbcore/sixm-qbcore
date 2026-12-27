-- The core's own commands. Staff ones need the permission "command.<name>".

-- Platform admins only. Never accept a target or a toggle from a client event.
local flying = {}
local function stopFlight(source)
	if flying[source] then
		flying[source] = nil
		net.emit(source, "leonidamp:body:noclip", false)
	end
end

LeonidaMP.registerCommand("noclip", {
	help = "Toggle flight through objects (server admins only)",
	permission = "command.noclip",
	playersOnly = true,
}, function(ctx)
	local source = ctx.source
	if ctx.isConsole or not is_admin(source) then
		return ctx.reply(L("error.not_allowed"))
	end
	if flying[source] then
		return stopFlight(source)
	end
	local session = Core.sessions[source]
	if not session or not session.character or session.character.metadata.isDead then
		return ctx.reply("Spawn a living character first.")
	end
	flying[source] = true
	net.emit(source, "leonidamp:body:noclip", true)
end)

on("leonidamp:playerUnloaded", stopFlight)
on("player_died", function(p) stopFlight(p.id) end)
set_interval(1000, function()
	for source in flying do
		if not is_admin(source) or not Core.sessions[source] then
			stopFlight(source)
		end
	end
end)

local PLAYER = { name = "player", type = "player" }
local AMOUNT = { name = "amount", type = "int", min = 1 }
local ACCOUNT = { name = "account", type = "string", help = "cash, bank or dirty" }

-- What each staff command does, for the menus (admin.luau): name -> fn(ctx, args).
Core.staff = {}

local function staff(name: string, help: string, args, fn)
	local action = fn
	fn = function(ctx, args)
		if not ctx.isConsole and not is_admin(ctx.source) then
			local s = Core.sessions[ctx.source]
			if s and Core.recheckStaff then Core.recheckStaff(ctx.source, s) end
			if not s or not s.character or not ctx.player or ctx.player.source ~= ctx.source
				or ctx.player.group ~= s.character.group or not ctx.player:can("command." .. name) then
				return ctx.reply(L("error.not_allowed"))
			end
		end
		return action(ctx, args)
	end
	Core.staff[name] = fn
	-- Keep the menu action and command.kill permission when stock /kill is available.
	local command = if name == "kill" and not Config.legacyKill then "rpkill" else name
	LeonidaMP.registerCommand(command, { help = help, permission = "command." .. name, args = args }, function(ctx, a)
		if not Core.ready then
			return ctx.reply("The database isn't ready yet.")
		end
		fn(ctx, a)
	end)
end

-- Keep the server log and a bounded, in-memory history for the staff menu.
local CAPACITY = 100
local latest = 0
Core.staffDone = table.create(CAPACITY)

function Core.staffSaid(who: string, text: string)
	print(`[staff] {who}: {text}`)
	latest = latest % CAPACITY + 1
	Core.staffDone[latest] = { who = who, text = text, at = os.time() }
end

-- Keep a reader's order stable when another member acts between pages.
function Core.staffHistory()
	local rows = table.create(#Core.staffDone)
	for i = 1, #Core.staffDone do
		rows[i] = Core.staffDone[(latest - i) % CAPACITY + 1]
	end
	return rows
end

local function log(ctx, text: string)
	local who = ctx.isConsole and "console" or `#{ctx.source} {ctx.player and ctx.player.fullname or "?"}`
	Core.staffSaid(who, text)
end

-- Staff may act on their own rank and below. Only the console and
-- platform administrators may act on another platform administrator.
function Core.outranks(source: number, target): boolean
	if source == 0 or is_admin(source) then
		return true
	end
	local actor = LeonidaMP.getPlayer(source)
	local groups = Core.shared.groups
	local mine = actor and groups[actor.group]
	local theirs = groups[target.group]
	return mine ~= nil and theirs ~= nil and mine.level >= theirs.level and not is_admin(target.source)
end

-- "Done", or the reason in words.
local function answer(ctx, ok, why, done: string)
	if ok then
		log(ctx, done)
		return ctx.reply(done)
	end
	ctx.reply(L("error." .. tostring(why)))
end

local function character(p)
	return Core.characters.acquire(p.citizenid)
end

---------------------------------------------------------------------------
-- Everyone
---------------------------------------------------------------------------

LeonidaMP.registerCommand("whoami", { help = "Who you are, your job and your money", playersOnly = true }, function(ctx)
	local p = ctx.player
	ctx.reply(`{p.fullname} ({p.citizenid}), {p.job.label}: {p.job.grade.label}{p.job.onDuty and "" or " (off duty)"}`)
	ctx.reply(`Cash {LeonidaMP.money(p.money.cash)}, bank {LeonidaMP.money(p.money.bank)}`)
end)

LeonidaMP.registerCommand("givecash", {
	help = "Hand cash to someone next to you",
	playersOnly = true,
	args = { PLAYER, AMOUNT },
}, function(ctx, a)
	if a.player == ctx.player then
		return ctx.reply(L("error.same_person"))
	end
	if ctx.player.metadata.cuffed then
		return ctx.reply(L("error.cuffed"))
	end
	if ctx.player.metadata.isDead or not LeonidaMP.cooldown(ctx.source, "givecash", 1) then
		return
	end
	if not ctx.player:isNear(a.player, Config.money.giveDistance) then
		return ctx.reply(L("error.too_far"))
	end
	local ok, why = ctx.player:transferMoney(a.player, "cash", a.amount, "handed over")
	if not ok then
		return ctx.reply(L("error." .. tostring(why)))
	end
	ctx.player:notify(L("cash.gave", { amount = LeonidaMP.money(a.amount), name = a.player.fullname }), "success")
	a.player:notify(L("cash.got", { amount = LeonidaMP.money(a.amount), name = ctx.player.fullname }), "info")
end)

-- Back to the list, standing still for a few seconds first: nobody leaves a fight,
-- a car or an arrest with a word.
local logging_out = {}

LeonidaMP.registerCommand("logout", { help = "Back to your characters", playersOnly = true }, function(ctx)
	local source, me = ctx.source, ctx.player
	local s = Core.sessions[source]
	local c = s and s.character
	if not c or logging_out[source] then
		return
	end
	local function why_not(): string?
		local reason, seconds = Core.sessionsApi.leaveReason(source)
		return if reason == "ok" then nil else L(reason, { seconds = seconds })
	end
	local no = why_not()
	if no then
		return ctx.reply(no)
	end
	local seconds = math.max(0, tonumber(Config.characters.logoutSeconds) or 0)
	if seconds > 0 then
		local from = me:position()
		-- Standing still is the only way: no key stops it, a step does, at once.
		local function moved()
			local at = me:position()
			return from ~= nil and at ~= nil and LeonidaMP.distance(from, at) > 0.5
		end
		logging_out[source] = true
		local done
		if Config.characters.logoutBar == false then
			local till = now() + seconds
			repeat
				LeonidaMP.wait(200)
				done = now() >= till
			until done or moved() or Core.sessions[source] ~= s or s.character ~= c
		else
			done = me:progress({ label = L("logout.progress"), ms = seconds * 1000, cancel = false, stop = moved })
		end
		logging_out[source] = nil
		-- A long wait: still them, still the same character, still where they were?
		if Core.sessions[source] ~= s or s.character ~= c then
			return
		end
		if not done or moved() then
			return
		end
		no = why_not()
		if no then
			return me:notify(no, "warning")
		end
	end
	Core.sessionsApi.logout(source)
end)

LeonidaMP.registerCommand("hudzone", {
	help = "Moves the HUD in from the edges, to match your game's own safe zone setting",
	playersOnly = true,
	args = { { name = "percent", type = "int", min = 0, max = 100 } },
}, function(ctx, a)
	ctx.player:setMeta("hudZone", a.percent / 100)
end)

-- For games without the page (no WebView2, or Linux without it): the same choices in chat.
LeonidaMP.registerCommand("char", {
	help = "Choose or make a character without the page",
	playersOnly = true,
	allowUnloaded = true,
	args = {
		{ name = "action", type = "string", optional = true, help = "a number from the list, or new" },
		{ name = "details", type = "text", optional = true, help = "for new: First Last YYYY-MM-DD m|f" },
	},
}, function(ctx, a)
	local s = Core.sessions[ctx.source]
	if not s or s.stage ~= "choosing" then
		return ctx.reply(L("char.not_now"))
	end
	local n = LeonidaMP.int(a.action)
	if n and s.list[n] then
		return Core.sessionsApi.choose(ctx.source, s.list[n].citizenid)
	end
	if a.action == "new" and a.details then
		local first, last, dob, sex = a.details:match("^(%S+)%s+(%S+)%s+(%d+%-%d+%-%d+)%s+([mf])$")
		if not first then
			return ctx.reply("/char new First Last YYYY-MM-DD m|f")
		end
		local model -- one that is whole as it is: nobody chooses a face in a chat
		for _, m in Config.models[sex] do
			model = model or (not m.made and m.id) or nil
		end
		return Core.sessionsApi.create(ctx.source, {
			firstname = first,
			lastname = last,
			dob = dob,
			sex = sex,
			nationality = "American",
			model = model or Config.models[sex][1].id,
		})
	end
	for i, c in s.list do
		ctx.reply(`{i}. {c.fullname}, {c.job}`)
	end
	ctx.reply(L("char.help"))
end)

---------------------------------------------------------------------------
-- Staff: people
---------------------------------------------------------------------------

staff("playerinfo", "Everything about a player", { PLAYER }, function(ctx, a)
	local p = a.player
	ctx.reply(L("staff.identity", { id = p.source, player = p.name, name = p.fullname, citizen = p.citizenid, dob = p.dob, group = p.group, admin = if is_admin(p.source) then L("staff.platform") else "" }))
	ctx.reply(L("staff.roles", { job = p.job.name, grade = p.job.grade.level, duty = L(if p.job.onDuty then "staff.on" else "staff.off"), gang = p.gang.name, rank = p.gang.grade.level }))
	ctx.reply(L("admin.balances", { cash = LeonidaMP.money(p.money.cash), bank = LeonidaMP.money(p.money.bank), dirty = LeonidaMP.money(p.money.dirty) }))
end)

staff("setgroup", "Set a player's staff group", { PLAYER, { name = "group", type = "string" } }, function(ctx, a)
	if not ctx.isConsole and not is_admin(ctx.source) and (Core.sessions[ctx.source] or {}).discordRank then
        return ctx.reply("Discord ranks cannot assign permanent staff.")
    end
    -- Nobody hands out a group above their own.
	local groups = Core.shared.groups
	local wanted = groups[a.group]
	if not ctx.isConsole and not is_admin(ctx.source) then
		local mine = groups[ctx.player.group]
		if not wanted or not mine or wanted.level > mine.level or not Core.outranks(ctx.source, a.player) then
			return ctx.reply(L("error.not_allowed"))
		end
	end
	local ok, why = Core.characters.setGroup(character(a.player), a.group)
	answer(ctx, ok, why, L("done.group", { name = a.player.fullname, group = a.group }))
end)

staff("setjob", "Give a job", { PLAYER, { name = "job", type = "string" }, { name = "grade", type = "int", min = 0, optional = true } }, function(ctx, a)
	local ok, why = Core.characters.setJob(character(a.player), a.job, a.grade or 0)
	answer(ctx, ok, why, L("done.job", { name = a.player.fullname, job = a.job, grade = a.grade or 0 }))
end)

staff("setgang", "Put someone in a gang", { PLAYER, { name = "gang", type = "string" }, { name = "grade", type = "int", min = 0, optional = true } }, function(ctx, a)
	local ok, why = Core.characters.setGang(character(a.player), a.gang, a.grade or 0)
	answer(ctx, ok, why, L("done.gang", { name = a.player.fullname, gang = a.gang, grade = a.grade or 0 }))
end)

staff("addmoney", "Give money", { PLAYER, ACCOUNT, AMOUNT }, function(ctx, a)
	local ok, why = Core.money.add(character(a.player), a.account, a.amount, "staff", "command")
	answer(ctx, ok, why, `{a.player.fullname}: +{LeonidaMP.money(a.amount)} {a.account}`)
end)

staff("removemoney", "Take money", { PLAYER, ACCOUNT, AMOUNT }, function(ctx, a)
	local ok, why = Core.money.remove(character(a.player), a.account, a.amount, "staff", "command")
	answer(ctx, ok, why, `{a.player.fullname}: -{LeonidaMP.money(a.amount)} {a.account}`)
end)

staff("setmoney", "Set an account to an amount", { PLAYER, ACCOUNT, { name = "amount", type = "int", min = 0 } }, function(ctx, a)
	local ok, why = Core.money.set(character(a.player), a.account, a.amount, "staff", "command")
	answer(ctx, ok, why, L("done.money", { name = a.player.fullname, account = a.account, amount = LeonidaMP.money(a.amount) }))
end)

---------------------------------------------------------------------------
-- Staff: items and vehicles
---------------------------------------------------------------------------

staff("giveitem", "Give items", { PLAYER, { name = "item", type = "string" }, { name = "count", type = "int", min = 1, optional = true } }, function(ctx, a)
	local ok, why = Core.inventory.add(character(a.player).inventory, a.item, a.count or 1)
	answer(ctx, ok, why, `{a.player.fullname}: +{a.count or 1} {a.item}`)
end)

staff("removeitem", "Take items", { PLAYER, { name = "item", type = "string" }, { name = "count", type = "int", min = 1, optional = true } }, function(ctx, a)
	local ok, why = Core.inventory.remove(character(a.player).inventory, a.item, a.count or 1)
	answer(ctx, ok, why, `{a.player.fullname}: -{a.count or 1} {a.item}`)
end)

staff("clearinventory", "Empty someone's pockets", { PLAYER }, function(ctx, a)
	local ok, why = Core.inventory.clear(character(a.player).inventory)
	answer(ctx, ok, why, L("done.emptied", { name = a.player.fullname }))
end)

staff("openinv", "Look into someone's pockets", { PLAYER }, function(ctx, a)
	if ctx.isConsole then
		return ctx.reply(L("staff.in_game"))
	end
	-- Your own are simply your inventory.
	local ok, why = Core.inventory.open(ctx.source, a.player ~= ctx.player and character(a.player).inventory or nil, true)
	answer(ctx, ok, why, L("done.pockets", { name = a.player.fullname }))
end)

local function unknown_model(name: string): string
	local close = Core.vehicles.like(name)
	return L(#close > 0 and "vehicle.close" or "vehicle.unknown", { name = name:sub(1, 40), list = table.concat(close, ", ") })
end

staff("givevehicle", "Give a vehicle, parked in a garage", {
	PLAYER,
	{ name = "model", type = "string", help = "a name such as tulip, or a hash" },
	{ name = "label", type = "text", optional = true },
}, function(ctx, a)
	local v, why = Core.vehicles.create(character(a.player), a.model, { label = a.label })
	if why == "unknown_model" then
		return ctx.reply(unknown_model(a.model))
	end
	answer(ctx, v, why, v and L("done.owns", { name = a.player.fullname, label = v.label, plate = v.plate, id = v.id, garage = v.garage }))
end)

staff("vehicleinfo", "The papers of the vehicle you are in, or of a plate", { { name = "plate", type = "text", optional = true } }, function(ctx, a)
	local v
	if a.plate then
		v = Core.vehicles.byPlate(a.plate)
	elseif not ctx.isConsole then
		v = Core.vehicles.of(ctx.source)
	end
	if not v then
		return ctx.reply(L("error.not_found"))
	end
	ctx.reply(L("staff.papers", { id = v.id, label = v.label, plate = v.plate, owner = v.citizenid, state = v.state, garage = v.garage }))
end)

staff("impound", "Impound the vehicle you are in, or a number", { { name = "number", type = "int", min = 1, optional = true } }, function(ctx, a)
	local v = not ctx.isConsole and Core.vehicles.of(ctx.source)
	local id = a.number or (v and v.id)
	if not id then
		return ctx.reply(L("error.not_found"))
	end
	local ok, why = Core.vehicles.impound(id, nil, "staff")
	answer(ctx, ok, why, L("done.impounded", { id = id }))
end)

staff("car", "Bring any vehicle of the game here: car, boat, plane, helicopter", {
	{ name = "model", type = "string", help = "a name such as thrax or maverick, or a hash" },
}, function(ctx, a)
	if ctx.isConsole then
		return
	end
	local v, why = Core.vehicles.spawn(ctx.source, a.model)
	if why == "unknown_model" then
		return ctx.reply(unknown_model(a.model))
	end
	answer(ctx, v, why, v and L("done.car", { label = v.label }))
end)

staff("dv", "Take cars away: yours or the nearest one, or all of them around you", {
	{ name = "radius", type = "int", min = 1, max = 500, optional = true, help = "metres" },
}, function(ctx, a)
	if ctx.isConsole then
		return
	end
	local count, last = Core.vehicles.takeAway(ctx.source, a.radius)
	if a.radius then
		-- The game's own traffic and parked cars, where the platform can (build 193).
		local street = Core.life.clearStreet(ctx.source, a.radius)
		if street > 0 then
			count = (count or 0) + street
		end
	end
	if not count then
		return ctx.reply(L("error." .. tostring(last)))
	end
	if a.radius then
		ctx.reply(L("dv.many", { count = count }))
	else
		ctx.reply(last and L("dv.garage", last) or L("dv.gone"))
	end
	log(ctx, L("done.taken", { count = count }))
end)

staff("deletevehicle", "Take a vehicle from its owner for good", { { name = "number", type = "int", min = 1 } }, function(ctx, a)
	local ok, why = Core.vehicles.delete(a.number, a.expected)
	if why == "vehicle_changed" then
		return ctx.reply(L("admin.vehicle_changed"))
	end
	answer(ctx, ok, why, L("done.deleted", { id = a.number }))
end)

---------------------------------------------------------------------------
-- Staff: the body and the map
---------------------------------------------------------------------------

staff("revive", "Bring someone back", { { name = "player", type = "player", optional = true } }, function(ctx, a)
	local p = a.player or ctx.player
	if p then
		local ok, why = Core.life.revive(p.source)
		answer(ctx, ok, why, L("done.revived", { name = p.fullname }))
	end
end)

staff("kill", "Put someone down, to try what happens then", { { name = "player", type = "player", optional = true } }, function(ctx, a)
	local p = a.player or ctx.player
	if p then
		net.emit(p.source, "leonidamp:body:kill")
		answer(ctx, true, nil, L("done.down", { name = p.fullname }))
	end
end)

staff("heal", "Full health, no hunger or thirst", { { name = "player", type = "player", optional = true } }, function(ctx, a)
	local p = a.player or ctx.player
	if not p then
		return
	end
	local ok, why = Core.life.heal(p.source)
	if ok then
		local c = character(p)
		Core.characters.setMeta(c, "hunger", 100)
		Core.characters.setMeta(c, "thirst", 100)
	end
	answer(ctx, ok, why, L("done.healed", { name = p.fullname }))
end)

-- Only their game knows where they put it.
staff("wp", "Go to the waypoint on your map", {}, function(ctx)
	if not ctx.player then
		return ctx.reply(L("error.offline"))
	end
	net.emit(ctx.source, "leonidamp:body:waypoint", L("error.no_waypoint"))
end)

-- Map labels can have a thousands separator, as in "X: 1,200, Y: -350".
local function coordinate(word: string): number?
	word = word:gsub("^([+-]?%d%d?),(%d%d%d)$", "%1%2"):gsub("^([+-]?%d%d?),(%d%d%d%.)", "%1%2")
	if word:match("^[+-]?%d+%.?%d*$") or word:match("^[+-]?%.%d+$") then
		return tonumber(word)
	end
	return nil
end

-- Accept /coords output, map labels, plain numbers and pasted vectors.
-- Keep a missing height distinct from an explicit zero.
local function read_point(text: string): (any, boolean)
	text = LeonidaMP.trim(text:lower():gsub("\u{2212}", "-"))
	local vector, inner = text:match("^(%w*)%s*%((.*)%)$")
	if vector then
		if vector ~= "" and not vector:match("^vec[23]$") and not vector:match("^vector[23]$") then
			return nil, false
		end
		text = inner
	else
		text = text:match("^%[(.*)%]$") or text:match("^{(.*)}$") or text
	end
	text = LeonidaMP.trim(text:gsub(";", " "))
	if text:find("^,") or text:find(",$") or text:find(",%s*,") then return nil, false end
	if text:find("^[xyz]%s*[:=]") then
		local at = {}
		while text ~= "" do
			local axis, rest = text:match("^([xyz])%s*[:=]%s*(.*)$")
			if not axis or at[axis] then return nil, false end
			local next_axis = rest:find("[xyz]%s*[:=]")
			local value = next_axis and rest:sub(1, next_axis - 1) or rest
			if next_axis and not value:find("[%s,]$") then return nil, false end
			at[axis] = coordinate((value:gsub("[%s,]+$", "")))
			if not at[axis] then return nil, false end
			text = next_axis and rest:sub(next_axis) or ""
		end
		return Core.point({ x = at.x, y = at.y, z = at.z or 0 }), at.z ~= nil
	end
	-- First keep commas inside a number. Otherwise use them as separators.
	for _, pattern in { "%S+", "[^%s,]+" } do
		local values = {}
		for word in text:gmatch(pattern) do
			word = word:gsub("^,", ""):gsub(",$", "")
			if word ~= "" then table.insert(values, coordinate(word) or false) end
		end
		local size = #values
		if (size == 2 or size == 3) and (not vector or vector == "" or vector:sub(-1) == tostring(size)) then
			local at = Core.point({ x = values[1], y = values[2], z = if size == 3 then values[3] else 0 })
			if at then return at, size == 3 end
		end
	end
	return nil, false
end

staff("tpcoords", "Go to coordinates (x y or x y z)", { { name = "place", type = "text", max = 100 } }, function(ctx, a)
	if not ctx.player then
		return ctx.reply(L("error.offline"))
	end
	local at, high = read_point(a.place)
	if not at then
		return ctx.reply(L("error.bad_coords"))
	end
	local go = if high then Core.life.teleport else Core.life.toGround
	local ok, why = go(ctx.source, at)
	answer(ctx, ok, why, L("done.coords", { x = string.format("%.1f", at.x), y = string.format("%.1f", at.y) }))
end)

staff("repair", "Repair the vehicle you drive", {}, function(ctx)
	if not ctx.player then
		return ctx.reply(L("error.offline"))
	end
	net.emit(ctx.source, "leonidamp:body:repair", { done = L("repair.done"), no = L("repair.no") })
	log(ctx, L("done.repair"))
end)

staff("tpto", "Go to a player", { PLAYER }, function(ctx, a)
	local at = a.player:position()
	if not ctx.isConsole and at then
		local ok, why = Core.life.teleport(ctx.source, at)
		answer(ctx, ok, why, L("done.went", { name = a.player.fullname }))
	end
end)

staff("tphere", "Bring a player to you", { PLAYER }, function(ctx, a)
	local at = not ctx.isConsole and ctx.player:position()
	if at then
		local ok, why = Core.life.teleport(a.player.source, at)
		answer(ctx, ok, why, L("done.brought", { name = a.player.fullname }))
	end
end)

staff("coords", "Where you stand, ready to paste in a config", {}, function(ctx)
	local at = not ctx.isConsole and ctx.player:position()
	if at then
		ctx.reply(string.format("x = %.2f, y = %.2f, z = %.2f", at.x, at.y, at.z))
	end
end)

-- The server knows where they stand, their game the way they face: asked for it.
local spot_asked = {}
on("leonidamp:playerUnloaded", function(source)
	spot_asked[source] = nil
end)

staff("startspot", "Players choosing a character stand where you stand, facing your way", {}, function(ctx)
	if not ctx.isConsole then
		spot_asked[ctx.source] = { player = ctx.player, expires = now() + 10, epoch = Core.sessions[ctx.source].staffEpoch }
		net.emit(ctx.source, "leonidamp:body:askHeading")
	end
end)

net.on("leonidamp:body:heading", function(source, heading)
	local request = spot_asked[source]
	spot_asked[source] = nil
	local p = player(source)
	local at = p and Core.point(p.pos)
	local me = LeonidaMP.getPlayer(source)
	heading = tonumber(heading)
	local s = Core.sessions[source]
	if s and Core.recheckStaff then Core.recheckStaff(source, s) end
	if not request or not s or request.epoch ~= s.staffEpoch or now() > request.expires or not at or not me or me ~= request.player or not me:can("command.startspot") then
		return
	end
	if not heading or heading ~= heading or math.abs(heading) > 720 then
		return
	end
	Core.startSpot = { at = at, heading = heading % 360 }
	Core.setSetting("startspot", Core.startSpot)
	Core.staffSaid(`#{source} {me.fullname}`, L("done.scene", { at = string.format("%.2f, %.2f, %.2f", at.x, at.y, at.z), heading = string.format("%.1f", heading % 360) }))
	me:notify(L("staff.scene"), "success")
end)

staff("startwait", "Players choosing a character wait where you stand, out of the camera's picture; /startwait clear: behind the camera again", {
	{ name = "clear", type = "string", optional = true, help = "clear" },
}, function(ctx, a)
	if a.clear == "clear" then
		Core.startWait = nil
		Core.setSetting("startwait", nil)
		return answer(ctx, true, nil, L("done.wait_off"))
	end
	local at = not ctx.isConsole and ctx.player:position()
	if at then
		Core.startWait = { x = at.x, y = at.y, z = at.z }
		Core.setSetting("startwait", Core.startWait)
		answer(ctx, true, nil, L("done.wait_on"))
	end
end)

staff("setspawn", "New characters start where you stand", {}, function(ctx)
	local at = not ctx.isConsole and ctx.player:position()
	if at then
		Core.spawnPoint = { x = at.x, y = at.y, z = at.z }
		Core.setSetting("spawn", Core.spawnPoint)
		answer(ctx, true, nil, L("done.start"))
	end
end)

staff("broadcast", "A notice to everyone", { { name = "text", type = "text" } }, function(ctx, a)
	net.emit(-1, "leonidamp:ui:notify", { text = a.text, type = "info", title = L("announce"), ms = 12000 })
	log(ctx, L("done.announced", { text = a.text }))
end)

staff("freeze", "Stop a player from walking or fighting. Repeat to release them.", { PLAYER }, function(ctx, a)
	local target = a.player
	local source = target.source
	local s = Core.sessions[source]
	if not s or not s.character or s.character.citizenid ~= target.citizenid then
		return ctx.reply(L("error.offline"))
	end
	if not Core.outranks(ctx.source, target) then
		return ctx.reply(L("error.not_allowed"))
	end
	local frozen = not s.frozen
	s.frozen = frozen or nil
	net.emit(source, "leonidamp:body:freeze", frozen)
	Core.tell(source, if frozen then "freeze.on" else "freeze.off", nil, if frozen then "warning" else "info")
	answer(ctx, true, nil, L(if frozen then "done.frozen" else "done.unfrozen", { name = target.fullname }))
end)

-- The SDK caps bytes. Apply the character limit here as well so a non-ASCII
-- message has the same room, including when a staff menu calls this directly.
staff("dm", "Send a private staff message", { PLAYER, { name = "text", type = "text", max = 800 } }, function(ctx, a)
	local text = LeonidaMP.trim(a.text)
	local size = utf8.len(text)
	if not size or size == 0 or size > 200 or text:find("%c") then
		return ctx.reply(L("error.dm"))
	end
	local line = L("dm.from", { text = text })
	local target = a.player.source
	LeonidaMP.notify(target, line, "info", 12000)
	net.emit(target, "chat:add", { kind = "system", text = line })
	-- Keep the contents out of the general staff log.
	answer(ctx, true, nil, L("done.message", { name = a.player.fullname }))
end)

---------------------------------------------------------------------------
-- Staff: places
---------------------------------------------------------------------------

local function list_types(): string
	local list = {}
	for type_ in Core.places.types do
		table.insert(list, type_)
	end
	table.sort(list)
	return table.concat(list, ", ")
end

local place_help = {
	L("staff.help_menu"),
	L("staff.help_add"),
	L("staff.help_set"),
	L("staff.help_list"),
}

LeonidaMP.registerCommand("place", {
	help = "Put banks, garages, shops... on the map",
	permission = "command.place",
	args = {
		{ name = "action", type = "string", optional = true, help = "add, set, list, remove or goto" },
		{ name = "what", type = "string", optional = true },
		{ name = "name", type = "string", optional = true },
		{ name = "rest", type = "text", optional = true },
	},
}, function(ctx, a)
	if not Core.ready then
		return
	end
	if not ctx.isConsole and not is_admin(ctx.source) then
		local s = Core.sessions[ctx.source]
		if s and Core.recheckStaff then Core.recheckStaff(ctx.source, s) end
		if not s or not s.character or not ctx.player or not ctx.player:can("command.place") then return end
	end
	if not a.action and ctx.player then
		return Core.admin.places(ctx.player)
	end
	if a.action == "add" and a.what and a.name then
		if not Core.places.types[a.what] then
			return ctx.reply(L("staff.no_type", { name = a.what, types = list_types() }))
		end
		local at = not ctx.isConsole and ctx.player:position()
		if not at then
			return ctx.reply(L("staff.stand"))
		end
		local p, why = Core.places.add({ type = a.what, name = a.name, label = a.rest, x = at.x, y = at.y, z = at.z })
		if p then
			local fields = Core.places.types[a.what].fields
			if fields then
				for name, help in fields do
					ctx.reply(L("staff.setting", { id = p.id, name = name, help = help }))
				end
			end
		end
		return answer(ctx, p, why, p and L("done.place", { id = p.id, type = p.type, label = p.label }))
	end
	local id = LeonidaMP.int(a.what)
	if a.action == "set" and id and a.name then
		local value: any = a.rest
		if value ~= nil then
			value = tonumber(value) or (if value == "true" then true elseif value == "false" then false else value)
		end
		local ok, why = Core.places.setData(id, a.name, value)
		return answer(ctx, ok, why, L("done.place_set", { id = id, key = a.name, value = tostring(value) }))
	elseif a.action == "remove" and id then
		local ok, why = Core.places.remove(id)
		return answer(ctx, ok, why, L("done.place_removed", { id = id }))
	elseif a.action == "goto" and id and not ctx.isConsole then
		for _, p in Core.places.list() do
			if p.id == id then
				return answer(ctx, Core.life.teleport(ctx.source, p), nil, L("done.place_went", { id = id }))
			end
		end
		return ctx.reply(L("error.not_found"))
	elseif a.action == "list" then
		local list = Core.places.list(a.what)
		for i, p in list do
			if i > 40 then
				ctx.reply(L("staff.more", { count = #list - 40 }))
				break
			end
			ctx.reply(L("staff.place", { id = p.id, type = p.type, name = p.name, label = p.label, at = string.format("%.0f, %.0f, %.0f", p.x, p.y, p.z) }))
		end
		return ctx.reply(L("staff.places", { count = #list, types = list_types() }))
	end
	for _, line in place_help do
		ctx.reply(line)
	end
	ctx.reply(L("staff.types", { types = list_types() }))
end)

---------------------------------------------------------------------------
-- The server's owner
---------------------------------------------------------------------------

staff("ped", "Look like anyone in the game; with nothing, like yourself again", {
	{ name = "name", type = "string", optional = true, help = "a name of config/peds.luau, or a hash" },
}, function(ctx, a)
	if ctx.isConsole then
		return
	end
	local own = character(ctx.player)
	local model, preset = own.model, own.preset
	if a.name then
		preset = nil
		local hex = a.name:lower():gsub("^0x", "")
		model = Config.peds[a.name:lower()] or (#hex == 16 and hex:match("^%x+$"))
	end
	if not model then
		return ctx.reply(L("ped.unknown", { name = (a.name or ""):sub(1, 60) }))
	end
	net.emit(ctx.source, "leonidamp:body:look", model, preset)
end)

LeonidaMP.registerCommand("admin", {
	help = "The staff's menu",
	permission = "command.admin",
	playersOnly = true,
}, function(ctx)
	if Core.ready then
		Core.admin.open(ctx.player)
	end
end)

staff("saveall", "Save every character now", {}, function(ctx)
	answer(ctx, true, nil, L("done.saved", { count = Core.life.saveAll() }))
end)

staff("leonidamp", "The state of the framework", {}, function(ctx)
	local playing, choosing = 0, 0
	for _, s in Core.sessions do
		if s.character then
			playing += 1
		else
			choosing += 1
		end
	end
	ctx.reply(L("staff.status", { version = Core.version, playing = playing, choosing = choosing }))
	ctx.reply(L("staff.db", { status = L(if Core.db.broken then "staff.db_broken" elseif Core.db.healthy then "staff.db_ok" else "staff.db_error"), waiting = Core.db.waiting(), lost = Core.db.lost }))
	ctx.reply(L("staff.place_types", { count = #Core.places.list(), types = list_types() }))
end)
