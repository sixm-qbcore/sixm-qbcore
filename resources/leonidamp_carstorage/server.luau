-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Trunks and gloveboxes are stashes of leonidamp_core, so every move of an item is the core's own. This decides who
-- opens which, and takes the view away again when that ends.
--
-- An owned vehicle's stashes are named after its id and plate and go where it goes. One without papers gets a name
-- made of random digits that is used once and emptied when the vehicle goes.

local EVERY = 500 -- milliseconds between two looks at who has something open
local PROOF = 3 -- seconds someone sits in a vehicle before no word of papers means it has none
local RUN = "leonidamp_carstorage:run" -- in the server's own data, which a restart of this resource leaves alone

local function dictionary()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local say = LM.messages(dictionary, Config.text.en)
local rpc = LM.sdk.call
local distance = LM.sdk.distance

---------------------------------------------------------------------------
-- Sizes
---------------------------------------------------------------------------

local classes, models, labels = nil, nil, {} -- by model hash, once the core can say which name is which hash

local function hash(text: any): string?
	return type(text) == "string" and text:match("^%x+$") and text:lower() or nil
end

local function index(): boolean
	if classes then
		return true
	end
	local names = LM.core.vehicleModels()
	if type(names) ~= "table" then
		return false
	end
	local function of(name: any): string?
		local entry = type(name) == "string" and (names[name] or names[name:lower()])
		return if entry then hash(entry.model) else hash(name)
	end
	classes, models = {}, {}
	for _, entry in names do
		local model = hash(entry.model)
		if model and type(entry.label) == "string" then
			labels[model] = labels[model] or entry.label
		end
	end
	for class, list in Config.fleet or {} do
		for _, name in list do
			local model = of(name)
			if model then
				classes[model] = class
			end
		end
	end
	for name, size in Config.byModel or {} do
		local model = of(name)
		if model then
			models[model] = size
		end
	end
	return true
end

local function good(size: any): boolean
	return type(size) == "table" and LM.sdk.int(size.slots, 1, 200) ~= nil and LM.sdk.int(size.maxWeight, 1, 1000000000) ~= nil
end

-- {slots, maxWeight} of a model's rear or cabin storage, or nil when it has none.
local function size_of(model: string, kind: string)
	local size = models[model]
	if size == nil then
		size = Config.room[classes[model] or Config.default]
	end
	if not good(size) then
		return nil
	elseif kind == "rear" then
		return size
	elseif size.cabin == false then
		return nil
	end
	return if good(size.cabin) then size.cabin else Config.cabin
end

---------------------------------------------------------------------------
-- Which vehicle it is
---------------------------------------------------------------------------

local owned = {} -- shared object -> id of the vehicle with papers it is
local bare = {} -- shared object -> true: it certainly has none
local riders = {} -- player number -> {object, since, seen}: `seen` when this script watched them get in
local first = true -- the next look finds those who sat somewhere before this script ran
local facing = {} -- shared object -> {heading, pos}, as its last driver left it
local scannedAt = -math.huge

local function learn(v)
	if type(v) == "table" and v.state == "out" and type(v.object) == "number" then
		owned[v.object], bare[v.object] = v.id, nil
	end
end

LM.events.on("vehicleEntered", function(_, v)
	learn(v)
end)
LM.events.on("playerLoaded", function(p)
	for _, v in p:getVehicles() or {} do
		learn(v)
	end
end)

-- The core says within a second when someone sits in a vehicle with papers. Silence for longer is an answer too, but
-- only about people this script saw getting in.
local function watch_seats()
	local here = {}
	for _, p in players() do
		local seat = type(p.car) == "table" and p.car
		if seat and LM.player(p.id) then
			local r = riders[p.id]
			if not r or r.object ~= seat.object then
				r = { object = seat.object, since = now(), seen = not first }
			end
			here[p.id] = r
			if r.seen and not owned[r.object] and not bare[r.object] and now() - r.since >= PROOF then
				bare[r.object] = true
			end
			if seat.driver and p.pos and tonumber(p.heading) then
				facing[r.object] = { heading = p.heading, pos = p.pos }
			end
		end
	end
	riders, first = here, false
end

-- Waits. The papers of `object` as they are now; false when it has none; nil and why when that can't be told.
local function papers_of(object: number)
	local id = owned[object]
	if not id and not bare[object] and now() - scannedAt > 3 then
		scannedAt = now()
		for _, p in LM.players.getPlayers() do
			for _, v in p:getVehicles() or {} do
				learn(v)
			end
		end
		id = owned[object]
	end
	if not id then
		if bare[object] then
			return false
		end
		return nil, "unknown"
	end
	local v, why = LM.vehicles.get(id)
	if not v then
		return nil, if why == "not_found" then "noVehicle" else "failed"
	elseif v.state ~= "out" or v.object ~= object then
		return nil, "noVehicle"
	end
	return v
end

---------------------------------------------------------------------------
-- Storage of vehicles without papers
---------------------------------------------------------------------------

local loose = {} -- shared object -> {token, model, busy}. busy: how many are being shown it now
local dirty = {} -- token -> true, or "busy" while it is being emptied: its vehicle is gone, what is in it has to go
local clean = {} -- tokens of vehicles that are gone, certainly empty: used again, else each would leave rows for good

-- Numbers of vehicles start again with the server, and so must this. The mark is in the server's own memory.
local function run_mark(): (string, boolean)
	local mark = player_data.get(0, RUN)
	if type(mark) == "string" then
		return mark, true
	end
	mark = random.token(8)
	player_data.set(0, RUN, mark)
	return mark, false
end
local run, same_run = run_mark()

local function remember_loose()
	local list = {}
	for object, l in loose do
		table.insert(list, { object = object, token = l.token, model = l.model })
	end
	for token in dirty do
		table.insert(list, { token = token })
	end
	for _, token in clean do
		table.insert(list, { token = token })
	end
	store.set("loose", { run = run, list = list })
end

-- Waits. Empties what nobody can open any more. Tried again until it is done, also by the next start.
local function throw_away(token: string)
	if dirty[token] ~= true then
		return -- done meanwhile, and maybe in use again
	end
	dirty[token] = "busy"
	local ok = true
	for _, kind in { "rear", "cabin" } do
		local id = `carstorage:{kind}:loose:{token}`
		local inside = rpc("inventory.get", id)
		-- Clearing one that nobody used would only make a row for it.
		ok = ok and inside ~= nil and (next(inside.items) == nil or rpc("inventory.clear", id) ~= nil)
	end
	-- Any read of the core waits until what was asked before is on its disk.
	if ok and rpc("society.history", "leonidamp_carstorage", 1) then
		dirty[token] = nil
		table.insert(clean, token)
		remember_loose()
		return
	end
	dirty[token] = true
	LM.lifecycle.after(5000, function()
		LM.events.thread(throw_away, token)
	end)
end

do
	local kept = store.get("loose")
	if type(kept) == "table" and type(kept.list) == "table" then
		for _, l in kept.list do
			local o = l.object and object(l.object)
			if same_run and kept.run == run and o and o.model == l.model then
				loose[l.object], bare[l.object] = { token = l.token, model = l.model }, true
			else
				-- After a crash one that was empty may not be.
				dirty[l.token] = true
			end
		end
	end
	remember_loose()
end

---------------------------------------------------------------------------
-- Who, and from where
---------------------------------------------------------------------------

local function able(p): boolean
	return p.source ~= nil and LM.player(p.source) == p and not p.metadata.isDead and not p.metadata.cuffed
		and not p.metadata.leonidamp_jail
end

local SETTLE = 3 -- seconds leonidamp_keys has after a start to hear of the service vehicles
local keysSince = -math.huge -- when leonidamp_keys was last seen missing or starting
local service = {} -- shared object -> true: a service vehicle
LM.lifecycle.listen("other_resource_started", function(name)
	if name == "leonidamp_keys" then
		keysSince = now()
	end
end)

-- A key to this one car that its owner gave for longer, kept by leonidamp_residence. leonidamp_keys knows of it only once
-- somebody has sat in the car.
local function given(p, v): boolean
	local ok, has = pcall(call, "leonidamp_residence", "carKey", p.citizenid, v.id, v.citizenid)
	return ok and has == true
end

-- Whether they may open vehicle `object`. `v`: its papers, or false.
local function allowed(p, object_: number, v): boolean
	if Config.staff ~= "" and p:can(Config.staff) then
		return true
	end
	if p.job.onDuty == true and p.job.type ~= nil and table.find(Config.police, p.job.type)
		and select(2, pcall(call, "leonidamp_jobs", "barred", p.source)) ~= true then
		return true
	end
	local called, has, word, owner = pcall(call, "leonidamp_keys", "hasKey", p.source, object_)
	if not called or (has == nil and word ~= "unknown") then
		-- It isn't running.
		has, owner, keysSince = nil, nil, now()
	end
	if v then
		-- A key goes with an owner: after a sale the old one's keys, and their own, are nothing.
		return v.citizenid == p.citizenid or (Config.keyHolders and ((has == true and owner == v.citizenid) or given(p, v)))
	end
	-- Only leonidamp_keys can tell a service vehicle from one that is nobody's, once leonidamp_jobs has told it.
	if has ~= nil then
		service[object_] = true
	end
	return has == true or (has == nil and not service[object_] and now() - keysSince > SETTLE)
end

-- Nil when player `source` stands where the trunk of `o` can be reached, else what to tell them.
local function at_rear(source: number, o, reach: number, anySide: boolean?): string?
	local p = player(source)
	if not p or not p.pos or not o or o.kind ~= "vehicle" or o.zone ~= p.zone or distance(p.pos, o.pos) > reach then
		return "noVehicle"
	elseif type(p.car) == "table" then
		return "inVehicle"
	end
	local f = not anySide and facing[o.id]
	if f and distance(f.pos, o.pos) < 2 then
		-- Degrees from the north, turning left: it looks along (-sin, cos).
		local h = math.rad(f.heading)
		local ahead = (p.pos.x - o.pos.x) * -math.sin(h) + (p.pos.y - o.pos.y) * math.cos(h)
		if ahead > -Config.behind then
			return "notBehind"
		end
	end
	return nil
end

local function rear_here(source: number): (number?, string?)
	local p = player(source)
	if not p or not p.pos then
		return nil, "noVehicle"
	elseif type(p.car) == "table" then
		return nil, "inVehicle"
	end
	local best, least, why = nil, math.huge, "noVehicle"
	for _, o in objects() do
		if o.kind == "vehicle" and o.zone == p.zone then
			local d = distance(p.pos, o.pos)
			if d <= Config.reach and d < least then
				local no = at_rear(source, o, Config.reach)
				if not no then
					best, least = o.id, d
				elseif not best then
					why = no
				end
			end
		end
	end
	return best, if best then nil else why
end

local function in_cabin(source: number): (number?, string?)
	local p = player(source)
	local seat = p and type(p.car) == "table" and p.car
	if not seat then
		return nil, "notInVehicle"
	elseif not seat.driver and not Config.cabin.passenger then
		return nil, "frontSeat"
	end
	return seat.object
end

-- Nil while they are where they must be to have it open.
local function misplaced(source: number, kind: string, object_: number, opening: boolean): string?
	if kind == "rear" then
		return at_rear(source, object(object_), if opening then Config.reach else Config.leave, not opening)
	end
	local seat, why = in_cabin(source)
	return if seat == object_ then nil else why or "notInVehicle"
end

---------------------------------------------------------------------------
-- What is open
---------------------------------------------------------------------------

local views = {} -- player number -> {player, object, kind, id}
local opening = {} -- player number -> the player, while the core is being asked
local boots = {} -- shared object -> true while its boot is up

local function boot(object_: number, open: boolean)
	local o = Config.boot and object(object_)
	if o then
		LM.network.send(o.owner, "leonidamp_carstorage:boot", object_, open)
	end
end

local function settle_boots()
	local wanted = {}
	for _, view in views do
		if view.kind == "rear" then
			wanted[view.object] = true
		end
	end
	for id in boots do
		if not wanted[id] then
			boot(id, false)
		end
	end
	for id in wanted do
		if not boots[id] then
			boot(id, true)
		end
	end
	boots = wanted
end

local standin = Standin.new({
	prefix = "carstorage:shut:", key = "leonidamp_carstorage_owed", event = "leonidamp_carstorage:shut",
	label = function()
		return say("shut")
	end,
})

-- Waits. True when they no longer have it: see standin.luau. Someone cuffed or down loses it by the core's own rules.
local function shut(source: number, view): boolean
	local p = view.player
	if LM.player(source) ~= p then
		if views[source] == view then
			views[source] = nil
		end
		return true
	end
	if not standin.open(p) then
		return false
	end
	if views[source] == view then
		views[source] = nil
	end
	return true
end

-- Waits.
local function review(source: number, view)
	local fine = able(view.player) and not misplaced(source, view.kind, view.object, false)
	if fine then
		local v = view.papers
		if v then
			local fresh, why = LM.vehicles.get(v.id)
			if fresh then
				view.papers = fresh
				fine = fresh.state == "out" and fresh.object == view.object
			else
				fine = why ~= "not_found"
			end
		end
		fine = fine and allowed(view.player, view.object, view.papers)
	end
	if not fine and views[source] == view then
		shut(source, view)
	end
end

local function look()
	watch_seats()
	for source, view in views do
		if not view.busy then
			view.busy = true
			LM.events.thread(function()
				local ok, problem = pcall(review, source, view)
				view.busy = nil
				if not ok then
					error(problem, 0)
				end
			end)
		end
	end
	settle_boots()
end
LM.lifecycle.every(EVERY, look)

-- They shut it themselves. One asked for at this moment is noted after this and simply looked at once too often.
LM.network.listen("leonidamp:inv:close", function(source)
	views[source] = nil
end)
-- What stands on a player's screen now. A bag or a home's storage in place of the trunk: no longer ours to shut there.
local onScreen = {} -- player number -> stash id
LM.lifecycle.listen("leonidamp:stashOpened", function(source, id)
	onScreen[source] = id or false
	local view = views[source]
	if view and view.stash ~= id then
		views[source] = nil
	end
end)
LM.events.on("playerUnloaded", function(_, _, source)
	views[source], opening[source], onScreen[source] = nil, nil, nil
end)

-- Waits. Returns what to tell them when it can't be. `wanted`: the vehicle they mean, not the nearest one.
local function open(p, kind: string, wanted: number?): string?
	local source = p.source
	if not able(p) then
		return "unable"
	elseif not standin.meet(p) then
		return "failed"
	end
	local id, why
	if kind == "rear" and wanted then
		id, why = wanted, at_rear(source, object(wanted), Config.reach)
		id = if why then nil else id
	elseif kind == "rear" then
		id, why = rear_here(source)
	else
		id, why = in_cabin(source)
	end
	if not id then
		return why
	end
	local v
	v, why = papers_of(id)
	if v == nil then
		return why
	end
	-- That waited: look again.
	if not able(p) then
		return "unable"
	end
	local wrong = misplaced(source, kind, id, true)
	if wrong then
		return wrong
	end
	local o = object(id)
	local model = o and hash(o.model)
	if not model or not index() then
		return "failed"
	end
	local size = size_of(model, kind)
	if not size or (not v and not Config.temporary) then
		return if kind == "rear" then "noRear" else "noCabin"
	end
	if not allowed(p, id, v) then
		return "locked"
	end
	local name, label, l
	if v then
		name, label = `carstorage:{kind}:{v.id}:{v.plate:gsub("%s", "")}`, `{v.label} {v.plate}`
	else
		if not loose[id] then
			loose[id] = { token = table.remove(clean) or random.token(16), model = o.model, busy = 0 }
			remember_loose()
		end
		l = loose[id]
		l.busy = (l.busy or 0) + 1
		name, label = `carstorage:{kind}:loose:{loose[id].token}`, labels[model] or say("plain")
	end
	local done, ok, no = pcall(p.openStash, p, name, { label = say(kind, { label = label }), slots = size.slots, maxWeight = size.maxWeight, kind = if kind == "rear" then "trunk" else "glovebox" })
	if l then
		l.busy -= 1
	end
	if not done then
		error(ok, 0)
	elseif not ok and no ~= "timeout" then
		return "failed"
	end
	-- Without an answer it may still open, so it is watched all the same.
	local view = { player = p, object = id, kind = kind, papers = v, stash = name }
	if LM.player(source) == p and (onScreen[source] == nil or onScreen[source] == name) then
		views[source] = view
		review(source, view) -- everything may have changed while the core opened it
		settle_boots()
	end
	return nil
end

local function ask(p, kind: string, wanted: number?): boolean
	local source = p.source
	if not source or opening[source] then
		return false
	end
	if not LM.events.cooldown(source, "open", 1) then
		LM.ui.notify(p, say("slowDown"), "warning")
		return false
	end
	opening[source] = p
	LM.events.thread(function()
		local ok, why = pcall(open, p, kind, wanted)
		if opening[source] == p then
			opening[source] = nil
		end
		if not ok then
			error(why, 0)
		elseif why and p.source then
			LM.ui.notify(p, say(why), if why == "locked" or why == "failed" then "error" else "warning")
		end
	end)
	return true
end

on("object_removed", function(id)
	owned[id], bare[id], facing[id], boots[id], service[id] = nil, nil, nil, nil, nil
	local l = loose[id]
	if not l then
		return
	end
	loose[id] = nil
	dirty[l.token] = true
	remember_loose()
	LM.events.thread(function()
		-- Until nobody has it open: who is just being shown it, and who is cuffed, which the core sees to.
		repeat
			local any = (l.busy or 0) > 0
			for source, view in table.clone(views) do
				if view.object == id and not shut(source, view) then
					any = true
				end
			end
			LM.events.wait(if any then 300 else 1100)
		until not any
		throw_away(l.token)
	end)
end)

LM.events.on("ready", function()
	-- The core brings every vehicle in when it starts, so what was known of them is of no use.
	table.clear(owned)
	for id in table.clone(bare) do
		if not loose[id] then
			bare[id] = nil
		end
	end
	riders, first = {}, true
	for token in dirty do
		LM.events.thread(throw_away, token)
	end
end)

-- Nobody would watch over what is still open.
on("resource_stopping", function()
	local people = {}
	for _, view in views do
		table.insert(people, view.player)
	end
	for _, p in opening do
		table.insert(people, p)
	end
	standin.stopping(people)
	for id in boots do
		boot(id, false)
	end
end)

---------------------------------------------------------------------------
-- How it is asked for
---------------------------------------------------------------------------

-- For the core's inventory: which of the two could be asked for from where they are. Asking is what opens it, and says why not.
provide("near", function(source)
	local p = type(source) == "number" and LM.player(source)
	if not p or not able(p) then
		return {}
	end
	return { rear = rear_here(source) ~= nil, cabin = in_cabin(source) ~= nil }
end)

for _, kind in { "rear", "cabin" } do
	local help = if kind == "rear" then "helpRear" else "helpCabin"
	LM.events.registerCommand(Config.commands[kind], {
		playersOnly = true,
		help = function()
			return say(help)
		end,
	}, function(ctx)
		ask(ctx.player, kind)
	end)
	-- For a menu: true when the player's request was taken on. They are told themselves when it is refused.
	-- `object`, for the rear: that vehicle, not the nearest one.
	provide(if kind == "rear" then "openRear" else "openCabin", function(source, object)
		local p = type(source) == "number" and LM.player(source)
		return p ~= nil and p ~= false and ask(p, kind, if type(object) == "number" then object else nil)
	end)
end
