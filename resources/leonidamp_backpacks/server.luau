-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- One bag is always in exactly one place, and one owner of that fact says where:
--
--   an item in some inventory      an empty bag. leonidamp_core has it
--   on somebody's back             character metadata {id, kind}. leonidamp_core has it
--   on the ground                  a row of leonidamp_backpacks in this resource's database, state "world"
--
-- What is in a bag is the core's stash `backpacks:<id>`, wherever the bag is. An item never stands for a bag with
-- something in it, so no bag can be put into another one with its contents.
--
-- Item and back change in one call of the core. Everything else spans two characters or two databases: a row says
-- what is meant to happen before anything does, and `settle` reads what has become of it. It is the same after an
-- error, a missing answer or a crash.

local META = "leonidamp_backpack"
local NAME = "leonidamp_backpacks"
local SEEN = 10 -- metres from which a game is told of bags on the ground

local function dictionary()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local say = LM.messages(dictionary, Config.text.en)
local rpc = LM.sdk.call
local distance = LM.sdk.distance

local bags = {} -- id -> {id, kind, state, holder, target, x, y, z, at, n, busy, prop}: what the table has, no more
local ready = false
local numbered = 0

---------------------------------------------------------------------------
-- Database
---------------------------------------------------------------------------

local function run(sql: string, values): boolean
	local _, why = LM.events.await(function(done)
		db.run(sql, values or {}, done)
	end)
	if why then
		print("database: " .. tostring(why))
	end
	return why == nil
end

-- Nothing is known to be on disk in the core until a read that waited behind it has answered.
-- A society's journal, one that needs not exist: whoever a bag was about may have been deleted meanwhile.
local function core_saved(): boolean
	return rpc("society.history", NAME, 1) ~= nil
end

local function write(bag): boolean
	return run(
		"INSERT INTO leonidamp_backpacks(id, kind, state, holder, target, x, y, z, at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?) "
			.. "ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, state = excluded.state, holder = excluded.holder, "
			.. "target = excluded.target, x = excluded.x, y = excluded.y, z = excluded.z, at = excluded.at",
		{ bag.id, bag.kind, bag.state, bag.holder, bag.target, bag.x, bag.y, bag.z, bag.at }
	)
end

---------------------------------------------------------------------------
-- Characters
---------------------------------------------------------------------------

local function worn_in(metadata: any)
	local bag = type(metadata) == "table" and metadata[META]
	if type(bag) ~= "table" or type(bag.id) ~= "string" or #bag.id ~= 32 or bag.id:find("[^%x]") or type(bag.kind) ~= "string" then
		return nil
	end
	return bag
end

-- Waits. The character as the core has it now, connected or not. Everything asked before is in it.
local function fresh(citizenid: string)
	local c, why = rpc("character.get", citizenid)
	return c, why
end

-- Waits. Sets what is on somebody's back, together with items going in and out of their pockets.
local function change(citizenid: string, bag, take, give)
	return rpc("exchange", citizenid, {
		meta = { [META] = if bag then { id = bag.id, kind = bag.kind } else false },
		take = take,
		give = give,
	}, "bag")
end

local function able(p): boolean
	return p.source ~= nil and LM.player(p.source) == p and not p.metadata.isDead and not p.metadata.cuffed
		and not p.metadata.leonidamp_jail
end

-- Where someone stands on their feet in the main world, or nil.
local function feet(p)
	local at = p.source and player(p.source)
	return at and at.pos and at.zone == 0 and type(at.car) ~= "table" and at or nil
end

-- One thing at a time for each character. Returns what `fn` does, or "busy".
local held = {}
local function alone(people, fn, ...)
	for _, id in people do
		if held[id] then
			return "busy"
		end
	end
	for _, id in people do
		held[id] = true
	end
	local result = table.pack(pcall(fn, ...))
	for _, id in people do
		held[id] = nil
	end
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

local standin = Standin.new({
	prefix = "backpacks:shut:", key = NAME .. "_owed", event = NAME .. ":shut",
	label = function()
		return say("nothing")
	end,
})

-- Waits. True once this player surely has no bag open: see standin.luau. Cuffed or down, the core shuts it itself
-- within a second.
local function shut(p): boolean
	for _ = 1, 4 do
		if not p.source or LM.player(p.source) ~= p then
			return true
		end
		local ok, why = standin.open(p)
		if ok then
			return true
		elseif why ~= "cuffed" and why ~= "is_down" then
			return why == "offline"
		end
		LM.events.wait(1200)
		if p.source and (p.metadata.cuffed or p.metadata.isDead) then
			return true
		end
	end
	return false
end

local views = {} -- player number -> {player, wearer, id}: who may still have a worn bag open
local loads = {} -- view -> true, while the core is still opening it. In here even when it is in `views` no more

-- Waits. The same for everyone who may look into this bag. Set `held` for whoever wears it before.
local function shut_all(id: string, wearer): boolean
	-- One that is still on its way would open after it was shut.
	for i = 1, 121 do
		local any = false
		for view in loads do
			any = any or view.id == id
		end
		if not any then
			break
		elseif i == 121 then
			return false
		end
		LM.events.wait(100)
	end
	local ok = shut(wearer)
	for source, view in table.clone(views) do
		if view.id == id and view.player ~= wearer then
			ok = shut(view.player) and ok
		end
		if view.id == id and views[source] == view then
			views[source] = nil
		end
	end
	return ok
end

local function room(kind: string)
	return Config.kinds[kind] or { slots = 40, maxWeight = 50000 }
end
local function name_of(kind: string): string
	return if Config.kinds[kind] then say(kind) else kind
end

---------------------------------------------------------------------------
-- Settling
---------------------------------------------------------------------------

local function present(bag)
	local can = type(prop) == "table" and type(prop.place) == "function"
	local model = room(bag.kind).ground
	if bag.state == "world" and not bag.busy and bags[bag.id] == bag then
		if can and model and not bag.prop then
			local ok, number = pcall(prop.place, {
				model = "0x" .. model, x = bag.x, y = bag.y, z = bag.z - Config.world.down,
				zone = 0, frozen = true, solid = false, distance = Config.world.distance,
			})
			bag.prop = if ok then number else nil
			if not ok and not bag.told then
				bag.told = true
				print("a bag has no object on the ground, only its prompt: " .. tostring(number))
			end
		end
	elseif bag.prop then
		pcall(prop.remove, bag.prop)
		bag.prop = nil
	end
end

-- Waits. Reads who has the bag and writes that down. "holder", "target" or "world"; nil when it can't be told yet.
local function decide(bag): string?
	for _ = 1, 4 do
		local people = {}
		for _, side in { "holder", "target" } do
			local id = bag[side]
			if id ~= "" then
				local c, why = fresh(id)
				if not c and why ~= "not_found" then
					return nil
				end
				people[side] = c
			end
		end
		if not core_saved() then
			return nil
		end
		for side, c in people do
			local on = worn_in(c.metadata)
			if on and on.id == bag.id then
				if not run("DELETE FROM leonidamp_backpacks WHERE id = ?", { bag.id }) then
					return nil
				end
				bags[bag.id] = nil
				return side
			end
		end
		-- On nobody's back. Between two people it still goes to one of them, if either can take it.
		local next_ = nil
		if bag.state == "moving" then
			for _, side in { "target", "holder" } do
				if not next_ and people[side] and not worn_in(people[side].metadata) then
					next_ = bag[side]
				end
			end
		end
		if not next_ then
			if not run("UPDATE leonidamp_backpacks SET state = 'world', target = '' WHERE id = ?", { bag.id }) then
				return nil
			end
			bag.state, bag.target = "world", ""
			return "world"
		end
		change(next_, bag)
	end
	return nil
end

-- Waits. `decide`, and if it can't tell, again every few seconds until it can. Nobody else touches the bag until then.
local settle
local function later(bag)
	LM.lifecycle.after(5000, function()
		LM.events.thread(function()
			local people = if bag.state == "moving" then { bag.holder, bag.target } else {}
			if alone(people, settle, bag) == "busy" then
				later(bag)
			end
		end)
	end)
end
settle = function(bag): string?
	local ok, where = pcall(decide, bag)
	if ok and where then
		bag.busy = nil
		present(bag)
		return where
	end
	if not ok then
		print("error: " .. tostring(where))
	end
	later(bag)
	return nil
end

local function new_bag(on, state: string, holder: string, target: string, at)
	numbered += 1
	local bag = {
		id = on.id, kind = on.kind, state = state, holder = holder, target = target,
		x = at.x, y = at.y, z = at.z, at = os.time(), n = numbered, busy = true,
	}
	bags[bag.id] = bag
	return bag
end

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------

-- Each of these waits and returns the key of what to tell them, and true when it worked.

-- What they wear, when it isn't on its way somewhere; nil and why not.
local function bag_on(p)
	local c = fresh(p.citizenid)
	if not c then
		return nil, "failed"
	end
	local on = worn_in(c.metadata)
	if not on then
		return nil, "nothing"
	elseif bags[on.id] then
		return nil, "busy"
	end
	return on
end

-- The same for something they do with it themselves.
local function own_bag(p)
	local on, why = bag_on(p)
	if on and not able(p) then
		return nil, "unable"
	end
	return on, why
end

local function is_empty(on): boolean?
	local inside = rpc("inventory.get", "backpacks:" .. on.id)
	if not inside then
		return nil
	end
	return next(inside.items) == nil
end

local function reason(why: any): string
	return if why == "no_room" or why == "too_heavy" then why else "failed"
end

-- Ids of bags that were folded away, to be used again: else each would leave a row in the core for good. An id is in
-- the table only while nothing has it, on the disk of the core as well.
local spare = {}

-- Waits.
local function lend(): string
	local id = table.remove(spare)
	if id and run("DELETE FROM leonidamp_backpacks_spare WHERE id = ?", { id }) and is_empty({ id = id }) then
		return id
	end
	return random.token(16)
end

local function hand_in(id: string)
	LM.events.thread(function()
		if core_saved() and run("INSERT INTO leonidamp_backpacks_spare(id) VALUES(?) ON CONFLICT(id) DO NOTHING", { id }) then
			table.insert(spare, id)
		end
	end)
end

local function wear(p, kind: string)
	local on, why = own_bag(p)
	if not on and why ~= "nothing" then
		return why
	elseif not able(p) then
		return "unable"
	end
	local back = nil
	if on then
		if on.kind == kind then
			return "same"
		end
		-- Another kind instead, if there is nothing in this one.
		if not shut_all(on.id, p) then
			return "failed"
		end
		local empty = is_empty(on)
		if not empty then
			return if empty == nil then "failed" else "notEmpty"
		end
		back = { { name = on.kind, count = 1 } }
	end
	local id = lend()
	local ok, no = change(p.citizenid, { id = id, kind = kind }, { { name = kind, count = 1 } }, back)
	if not ok then
		if no ~= "timeout" then
			hand_in(id)
		end
		return reason(no)
	elseif on then
		hand_in(on.id)
	end
	return "lifted", true
end

local function fold(p)
	local on, why = own_bag(p)
	if not on then
		return why
	elseif not shut_all(on.id, p) then
		return "failed"
	end
	-- Nobody can open it any more: that needs `held` to be free, and it is ours.
	local empty = is_empty(on)
	if not empty then
		return if empty == nil then "failed" else "notEmpty"
	end
	local ok, no = change(p.citizenid, nil, nil, { { name = on.kind, count = 1 } })
	if not ok then
		return reason(no)
	end
	hand_in(on.id)
	return "folded", true
end

-- Waits. The bag `on` of `wearer`, for `p` to look into.
local function show(p, wearer, on): string?
	local size = room(on.kind)
	local view = { player = p, wearer = wearer, id = on.id }
	local source = p.source
	views[source] = view -- before the core is asked: whoever shuts the bag must know of this one too
	loads[view] = true
	local guard = if p ~= wearer then select(2, pcall(call, "leonidamp_jobs", "guard", source)) else nil
	local done, ok, why = pcall(p.openStash, p, "backpacks:" .. on.id, { label = name_of(on.kind), slots = size.slots, maxWeight = size.maxWeight,
		guard = if type(guard) == "table" then guard else nil })
	while done and why == "timeout" do
		-- It may still open. The core answers this only when the bag is loaded, and by then it has.
		local _, no = rpc("inventory.get", "backpacks:" .. on.id)
		if no ~= "timeout" then
			break
		end
	end
	loads[view] = nil
	if not done then
		error(ok, 0)
	end
	if LM.player(source) ~= p then
		return "failed"
	elseif ok and views[source] == view then
		return nil
	elseif ok or why == "timeout" then
		-- It was shut before it was there, or nobody knows. `review` goes on trying if this fails.
		view.stale = true
		views[source] = view
		if shut(p) and views[source] == view then
			views[source] = nil
		end
		return if ok then nil else "failed"
	end
	if views[source] == view then
		views[source] = nil
	end
	return "failed"
end

local function open(p)
	if not standin.meet(p) then
		return "failed"
	end
	local on, why = own_bag(p)
	if not on then
		return why
	end
	why = show(p, p, on)
	return why, why == nil
end

-- Why `officer` can't look into the bag `target` wears, nil when they can.
local function no_search(officer, target): string?
	local rule = Config.search
	if officer == target or not able(officer) then
		return "unable"
	elseif not target.source or LM.player(target.source) ~= target then
		return "away"
	end
	if rule.staff ~= "" then
		local ok, may = pcall(call, "leonidamp_staff", "can", officer.source, rule.staff)
		if ok and may == true then
			return nil
		end
	end
	if officer.job.onDuty ~= true or not officer.job.type or not table.find(rule.police, officer.job.type)
		or select(2, pcall(call, "leonidamp_jobs", "barred", officer.source)) == true then
		return "notAllowed"
	end
	local a, b = feet(officer), player(target.source)
	if not a or not b or not b.pos or b.zone ~= a.zone or distance(a.pos, b.pos) > rule.reach then
		return "away"
	end
	return nil
end

-- Waits.
local function search(officer, target): string?
	if not standin.meet(officer) then
		return "failed"
	end
	local on, why = bag_on(target)
	why = why or no_search(officer, target)
	if why then
		return why
	elseif held[target.citizenid] then
		return "busy"
	end
	print(`{officer.fullname} ({officer.citizenid}) looks into the bag of {target.fullname} ({target.citizenid})`)
	return show(officer, target, on)
end

-- What is open stays so only while they may.
local function review()
	for source, view in views do
		local p = view.player
		local fine = if view.stale then false elseif view.wearer == p then able(p) else no_search(p, view.wearer) == nil
		if not fine and not view.busy and not loads[view] then
			view.busy = true
			LM.events.thread(function()
				local ok = shut(p)
				view.busy = nil
				if ok and views[source] == view then
					views[source] = nil
				end
			end)
		end
	end
end
LM.network.listen("leonidamp:inv:close", function(source)
	views[source] = nil
end)
-- Something else stands on that screen by now, a trunk or a home's storage: the bag is no longer ours to shut there.
LM.lifecycle.listen("leonidamp:stashOpened", function(source, id)
	local view = views[source]
	if view and not loads[view] and id ~= "backpacks:" .. view.id then
		views[source] = nil
	end
end)

---------------------------------------------------------------------------
-- On the ground
---------------------------------------------------------------------------

local function put_down(p)
	local at = feet(p)
	if not at then
		return if at == nil and p.source and player(p.source) and type(player(p.source).car) == "table" then "inVehicle" else "here"
	end
	local spot = { x = at.pos.x, y = at.pos.y, z = at.pos.z }
	-- The key of a place would be this bag's from then on.
	local places = LM.registry.getPlaces()
	if not places then
		return "failed"
	end
	for _, place in places do
		if place.type ~= "blip" and distance(place, spot) <= 5 then
			return "here"
		end
	end
	local on, why = own_bag(p)
	if not on then
		return why
	end
	local all, mine = 0, 0
	for _, bag in bags do
		all += 1
		mine += if bag.holder == p.citizenid then 1 else 0
	end
	if all >= Config.world.most or mine >= Config.world.perPlayer then
		return "many"
	end
	if not shut_all(on.id, p) then
		return "failed"
	end
	local bag = new_bag(on, "placing", p.citizenid, "", spot)
	if write(bag) and able(p) and feet(p) and distance(feet(p).pos, spot) <= 3 then
		change(p.citizenid, nil)
	end
	if settle(bag) == "world" then
		return "set", true
	end
	return "failed"
end

local function pick_up(p, bag)
	if bag.busy or bags[bag.id] ~= bag or bag.state ~= "world" then
		return "busy"
	end
	bag.busy = true -- from here on it is theirs or nobody's
	local function near(): boolean
		local at = feet(p)
		return at ~= nil and able(p) and distance(at.pos, bag) <= Config.world.reach
	end
	local c = fresh(p.citizenid)
	local why = if not c then "failed" elseif worn_in(c.metadata) then "full" elseif not near() then "away" else nil
	if why then
		bag.busy = nil
		return why
	end
	bag.state, bag.target = "taking", p.citizenid
	if write(bag) and near() then
		change(p.citizenid, bag)
	end
	if settle(bag) == "target" then
		present(bag)
		return "lifted", true
	end
	return "failed"
end

---------------------------------------------------------------------------
-- From one back to another
---------------------------------------------------------------------------

-- `check` runs at the last moment and says why not.
local function pass(from, to, check)
	local on, why = bag_on(from)
	if not on then
		return why
	end
	local c = fresh(to.citizenid)
	if not c then
		return "failed"
	elseif worn_in(c.metadata) then
		return "full"
	elseif not shut_all(on.id, from) then
		return "failed"
	end
	local no = check()
	if no then
		return no
	end
	local at = player(from.source).pos
	local bag = new_bag(on, "moving", from.citizenid, to.citizenid, { x = at.x, y = at.y, z = at.z })
	no = if write(bag) then check() else "failed"
	if not no then
		change(from.citizenid, nil)
	end
	local where = settle(bag)
	if where == "target" then
		return nil, true
	end
	return no or "failed"
end

local function give(from, to)
	local function check(): string?
		local a, b = feet(from), feet(to)
		if not a or not b or distance(a.pos, b.pos) > Config.handReach then
			return "away"
		end
		return if able(from) and able(to) then nil else "unable"
	end
	return pass(from, to, check)
end

---------------------------------------------------------------------------
-- Taking one from somebody
---------------------------------------------------------------------------

local offers = {} -- player number -> {victim, how}
local grabbing = {} -- player number -> true
local spared = {} -- citizen id -> until when nobody can snatch from them

local function helpless(p): boolean
	if p.metadata.isDead or p.metadata.cuffed then
		return true
	end
	local ok, gesture = pcall(call, "leonidamp_emotes", "currentGesture", p.source)
	return ok and gesture ~= nil and table.find(Config.grab.gestures, gesture) ~= nil
end

-- 1: `to` is straight ahead of who stands at `from` looking `heading`, -1: right behind. Degrees from the north,
-- turning left.
local function ahead(heading: any, from, to): number
	local h, x, y = math.rad(tonumber(heading) or 0), to.x - from.x, to.y - from.y
	local d = math.sqrt(x * x + y * y)
	return if d < 0.01 then 1 else (-math.sin(h) * x + math.cos(h) * y) / d
end

-- How `thief` can take it from `victim` now: "helpless" or "snatch"; nil and why not.
local function way(thief, victim, reach: number): (string?, string?)
	local a, b = feet(thief), feet(victim)
	if not a or not b or distance(a.pos, b.pos) > reach then
		return nil, "away"
	elseif victim.metadata.leonidamp_jail then
		return nil, "none"
	elseif Config.grab.helpless and helpless(victim) then
		return "helpless"
	elseif not Config.grab.snatch or tonumber(b.heading) == nil or ahead(b.heading, b.pos, a.pos) > -0.3 then
		return nil, "turned"
	elseif now() < (spared[victim.citizenid] or 0) then
		return nil, "soon"
	end
	return "snatch"
end

-- The nearest person in front of them whose bag they can take, and how; nil and why not.
local function choose(thief, wearers, reach: number)
	local a = feet(thief)
	local best, least, why = nil, reach, nil
	for _, victim in if a then wearers else {} do
		local b = victim ~= thief and feet(victim)
		local d = b and distance(a.pos, b.pos)
		if d and d <= least and ahead(a.heading, a.pos, b.pos) > 0.4 then
			local how, no = way(thief, victim, reach)
			if how then
				best, least = { victim = victim, how = how }, d
			else
				why = why or no
			end
		end
	end
	return best, why
end

local function wearers()
	local list = {}
	for _, p in LM.players.getPlayers() do
		if worn_in(p.metadata) then
			table.insert(list, p)
		end
	end
	return list
end

local function act(p, clip: string)
	local c = Config.clips[clip]
	if p.source and type(c) == "table" then
		LM.network.send(p.source, NAME .. ":act", c[1], c[2], c[3])
	end
end

local function tell(p, key: string?, good: boolean?, values)
	if p.source and key then
		LM.ui.notify(p, say(key, values), if good then "success" else "warning")
	end
end

-- Waits for as long as it takes.
local function grab(thief, victim, how: string)
	local rule = Config.grab
	if worn_in(thief.metadata) then
		return tell(thief, "full")
	elseif not LM.events.cooldown(thief.source, "grab", rule.pause) then
		return tell(thief, "soon")
	end
	if how == "snatch" then
		tell(victim, "tugged")
	end
	act(thief, if victim.metadata.isDead then "search" else "grab")
	local why: string? = nil
	-- What began while they were helpless may go on as a snatch and the other way round, but never without a way.
	local function look(): string?
		if not able(thief) then
			return "unable"
		elseif not victim.source or LM.player(victim.source) ~= victim then
			return "away"
		end
		local still, no = way(thief, victim, rule.reach + 0.8)
		-- "soon" is about beginning: another one's failure in the meantime is not this one's.
		return if still or no == "soon" then nil else no
	end
	local done = LM.ui.progress(thief, {
		label = say("grabbing"),
		ms = if how == "snatch" then rule.snatchMs else rule.helplessMs,
		stop = function()
			why = why or look()
			return why ~= nil
		end,
	})
	why = why or (if done then look() else "released")
	local ok = nil
	if not why then
		why, ok = alone({ thief.citizenid, victim.citizenid }, pass, victim, thief, look)
	end
	if not ok then
		if how == "snatch" and (why == "turned" or why == "away" or why == "released") then
			spared[victim.citizenid] = now() + rule.spared
		end
		return tell(thief, if why == "nothing" then "none" else why)
	end
	if able(victim) then
		act(victim, "yield")
	end
	tell(thief, "grabbed", true)
	if how == "snatch" then
		tell(victim, "lostUnseen")
	else
		tell(victim, "lost", false, { name = thief.fullname })
	end
	print(`{thief.fullname} ({thief.citizenid}) took the bag of {victim.fullname} ({victim.citizenid}), {how}`)
end

local function start_grab(thief)
	local source = thief.source
	if grabbing[source] or not able(thief) then
		return
	end
	local to, why = choose(thief, wearers(), Config.grab.reach + 0.3)
	if not to then
		return tell(thief, why or "none")
	end
	grabbing[source] = true
	local ok, problem = pcall(grab, thief, to.victim, to.how)
	grabbing[source] = nil
	if not ok then
		error(problem, 0)
	end
end

---------------------------------------------------------------------------
-- What games are told, and what they ask
---------------------------------------------------------------------------

local around = {} -- player number -> what their game was last told

local function look_around()
	local with = wearers()
	local any = next(bags) ~= nil
	for _, p in LM.players.getPlayers() do
		local source, at = p.source, nil
		if any or around[source] then
			at = feet(p)
			local list, key = {}, ""
			if at then
				for _, bag in bags do
					if bag.state == "world" and not bag.busy and math.abs(bag.x - at.pos.x) <= SEEN and distance(bag, at.pos) <= SEEN then
						-- Never its id: a number that means nothing after a restart.
						table.insert(list, { n = bag.n, x = bag.x, y = bag.y, z = bag.z, text = say("lift", { bag = name_of(bag.kind) }) })
					end
				end
				table.sort(list, function(a, b)
					return a.n < b.n
				end)
				for _, bag in list do
					key ..= bag.n .. " "
				end
			end
			if (around[source] or "") ~= key then
				LM.network.send(source, NAME .. ":around", list)
			end
			around[source] = if key ~= "" then key else nil
		end
		local offer = if #with > 0 and able(p) and not grabbing[source] and not worn_in(p.metadata) then choose(p, with, Config.grab.reach) else nil
		local how = offer and offer.how
		if offers[source] ~= how then
			offers[source] = how
			LM.network.send(source, NAME .. ":offer", if how then say(if how == "snatch" then "pull" else "grab") else false)
		end
	end
end
LM.lifecycle.every(500, function()
	review()
	look_around()
end)

LM.network.listen(NAME .. ":hello", function(source)
	around[source], offers[source] = nil, nil
end)

-- Runs something about their own bag, alone, and tells them how it went.
local function doing(p, fn, ...)
	if not ready then
		return tell(p, "failed")
	end
	local why, good = alone({ p.citizenid }, fn, p, ...)
	tell(p, why, good)
	return good
end

LM.network.limit(NAME .. ":press", 5, 1000)
LM.network.listen(NAME .. ":press", function(source, n)
	local p = LM.player(source)
	if not p or not able(p) or not LM.events.cooldown(source, "press", 0.5) then
		return
	end
	LM.events.thread(function()
		if n == 0 then
			if offers[source] then
				start_grab(p)
			end
			return
		end
		for _, bag in bags do
			if bag.n == n then
				local at = feet(p)
				if at and distance(at.pos, bag) <= Config.world.reach then
					doing(p, pick_up, bag)
				end
				return
			end
		end
	end)
end)

---------------------------------------------------------------------------
-- The menu
---------------------------------------------------------------------------

local asking = {} -- citizen id -> true: they are being asked whether they want a bag

local function hand_over(p)
	local rows = {}
	for _, other in LM.players.nearbyPlayers(p.source, Config.handReach) do
		if able(other) and feet(other) and not worn_in(other.metadata) and not asking[other.citizenid] then
			table.insert(rows, { label = other.fullname, right = "#" .. other.source, value = other })
		end
	end
	if #rows == 0 then
		rows[1] = { label = say("nobody"), disabled = true }
	end
	local other = LM.ui.menu(p, { title = say("toWhom"), items = rows })
	if not other or not other.source or asking[other.citizenid] or not LM.events.cooldown(p.source, "give", Config.handPause) then
		return
	end
	asking[other.citizenid] = true
	local ok, yes = pcall(LM.ui.confirm, other, say("give"), say("offered", { name = p.fullname }))
	asking[other.citizenid] = nil
	if not ok or not p.source then
		return
	elseif not yes or not other.source then
		return tell(p, "declined", false, { name = other.fullname })
	end
	local why, good = alone({ p.citizenid, other.citizenid }, give, p, other)
	if good then
		tell(p, "gave", true, { name = other.fullname })
		tell(other, "got", true, { name = p.fullname })
	else
		tell(p, why)
		tell(other, why)
	end
end

local menus = {}
local function menu(p)
	local on = worn_in(p.metadata)
	local rows = {}
	if on then
		rows = {
			{ value = "open", label = say("open") },
			{ value = "down", label = say("down"), description = say("downHelp") },
			{ value = "give", label = say("give"), description = say("giveHelp") },
			{ value = "off", label = say("off"), description = say("offHelp") },
		}
	else
		local at = feet(p)
		for _, bag in if at then bags else {} do
			if bag.state == "world" and not bag.busy and distance(bag, at.pos) <= Config.world.reach then
				table.insert(rows, { value = bag, label = say("lift", { bag = name_of(bag.kind) }) })
			end
		end
		if choose(p, wearers(), Config.grab.reach) then
			table.insert(rows, { value = "grab", label = say("grab"), description = say("grabHelp") })
		end
		if #rows == 0 then
			rows[1] = { label = say("nothing"), disabled = true }
		end
	end
	local choice = LM.ui.menu(p, { title = if on then say("worn", { bag = name_of(on.kind) }) else say("help"), items = rows })
	if not choice or not able(p) then
		return
	elseif choice == "open" then
		doing(p, open)
	elseif choice == "down" then
		doing(p, put_down)
	elseif choice == "off" then
		doing(p, fold)
	elseif choice == "give" then
		hand_over(p)
	elseif choice == "grab" then
		start_grab(p)
	elseif type(choice) == "table" then
		doing(p, pick_up, choice)
	end
end
local function show_menu(p): boolean
	local source = p.source
	if not source or menus[source] or not able(p) then
		return false
	end
	menus[source] = p
	LM.events.thread(function()
		local ok, problem = pcall(menu, p)
		if menus[source] == p then
			menus[source] = nil
		end
		if not ok then
			error(problem, 0)
		end
	end)
	return true
end

LM.events.registerCommand(Config.command, {
	playersOnly = true,
	help = function()
		return say("help")
	end,
}, function(ctx)
	if not show_menu(ctx.player) and not able(ctx.player) then
		tell(ctx.player, "unable")
	end
end)

local function known(source: any)
	return type(source) == "number" and LM.player(source) or nil
end
-- For a menu of another resource: true when it was taken on.
provide("openMenu", function(source)
	local p = known(source)
	return p ~= nil and show_menu(p)
end)
-- openWorn(source): their own bag. openWorn(officer, target): the one `target` wears, for police on duty next to them
-- and staff. True when it was taken on, else false and why, a key of Config.text.
provide("openWorn", function(source, target)
	local p = known(source)
	local wearer = if target == nil then p else known(target)
	if not p or not wearer or not ready then
		return false, "failed"
	elseif not worn_in(wearer.metadata) then
		return false, "nothing"
	end
	local why = if target == nil then (if able(p) then nil else "unable") else no_search(p, wearer)
	if why then
		return false, why
	elseif not LM.events.cooldown(source, "open", 0.5) then
		return false, "soon"
	end
	LM.events.thread(function()
		if target == nil then
			doing(p, open)
		else
			tell(p, search(p, wearer))
		end
	end)
	return true
end)
-- For the core's inventory, which shows the worn bag beneath the pockets: {id (of the stash), label, slots, maxWeight, key and
-- mark (what the character's data says of it)}. Nil while anything is being done with the bag: the core asks before every
-- move, and then nothing goes in or out.
provide("wornBag", function(source)
	local p = known(source)
	local on = p and ready and able(p) and worn_in(p.metadata)
	if not on or held[p.citizenid] or bags[on.id] then
		return nil
	end
	local size = room(on.kind)
	return { id = "backpacks:" .. on.id, label = name_of(on.kind), slots = size.slots, maxWeight = size.maxWeight, key = META, mark = on.id }
end)
-- The kind of bag on somebody's back, or nil.
provide("wearing", function(source)
	local p = known(source)
	local on = p and worn_in(p.metadata)
	return on and on.kind or nil
end)

for kind, def in Config.kinds do
	LM.registry.registerItem(kind, {
		weight = def.weight,
		label = function()
			return say(kind)
		end,
		description = function()
			return say(kind .. "Help")
		end,
	})
	LM.registry.registerUsableItem(kind, function(p)
		if able(p) then
			doing(p, wear, kind)
		end
	end)
end

---------------------------------------------------------------------------
-- On the back, for everyone to see
---------------------------------------------------------------------------

local hung = {} -- player number -> {prop, id}
local function hang()
	if type(props) ~= "table" or type(props.attach) ~= "function" then
		return
	end
	local want = {}
	for _, p in LM.players.getPlayers() do
		local on = worn_in(p.metadata)
		local back = on and room(on.kind).back
		if type(back) == "table" then
			want[p.source] = on.id
			local now_ = hung[p.source]
			if not now_ or now_.id ~= on.id then
				if now_ then
					pcall(props.detach, now_.prop)
				end
				local ok, number = pcall(props.attach, p.source, back.model, back.bone, back.offset, back.rotation)
				hung[p.source] = if ok and number then { prop = number, id = on.id } else nil
			end
		end
	end
	for source, h in table.clone(hung) do
		if not want[source] then
			hung[source] = nil
			pcall(props.detach, h.prop)
		end
	end
end
LM.lifecycle.every(1000, hang)

LM.events.on("playerUnloaded", function(p, _, source)
	-- Their game goes on, with the prompt it was last told of, when they only go back to their characters.
	if player(source) then
		if around[source] then
			LM.network.send(source, NAME .. ":around", {})
		end
		if offers[source] then
			LM.network.send(source, NAME .. ":offer", false)
		end
	end
	around[source], offers[source], menus[source], views[source] = nil, nil, nil, nil
	asking[p.citizenid] = nil
	if hung[source] then
		pcall(props.detach, hung[source].prop)
		hung[source] = nil
	end
end)

---------------------------------------------------------------------------
-- Start, and bags nobody wants
---------------------------------------------------------------------------

-- Waits. Marked first: after a crash in the middle the rest of it is thrown away too, not shown again half empty.
local function destroy(bag)
	bag.busy, bag.state = true, "clearing"
	present(bag)
	if write(bag) and rpc("inventory.clear", "backpacks:" .. bag.id) and core_saved()
		and run("DELETE FROM leonidamp_backpacks WHERE id = ?", { bag.id }) then
		bags[bag.id] = nil
		hand_in(bag.id)
		return
	end
	LM.lifecycle.after(5000, function()
		LM.events.thread(destroy, bag)
	end)
end

local function expire()
	local days = tonumber(Config.world.keepDays) or 0
	if not ready or days <= 0 then
		return
	end
	for _, bag in table.clone(bags) do
		if bag.state == "world" and not bag.busy and bag.at < os.time() - days * 86400 then
			LM.events.thread(destroy, bag)
		end
	end
end
LM.lifecycle.every(600000, expire)

-- Nobody would watch over what is still open.
on("resource_stopping", function()
	local people = {}
	for _, view in views do
		table.insert(people, view.player)
	end
	for view in loads do
		table.insert(people, view.player)
	end
	standin.stopping(people)
end)

local starting = false
local function start()
	if starting or ready then
		return
	end
	starting = true
	local rows = nil
	if run([[CREATE TABLE IF NOT EXISTS leonidamp_backpacks(id TEXT PRIMARY KEY, kind TEXT NOT NULL, state TEXT NOT NULL,
		holder TEXT NOT NULL, target TEXT NOT NULL, x DOUBLE PRECISION NOT NULL, y DOUBLE PRECISION NOT NULL,
		z DOUBLE PRECISION NOT NULL, at BIGINT NOT NULL)]]) and run("CREATE TABLE IF NOT EXISTS leonidamp_backpacks_spare(id TEXT PRIMARY KEY)") then
		rows = LM.events.await(function(done)
			db.all("SELECT * FROM leonidamp_backpacks ORDER BY at, id LIMIT 1000", {}, done)
		end)
	end
	starting = false
	if not rows then
		print("bags are unavailable until their table can be read; trying again")
		LM.lifecycle.after(5000, function()
			LM.events.thread(start)
		end)
		return
	end
	for _, row in LM.events.await(function(done)
		db.all("SELECT id FROM leonidamp_backpacks_spare LIMIT 1000", {}, done)
	end) or {} do
		table.insert(spare, row.id)
	end
	local open_ = {}
	for _, row in rows do
		numbered += 1
		local bag = {
			id = row.id, kind = row.kind, state = row.state, holder = row.holder, target = row.target,
			x = tonumber(row.x), y = tonumber(row.y), z = tonumber(row.z), at = tonumber(row.at), n = numbered,
			busy = row.state ~= "world",
		}
		bags[bag.id] = bag
		if bag.busy then
			table.insert(open_, bag)
		else
			present(bag)
		end
	end
	ready = true
	for _, bag in open_ do
		LM.events.thread(function()
			if bag.state == "clearing" then
				destroy(bag)
			elseif alone(if bag.state == "moving" then { bag.holder, bag.target } else {}, settle, bag) == "busy" then
				later(bag)
			end
		end)
	end
	expire()
end
LM.events.on("ready", function()
	LM.events.thread(start)
end)
if LM.ready() then
	LM.events.thread(start)
end
