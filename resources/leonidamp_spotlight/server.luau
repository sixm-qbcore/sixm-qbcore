-- The register of what can be looked at, which game is told what, and the check of every pick. A player's game finds
-- what they look at and shows the list; it decides nothing.

local word = Focus.word
local CELL = 64 -- metres. A game is told of what stands in its square and the eight around it
local CHUNK = 30 -- things in one message

local rows = {} -- number -> thing. A number is never used twice, so a pick can't reach a later thing of the same id
local byKey = {} -- owner/id -> number
local count, owned, last = 0, {}, 0
local everywhere, cells = {}, {} -- numbers, and the same by square
local watchers = {} -- player number -> {told, cell, zone}

---------------------------------------------------------------------------
-- Where things are
---------------------------------------------------------------------------

local function cell_of(at): number
	return (at.x // CELL) * 65536 + at.y // CELL
end

local function unplace(row)
	local list = if row.cell then cells[row.cell] else everywhere
	if list then
		list[row.n] = nil
		if row.cell and next(list) == nil then
			cells[row.cell] = nil
		end
	end
end

local function place(row, cell: number?)
	unplace(row)
	row.cell = cell
	local list = everywhere
	if cell then
		list = cells[cell] or {}
		cells[cell] = list
	end
	list[row.n] = true
end

local function person(id: number)
	return type(npc) == "table" and type(npc.get) == "function" and npc.get(id) or nil
end

local function vehicle(id: any)
	local o = Focus.whole(id) and type(object) == "function" and object(id)
	return if o and o.kind == "vehicle" and o.pos then o else nil
end

-- Where a thing is now and in which zone of the server: {x, y, z}, zone. `what`: what the game says it looked at. Nil:
-- there is no such thing, or this one isn't it.
local function locate(source: number, row, what)
	if row.kind == "zone" then
		return row.at, row.bucket
	elseif row.kind == "npc" then
		local who = person(row.npc)
		return who and { x = who.x, y = who.y, z = who.z }, who and who.zone
	elseif row.kind == "vehicle" then
		local o = vehicle(what.vehicle)
		if not o or (row.vehicle and row.vehicle ~= o.id) then
			return nil
		end
		return o.pos, o.zone
	elseif row.kind == "player" then
		local id = what.player
		local who = Focus.whole(id) and id ~= source and (not row.player or row.player == id) and LM.player(id) and player(id)
		return who and who.pos, who and who.zone
	end
	-- The server doesn't know where objects of the game's world are. Only the player's distance to that place is checked.
	local at = what.model == row.model and Focus.point(what) or nil
	for _, known in at and row.places or {} do
		if Focus.gap(known, at) <= 1.5 then
			return known, nil
		end
	end
	return if row.places then nil else at, nil
end

---------------------------------------------------------------------------
-- Who is told what
---------------------------------------------------------------------------

local function visible(row, source: number, zone: number): boolean
	return (row.players == nil or row.players[source] == true) and (row.bucket == nil or row.bucket == zone)
		and row.player ~= source
end

local function public(row)
	local options = {}
	for i, o in row.options do
		options[i] = { id = o.id, label = o.label, icon = o.icon, description = o.description, asks = (o.when ~= nil or row.places ~= nil) or nil }
	end
	local who = row.npc and person(row.npc)
	return {
		n = row.n, kind = row.kind, at = if who then Focus.point(who) else row.at, radius = row.radius, model = row.model, vehicle = row.vehicle, player = row.player,
		npc = row.npc, distance = row.distance, title = row.title, options = options,
	}
end

local function sync(source: number, w)
	local who = player(source)
	if not who then
		return
	end
	local zone, wanted = who.zone or 0, {}
	local function gather(list)
		for n in list or {} do
			if visible(rows[n], source, zone) then
				wanted[n] = true
			end
		end
	end
	gather(everywhere)
	w.zone, w.cell = zone, who.pos and cell_of(who.pos)
	if who.pos then
		for x = -1, 1 do
			for y = -1, 1 do
				gather(cells[w.cell + x * 65536 + y])
			end
		end
	end
	local gone, new = {}, {}
	for n in w.told do
		if not wanted[n] then
			table.insert(gone, n)
		end
	end
	for n in wanted do
		if not w.told[n] then
			table.insert(new, n)
		end
	end
	w.told = wanted
	if #gone > 0 then
		LM.network.send(source, "leonidamp_spotlight:gone", gone)
	end
	table.sort(new)
	for from = 1, #new, CHUNK do
		local list = {}
		for i = from, math.min(#new, from + CHUNK - 1) do
			table.insert(list, public(rows[new[i]]))
		end
		LM.network.send(source, "leonidamp_spotlight:things", list)
	end
end

-- Many changes in one moment are told together.
local planned = false
local function changed()
	if planned then
		return
	end
	planned = true
	LM.lifecycle.after(100, function()
		planned = false
		for source, w in watchers do
			sync(source, w)
		end
	end)
end

local turn = 0
LM.lifecycle.every(1000, function()
	turn += 1
	if turn % 5 == 0 then
		-- People of the server can be moved by whoever made them.
		for _, row in rows do
			local who = row.kind == "npc" and person(row.npc)
			local cell = who and cell_of(who)
			if cell and cell ~= row.cell then
				place(row, cell)
				changed()
			end
		end
	end
	for source, w in watchers do
		local who = player(source)
		if who and ((who.zone or 0) ~= w.zone or (who.pos and cell_of(who.pos) ~= w.cell)) then
			sync(source, w)
		end
	end
end)

LM.network.limit("leonidamp_spotlight:hello", 3, 5000)
LM.network.listen("leonidamp_spotlight:hello", function(source)
	watchers[source] = { told = {} }
	LM.network.send(source, "leonidamp_spotlight:reset")
	sync(source, watchers[source])
end)

---------------------------------------------------------------------------
-- The register
---------------------------------------------------------------------------

Register = {}

-- Where a resource has spots of its own.
function Register.spots(owner: string)
	local list = {}
	for _, row in rows do
		if row.owner == owner and row.at then
			table.insert(list, row.at)
		end
	end
	return list
end
Register.spotsChanged = nil -- builtin.luau hears of spots of others

local function drop(n: number)
	local row = rows[n]
	if row.at and row.owner ~= resource and Register.spotsChanged then
		Register.spotsChanged()
	end
	unplace(row)
	rows[n], byKey[row.owner .. "/" .. row.id] = nil, nil
	count -= 1
	owned[row.owner] -= 1
	changed()
end

local function models(but: string): number
	local seen, n = { [but] = true }, 0
	for _, row in rows do
		if row.model and not seen[row.model] then
			seen[row.model] = true
			n += 1
		end
	end
	return n
end

-- True, or false and why. The same id again takes the place of the one before; if nothing a player sees is different,
-- no game hears of it.
function Register.add(owner: string, spec: any)
	local row, why = Focus.read(spec)
	if not row then
		return false, why
	end
	local cell = row.at and cell_of(row.at)
	if row.npc then
		local who = person(row.npc)
		if not who then
			return false, "unknown_npc"
		end
		cell = cell_of(who)
	elseif row.vehicle and not vehicle(row.vehicle) then
		return false, "unknown_vehicle"
	elseif row.player and not player(row.player) then
		return false, "unknown_player"
	elseif row.model and models(row.model) >= Config.mostModels then
		return false, "too_many_models"
	end
	local key = owner .. "/" .. row.id
	-- The core has up to 1000 places: our own lines count for the whole only.
	if not byKey[key] and ((owner ~= resource and (owned[owner] or 0) >= Config.mostPerResource) or count >= Config.most) then
		return false, "full"
	end
	local old = rows[byKey[key] or 0]
	if old and Focus.mark(old) == Focus.mark(row) then
		old.handler, old.data, old.options, old.players = row.handler, row.data, row.options, row.players
		changed() -- `players` may be others
		return true
	elseif old then
		drop(old.n)
	end
	last += 1
	row.n, row.owner = last, owner
	rows[last], byKey[key] = row, last
	count += 1
	owned[owner] = (owned[owner] or 0) + 1
	place(row, cell)
	changed()
	if row.at and owner ~= resource and Register.spotsChanged then
		Register.spotsChanged()
	end
	return true
end

function Register.remove(owner: string, id: any): boolean
	local n = type(id) == "string" and byKey[owner .. "/" .. id]
	if not n then
		return false
	end
	drop(n)
	return true
end

function Register.has(owner: string, id: any): boolean
	return type(id) == "string" and byKey[owner .. "/" .. id] ~= nil
end

function Register.clear(owner: string): number
	local mine = {}
	for n, row in rows do
		if row.owner == owner then
			table.insert(mine, n)
		end
	end
	for _, n in mine do
		drop(n)
	end
	return #mine
end

function Register.show(owner: string, id: any, players: any)
	local row = type(id) == "string" and rows[byKey[owner .. "/" .. id]]
	local set = Focus.players(players)
	if not row then
		return false, "unknown"
	elseif set == false then
		return false, "bad_players"
	end
	row.players = set
	changed()
	return true
end

-- The platform says who calls: nobody can add or take away in another's name.
local function open(fn)
	return function(...)
		local owner = type(invoking) == "function" and invoking()
		if not owner then
			return false, "unknown_caller"
		end
		return fn(owner, ...)
	end
end
provide("add", open(Register.add))
provide("remove", open(Register.remove))
provide("clear", open(Register.clear))
provide("show", open(Register.show))
provide("has", open(Register.has))

---------------------------------------------------------------------------
-- What a player's game asks
---------------------------------------------------------------------------

-- What it is on, by the server's own knowledge, or nil and why: "gone", "hidden", "busy" or "far".
local function reach(source: number, row, what)
	local who = player(source)
	if not who or not who.pos or type(who.car) == "table" then
		return nil, "busy"
	end
	local zone = who.zone or 0
	if not visible(row, source, zone) then
		return nil, "hidden"
	end
	local at, there = locate(source, row, what)
	if not at or (there ~= nil and there ~= zone) then
		return nil, "gone"
	elseif Focus.gap(who.pos, at) > row.distance + Focus.size(row) + Config.slack then
		return nil, "far"
	end
	return {
		kind = row.kind, x = at.x, y = at.y, z = at.z, npc = row.npc, model = row.model,
		vehicle = if row.kind == "vehicle" then what.vehicle else nil, player = if row.kind == "player" then what.player else nil,
	}
end

-- Whether a line may be used now, and if not, maybe why, in words for the player.
local function suits(source: number, row, option, what): (boolean, string?)
	if not option.when then
		return true
	end
	local ok, yes, why = pcall(option.when, source, { id = row.id, option = option.id, data = row.data, what = what })
	if not ok then
		print(`{row.owner}: {row.id}/{option.id}: when: {yes}`)
	end
	if ok and yes == true then
		return true
	end
	return false, if ok then Focus.short(why, 120) else nil
end

-- Said to the player, not at every click.
local function refuse(source: number, text: string)
	local p = LM.player(source)
	if p and LM.events.cooldown(source, "refused", 1.5) then
		LM.ui.notify(p, text, "warning")
	end
end

local function free(source: number): boolean
	local p = LM.player(source)
	return p ~= nil and Focus.blocked(p.metadata) == nil
end

-- Which of the options with a condition fit now: {{number, option}, ...}, with a third value for one that shows but can't
-- be used: why.
LM.network.limit("leonidamp_spotlight:look", 20, 4000)
LM.network.listen("leonidamp_spotlight:look", function(source, token, numbers, what)
	if not Focus.whole(token) or type(numbers) ~= "table" or type(what) ~= "table" or numbers[25] ~= nil then
		return
	end
	local fit = {}
	-- Counted, never walked: `#` says nothing of a table with names, and theirs may have thousands.
	for i = 1, if free(source) then 24 else 0 do
		local n = numbers[i]
		if n == nil then
			break
		end
		local row = type(n) == "number" and rows[n]
		local thing = row and reach(source, row, what)
		for _, option in if thing then row.options else {} do
			local yes, why = true, nil
			if option.when then
				yes, why = suits(source, row, option, thing)
			end
			if (option.when or row.places) and (yes or why) then
				table.insert(fit, { n, option.id, why })
			end
		end
	end
	LM.network.send(source, "leonidamp_spotlight:fit", token, fit)
end)

LM.network.limit("leonidamp_spotlight:pick", 6, 2000)
LM.network.listen("leonidamp_spotlight:pick", function(source, n, id, what)
	if type(n) ~= "number" or type(id) ~= "string" or type(what) ~= "table" then
		return
	elseif not free(source) then
		return refuse(source, word("unable"))
	end
	local row = rows[n]
	local option = row and Focus.option(row, id)
	local thing, problem = nil, "gone"
	if option then
		thing, problem = reach(source, row, what)
	end
	if not thing then
		return refuse(source, word(if problem == "far" then "far" elseif problem == "busy" then "unable" else "changed"))
	end
	local yes, reason = suits(source, row, option, thing)
	if not yes then
		return refuse(source, reason or word("changed"))
	elseif not LM.events.cooldown(source, "pick", Config.pause) then
		return -- a double click
	end
	local ok, why = pcall(row.handler, source, { id = row.id, option = option.id, data = row.data, what = thing })
	if not ok then
		print(`{row.owner}: {row.id}/{option.id}: {why}`)
		local p = LM.player(source)
		if p then
			LM.ui.notify(p, word("failed"), "error")
		end
	end
end)

---------------------------------------------------------------------------
-- What goes away
---------------------------------------------------------------------------

local function forget(field: string, id: number)
	for n, row in table.clone(rows) do
		if row[field] == id then
			drop(n)
		end
	end
end

LM.lifecycle.listen("player_left", function(p)
	watchers[p.id] = nil
	for _, row in rows do
		if row.players then
			row.players[p.id] = nil -- the number can be somebody else's later
		end
	end
	forget("player", p.id)
end)
LM.lifecycle.listen("object_removed", function(id, _, parked)
	if not parked then -- a parked one comes back under the same number
		forget("vehicle", id)
	end
end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	Register.clear(name)
end)
-- Those who had things here before a restart add them again when they hear this.
LM.lifecycle.listen("resource_started", function()
	emit("leonidamp:spotlight:ready")
end)
