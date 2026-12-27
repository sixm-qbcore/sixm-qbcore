-- Server. Who is where, what each game is told, and what players ask for: storage, garage, waking up, police, exports. Of "homes".
--
-- A player's game only names a home and what it wants there. Place, right, price and state are looked at here, again after
-- every wait.

local CHANNEL = Homes.CHANNEL
local SLACK = 1.5 -- metres a game's prompt may be ahead of what the server knows
local say, distance = Homes.say, LM.sdk.distance
local record = player

local function tell(p, key: string, fields: any, kind: string?) LM.ui.notify(p, say(key, fields), kind or "info") end
local function refuse(p, why: any) LM.ui.notify(p, Homes.why(why), "error") end

---------------------------------------------------------------------------
-- Who
---------------------------------------------------------------------------

function Homes.able(p): boolean
	local who = p.source and LM.player(p.source) == p and record(p.source)
	return who and who.pos ~= nil and who.zone == 0 and not p.metadata.isDead and not p.metadata.cuffed and not p.metadata.leonidamp_jail
end
local function on_foot(p): boolean return type(record(p.source).car) ~= "table" end
-- leonidamp_jobs may ask their job for a right from Discord that they lack.
local function serves(p): boolean
	return p.job.onDuty == true and p.job.type ~= nil and select(2, pcall(call, "leonidamp_jobs", "barred", p.source)) ~= true
end
local function police(p): boolean
	local rule = Config.police
	return p.job.type ~= nil and table.find(rule.types, p.job.type) ~= nil and p.job.grade.level >= rule.grade and serves(p)
end
local function searching(p, home): boolean
	return Config.police.storage == true and home.owner ~= nil and Homes.isRaided(home.id) and police(p)
end
local function medic(p): boolean
	local rule = Config.medics
	return p.job.type ~= nil and table.find(rule.types, p.job.type) ~= nil and p.job.grade.level >= rule.grade and serves(p)
end
local function at(p, point, reach: number): boolean return point ~= nil and p:isNear(point, reach) end
-- The door they are at, the nearest or `n`: its number, or nil. A leaf counts as the door it belongs to.
local function at_door(p, home, n: any): number?
	local pos, best, least = p:position(), nil, Config.reach + SLACK
	for i, door in home.doors do
		local far = if pos then distance(pos, door) else math.huge
		if far <= least and (n == nil or Homes.doorOf(home, n) == Homes.doorOf(home, i)) then best, least = Homes.doorOf(home, i), far end
	end
	return best
end

---------------------------------------------------------------------------
-- Where: an index of the homes by squares of the map
---------------------------------------------------------------------------

local CELL = 100
local NEAR = math.clamp(tonumber(Config.near) or 60, 20, 150)
local MOST = 20 -- homes one game is told about
local around, within = {}, {} -- square -> {[id] = true}: near its doors, and inside
local squares = {} -- id -> {{index, key}, ...}

local function square(x: number, y: number): string return `{x // CELL}:{y // CELL}` end
local function put(index, id: number, x1: number, y1: number, x2: number, y2: number)
	for x = x1 // CELL, x2 // CELL do
		for y = y1 // CELL, y2 // CELL do
			local key = `{x}:{y}`
			index[key] = index[key] or {}
			index[key][id] = true
			table.insert(squares[id], { index, key })
		end
	end
end
local function placed(id: number)
	for _, s in squares[id] or {} do
		s[1][s[2]][id] = nil
		if next(s[1][s[2]]) == nil then s[1][s[2]] = nil end
	end
	squares[id] = nil
	local home = Homes.get(id)
	if not home then return end
	squares[id] = {}
	local function box(list, margin: number)
		local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
		for _, c in list do x1, y1, x2, y2 = math.min(x1, c.x), math.min(y1, c.y), math.max(x2, c.x), math.max(y2, c.y) end
		return x1 - margin, y1 - margin, x2 + margin, y2 + margin
	end
	put(around, id, box(home.doors, NEAR + 15))
	if home.inside then put(within, id, box(home.inside.corners, 0)) end
end

function Homes.homeAt(point: any)
	if not Homes.point(point) then return nil end
	for id in within[square(point.x, point.y)] or {} do
		local home = Homes.get(id)
		if home and Homes.isInside(home.inside, point) then return home end
	end
	return nil
end

---------------------------------------------------------------------------
-- What a game is told
---------------------------------------------------------------------------

local versions = {} -- id -> raised with every change
local shown = {} -- player number -> {[id] = version they have}
local inside = {} -- player number -> id of the home they are in
local touched = {} -- id -> "map": every map has to hear of it, "near": only those who are near
local mapped = {} -- player number -> {[id] = true}: the homes on their map

local function mine(p, home): string?
	if home.owner == p.citizenid then return "own" end
	local key = home.owner and home.keys[p.citizenid]
	return if key and (key.untilAt == 0 or key.untilAt > os.time()) then "key" else nil
end
-- Whether a game hears of a home at all: a draft is for staff. On the map strangers don't see where people live either.
-- Whoever still has things in it hears of it all the same.
local function known_to(p, home): boolean return Homes.state(home) ~= "closed" or Homes.staff(p) or Homes.hasHeld(home.id, p.citizenid) end
local function on_map(p, home): boolean
	return known_to(p, home) and (home.owner == nil or mine(p, home) ~= nil or Homes.staff(p) or Homes.hasHeld(home.id, p.citizenid))
end
local function doors_of(home): number
	local n = 0
	for _, door in home.doors do
		if not door.with then n += 1 end
	end
	return n
end
local function entry(p, home)
	local door = home.doors[1]
	return { id = home.id, name = home.name, area = home.area, kind = home.kind, x = door.x, y = door.y, z = door.z, state = Homes.state(home),
		price = home.price, rent = home.rent, days = Config.rent.days, mine = mine(p, home), label = if mine(p, home) then home.label else nil,
		doors = doors_of(home), garage = if home.places.garage then Homes.spaces(home) else nil, slots = if home.slots > 0 then home.slots else Config.storage.slots }
end
local function rights(p, home)
	local list = {}
	for _, right in Homes.RIGHTS do list[right] = Homes.can(p, home, right) or nil end
	return list
end
function Homes.view(p, home)
	local view = entry(p, home)
	view.rights, view.inside, view.tenure = rights(p, home), home.inside, home.tenure
	view.forced = Homes.isForced(home.id) or nil
	view.doors, view.places = {}, {}
	for i, door in home.doors do view.doors[i] = { n = i, x = door.x, y = door.y, z = door.z, locked = Homes.isLocked(home, i) == true, with = door.with } end
	local may = { storage = view.rights.storage or searching(p, home), wardrobe = mine(p, home) ~= nil and Config.outfits > 0,
		garage = Homes.mayGarage(p, home), wake = mine(p, home) ~= nil }
	for key, point in home.places do
		if may[key] then view.places[key] = point end
	end
	return view
end
-- What is new for one game: the homes in `news`, and those it has to forget.
local function tell_near(source: number, p, news, gone)
	local list = {}
	for id in news do
		local home = Homes.get(id)
		if home and known_to(p, home) then table.insert(list, Homes.view(p, home)) else table.insert(gone, id) end
	end
	if #list > 0 or #gone > 0 then LM.network.send(source, CHANNEL .. "nearly", list, gone) end
end

function Homes.changed(id: number, what: string?)
	versions[id] = (versions[id] or 0) + 1
	if what ~= "near" then placed(id) end
	if touched[id] ~= "map" then touched[id] = what or "map" end
	Homes.applyDoors(id, what ~= "near")
end
function Homes.near(home)
	local list = {}
	for source, ids in shown do
		if ids[home.id] then table.insert(list, source) end
	end
	return list
end
function Homes.current(source: number) return if inside[source] then Homes.get(inside[source]) else nil end

-- Those near `pos`: {[id] = metres}. Who is told already stays told a little further away.
local function nearby(pos, had)
	local list = {}
	for id in around[square(pos.x, pos.y)] or {} do
		local home, least = Homes.get(id), math.huge
		for _, door in home and home.doors or {} do least = math.min(least, distance(pos, door)) end
		if least <= NEAR + (if had[id] then 15 else 0) then table.insert(list, { id = id, far = least }) end
	end
	if #list > MOST then table.sort(list, function(a, b) return a.far < b.far end) end
	local out = {}
	for i = 1, math.min(MOST, #list) do out[list[i].id] = list[i].far end
	return out
end
local function step_out(source: number, p, home)
	local before = inside[source]
	local id = home and home.id
	if before == id then return end
	inside[source] = id
	if before then
		emit("leonidamp:residence:left", source, before)
		if p then Homes.fire("left", p, before) end
	end
	if home and p then
		emit("leonidamp:residence:entered", source, id)
		Homes.fire("entered", p, home)
	end
end
local function look(p, who)
	local source = who.id
	local had, now_ = shown[source], {}
	if not had then return end -- their game hasn't asked yet
	local zone = who.zone == 0 and who.pos
	local ids = if zone then nearby(who.pos, had) else {}
	local news, gone = {}, {}
	for id in ids do
		now_[id] = versions[id] or 0
		if had[id] ~= now_[id] then news[id] = true end
		if had[id] == nil then Homes.doorsNear(id, ids[id]) end
	end
	for id in had do
		if not ids[id] then table.insert(gone, id) end
	end
	shown[source] = now_
	if next(news) ~= nil or #gone > 0 then
		tell_near(source, p, news, gone)
		for id in now_ do
			if had[id] == nil and Homes.get(id) then Homes.fire("near", p, Homes.get(id)) end
		end
		for id in had do
			if not ids[id] then Homes.fire("far", p, id) end
		end
	end
	step_out(source, p, if zone then Homes.homeAt(who.pos) else nil)
end
-- Everybody once a second, a fifth of them at a time: with many players it is no long round for the others.
local SHARES, share = 5, 0
LM.lifecycle.every(1000 // SHARES, function()
	if not Homes.ready() then return end
	share = (share + 1) % SHARES
	for _, who in players() do
		local p = who.id % SHARES == share and LM.player(who.id)
		if p then look(p, who) end
	end
end)

-- The map: each hears of a change once, a moment after it, however many there were.
LM.lifecycle.every(250, function()
	if next(touched) == nil then return end
	local ids = touched
	touched = {}
	for source in shown do
		local p = LM.player(source)
		if not p then continue end
		local map, near = mapped[source] or {}, false
		mapped[source] = map
		for id, what in ids do
			near = near or shown[source][id] ~= nil
			if what == "near" then continue end
			local home = Homes.get(id)
			if home and on_map(p, home) then
				map[id] = true
				LM.network.send(source, CHANNEL .. "one", entry(p, home))
			elseif map[id] then -- nobody hears of a home they never knew of
				map[id] = nil
				LM.network.send(source, CHANNEL .. "one", { id = id, gone = true })
			end
		end
		local who = near and record(source)
		if who then look(p, who) end
	end
end)

local function send_map(source: number, p)
	local list = {}
	mapped[source] = {}
	for _, home in Homes.all() do
		if on_map(p, home) then
			mapped[source][home.id] = true
			table.insert(list, entry(p, home))
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	local parts = math.max(1, math.ceil(#list / 100))
	for part = 1, parts do
		LM.network.send(source, CHANNEL .. "map", part, parts, table.move(list, (part - 1) * 100 + 1, math.min(#list, part * 100), 1, {}))
	end
end
local waiting = {} -- player number -> true: their game asked before there was something to tell
local function greet(source: number)
	local p = LM.player(source)
	if not p or not Homes.ready() then
		waiting[source] = true
		return
	end
	waiting[source] = nil
	LM.network.send(source, CHANNEL .. "settings", { locale = Homes.locale, reach = Config.reach, garage = Config.garage })
	send_map(source, p)
	for id in shown[source] or {} do Homes.fire("far", p, id) end
	shown[source] = {}
	LM.network.send(source, CHANNEL .. "near", {})
	local who = record(source)
	if who then look(p, who) end
end
LM.network.limit(CHANNEL .. "hello", 4, 10000)
LM.network.listen(CHANNEL .. "hello", greet)
LM.events.on("playerLoaded", function(p)
	if waiting[p.source] then greet(p.source) end
end)
Homes.hook("ready", function()
	for id in Homes.all() do placed(id) end
	for source in table.clone(waiting) do greet(source) end
	LM.network.send(-1, CHANNEL .. "again") -- those who were told by the copy before a restart
end)
local function forget_view(p) -- other rights: everything near looks different
	local had = p.source and shown[p.source]
	for id in had or {} do had[id] = -1 end
end
LM.events.on("jobChanged", forget_view)
LM.events.on("playerUpdated", function(p, key)
	if key == "group" and p.source and shown[p.source] then greet(p.source) end -- staff hear of more
end)

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------

local views = {} -- player number -> {player, stash, valid}
local opening = {} -- player number -> true, while the core is being asked

local standin = Standin.new({
	prefix = "residence:shut:", key = "leonidamp_residence_owed", event = CHANNEL .. "shut",
	label = function() return say("shut") end,
})
function Homes.viewed(stash: string): boolean
	for _, view in views do
		if view.stash == stash then return true end
	end
	return false
end

-- Waits. The core can't shut a stash, so an empty one takes its place: see standin.luau.
local function review(source: number, view)
	if view.busy or view.valid() then return end
	view.busy = true
	local ok, shut = pcall(function() return LM.player(source) ~= view.player or standin.open(view.player) end)
	view.busy = nil
	if ok and shut and views[source] == view then views[source] = nil end
	if not ok then error(shut, 0) end
end
LM.lifecycle.every(500, function()
	for source, view in views do LM.events.thread(review, source, view) end
end)
LM.network.listen("leonidamp:inv:close", function(source) views[source] = nil end)
-- What stands on their screen now, by the core. A bag or a trunk in place of the storage: no longer ours to shut there.
local on_screen = {} -- player number -> stash, false: none. Nothing with a core that doesn't say it
LM.lifecycle.listen("leonidamp:stashOpened", function(source, stash)
	on_screen[source] = stash or false
	if views[source] and views[source].stash ~= stash then views[source] = nil end
end)

-- Waits. `valid`: whether they may have it open now, asked all the time it is.
local function open_stash(p, stash: string, label: string, valid, size_: any)
	local source = p.source
	if opening[source] then return nil, "slow" end
	opening[source] = true
	local ok, done, why = pcall(function()
		if not standin.meet(p) then return nil, "database" end
		if not valid() then return nil, "too_far" end
		local size = size_ or Config.storage
		local opened, no = p:openStash(stash, { label = label, slots = size.slots, maxWeight = size.maxWeight })
		if not opened and no ~= "timeout" then return nil, "other" end
		-- Without an answer it may still open, so it is watched all the same.
		if LM.player(source) == p and not (opened and on_screen[source] ~= nil and on_screen[source] ~= stash) then
			local view = { player = p, stash = stash, valid = valid }
			views[source] = view
			review(source, view)
		end
		return true
	end)
	opening[source] = nil
	if not ok then error(done, 0) end
	return done, why
end

-- What fits into a storage. 0 in the home: as in the settings.
function Homes.room(home)
	return { slots = if home.slots > 0 then home.slots else Config.storage.slots, maxWeight = if home.weight > 0 then home.weight else Config.storage.maxWeight }
end

-- Waits.
local function storage(p, id: number)
	local home = Homes.get(id)
	if not home or not home.owner then return nil, "not_found" end
	if not home.places.storage then return nil, "no_place" end
	local tenure = home.tenure
	local function allowed()
		local h = Homes.get(id)
		return h ~= nil and h.owner ~= nil and h.tenure == tenure and (Homes.can(p, h, "storage") or searching(p, h))
	end
	local function valid(reach: number?)
		local h = Homes.get(id)
		return allowed() and Homes.able(p) and on_foot(p) and at(p, h.places.storage, reach or Config.leave)
	end
	if not allowed() then return nil, "not_allowed" end
	if not Homes.able(p) or not on_foot(p) then return nil, "unable" end
	if not valid(Config.reach + SLACK) then return nil, "too_far" end
	local search = not Homes.can(p, home, "storage")
	local owner = home.owner
	local ok, why = open_stash(p, Homes.stash(id, tenure), say("storageOf", { home = home.label or home.name }), valid, Homes.room(home))
	if ok and not search and owner ~= p.citizenid then Homes.note(p.citizenid, id, "storage", p.fullname) end
	if ok and search then
		local them = LM.players.getPlayerByCitizenId(owner)
		if them then tell(them, "searched", { home = home.name }, "warning") end
		Homes.log(p.citizenid, id, "searched", owner)
	end
	return ok, why
end

-- Waits. What is left of a home they lost. `spot`: where they ask for it.
local function collect(p, id: number, tenure: number, spot)
	local h = Homes.heldAt(id, tenure, p.citizenid)
	if not h then return nil, "not_found" end
	local function valid() return Homes.heldAt(id, tenure, p.citizenid) ~= nil and Homes.able(p) and at(p, spot, Config.leave + 2) end
	if not valid() then return nil, "too_far" end
	return open_stash(p, Homes.stash(id, tenure), h.name, valid)
end

LM.registry.registerPlaceType("homeoffice", {
	label = function() return say("office") end, prompt = function() return say("officePrompt") end, group = "homes", radius = 2,
	icon = "blip_house", ped = "random",
}, function(p, place)
	local rows = {}
	for _, h in Homes.heldFor(p.citizenid) do
		table.insert(rows, { label = h.name, value = h, right = say("officeUntil", { days = math.ceil((h.untilAt - os.time()) / 86400) }) })
	end
	if #rows == 0 then return tell(p, "officeNone") end
	local h = p:menu({ title = say("office"), subtitle = say("officeHelp"), items = rows })
	if not h then return end
	local ok, why = collect(p, h.home, h.tenure, place)
	if not ok then refuse(p, why) end
end)

---------------------------------------------------------------------------
-- The garage without a page: the menus of the core. What it does is in cars.luau.
---------------------------------------------------------------------------

-- Waits.
local function garage_menu(p, id: number)
	local all, why = Homes.carList(p, id)
	if not all then return nil, why end
	local home = Homes.get(id)
	local place = home and home.places.garage
	if not place then return nil, "no_place" end
	local rows, seat = {}, record(p.source).car
	for _, car in all.list do
		local key, value = nil, nil
		if car.where == "here" then
			key, value = "carsTake", { "take", { home = id } }
		elseif car.where == "out" and (type(seat) == "table" or (car.x and math.sqrt((car.x - place.x) ^ 2 + (car.y - place.y) ^ 2) <= 25)) then
			key, value = "carStore", { "park", { home = id } }
		elseif car.mine and car.where ~= "impound" then
			key, value = "carsBring", { "bring", { home = id, expected = all.fees.bring } }
		end
		table.insert(rows, { label = if key then say(key, { label = car.label }) else car.label, description = car.place, disabled = key == nil,
			right = if key == "carsBring" then LM.currency(all.fees.bring) else car.plate, value = value and { car.id, value[1], value[2] } })
	end
	if #rows == 0 then rows[1] = { label = say("carNone"), disabled = true } end
	local pick = p:menu({ title = say("carsTitle", { home = home.label or home.name }), subtitle = say("carsUsed", { used = all.used, spaces = all.spaces }),
		items = rows, near = place, reach = Config.garage + SLACK })
	if not pick then return true end
	return Homes.carAct(p, pick[2], pick[1], pick[3])
end
-- At the wheel the key puts the car away at once; on foot it opens the page.
local function garage(p, id: number)
	local home = Homes.get(id)
	if not home or not Homes.mayGarage(p, home) then return nil, "not_allowed" end
	if not at(p, home.places.garage, Config.garage + SLACK) then return nil, "too_far" end
	local seat = record(p.source).car
	if type(seat) == "table" then
		local all, why = Homes.carsOut(p)
		if not all then return nil, why end
		for _, v in all do
			if v.object == seat.object then return Homes.carAct(p, "park", v.id, { home = id }) end
		end
		return nil, "car_not_owned"
	end
	LM.network.send(p.source, CHANNEL .. "garage", id)
	return true
end

---------------------------------------------------------------------------
-- Doors, the bell, the police
---------------------------------------------------------------------------

-- Whoever is in can always get out: a guest, somebody who woke up in a home that was sold, an officer whose time is over.
local function getting_out(p, home): boolean return home.owner ~= nil and Homes.isInside(home.inside, p:position()) end
-- `n`: a door by its number. nil: all of them, but for somebody without a key the one they are at.
local function lock(p, home, on_: boolean, n: any)
	if not home.owner or not (Homes.can(p, home, "enter") or (not on_ and getting_out(p, home))) then return nil, "not_allowed" end
	if not Homes.able(p) then return nil, "unable" end
	if Homes.isForced(home.id) then return nil, "forced" end
	if n ~= nil and not Homes.doorOf(home, n) then return nil, "invalid" end
	local here = at_door(p, home, n)
	if not on_ and not here then return nil, "too_far" end
	if not Homes.can(p, home, "enter") then n = here end
	Homes.setLocked(home.id, on_, n)
	tell(p, if on_ then "locked" else "unlocked")
	return true
end
local rung = {} -- id -> when the bell may ring again
local function ring(p, home)
	if not home.owner then return nil, "not_found" end
	if not Homes.able(p) then return nil, "unable" end
	if not at_door(p, home) then return nil, "too_far" end
	-- Each visitor waits for themselves; nobody rings so often that it drowns the rest.
	if (rung[home.id] or 0) > now() or not LM.events.cooldown(p.source, "ring" .. home.id, 10) then return nil, "slow" end
	rung[home.id] = now() + 2
	for _, them in LM.players.getPlayers() do
		if them ~= p and (mine(them, home) or inside[them.source] == home.id) then
			tell(them, "someoneRings", { home = if mine(them, home) then home.label or home.name else home.name })
		end
	end
	tell(p, "rang")
	return true
end
-- Waits.
local function warrant(p, home)
	if not police(p) then return nil, "not_allowed" end
	if not home.owner then return nil, "not_found" end
	if not Homes.able(p) then return nil, "unable" end
	if not at_door(p, home) then return nil, "too_far" end
	if Homes.isForced(home.id) then return nil, "forced" end
	if not LM.events.cooldown(p.source, "warrant", Config.police.pause) then return nil, "slow" end
	local id, owner, tenure = home.id, home.owner, home.tenure
	-- Written before it opens: no door is ever forced without a line about it.
	if not Homes.log(p.citizenid, id, "forced", `{p.fullname} at {owner}`) then return nil, "database" end
	home = Homes.get(id)
	if not home or home.tenure ~= tenure then return nil, "not_found" end
	Homes.force(id, Config.police.minutes * 60, true)
	tell(p, "forced", { minutes = Config.police.minutes }, "warning")
	Homes.tell(owner, "forcedYours", { home = home.name }, "warning")
	return true
end

-- Somebody who lies down in this home, by the server's own word.
local function hurt_inside(home)
	for _, p in LM.players.getPlayers() do
		if p.metadata.isDead and Homes.isInside(home.inside, p:position()) then return p end
	end
	return nil
end
-- Waits. Medics reach whoever is down behind a locked door, and nothing else there.
local function rescue(p, home)
	if not medic(p) then return nil, "not_allowed" end
	if not home.owner then return nil, "not_found" end
	if not Homes.able(p) then return nil, "unable" end
	if not at_door(p, home) then return nil, "too_far" end
	if Homes.isForced(home.id) then return nil, "forced" end
	local them = hurt_inside(home)
	if not them then return nil, "nobody_hurt" end
	local id, owner, tenure = home.id, home.owner, home.tenure
	if not Homes.log(p.citizenid, id, "opened to rescue", `{p.fullname} for {them.citizenid}`) then return nil, "database" end
	home = Homes.get(id)
	if not home or home.tenure ~= tenure then return nil, "not_found" end
	Homes.force(id, Config.medics.minutes * 60, false)
	tell(p, "rescueOpen", { minutes = Config.medics.minutes }, "success")
	Homes.tell(owner, "rescueYours", { home = home.name }, "warning")
	return true
end

---------------------------------------------------------------------------
-- Waking up at home
---------------------------------------------------------------------------

local wakes = {} -- citizen id -> id of the home they wake up in, 0: none
local rising = {} -- player number -> {player, home?, placed}: both have to come, in any order

local function remember(citizenid: string, id: number, left: number): boolean
	return Homes.write({ Homes.q([[INSERT INTO leonidamp_residence_people(citizenid, wake, away_at) VALUES(?, ?, ?)
		ON CONFLICT(citizenid) DO UPDATE SET wake = excluded.wake, away_at = excluded.away_at]], citizenid, id, left) })
end
-- Waits.
local function rise(source: number)
	local r = rising[source]
	if not r or not r.home or not r.placed then return end
	rising[source] = nil
	LM.events.wait(600) -- the core lets them into the shared world with the same word
	local home = Homes.get(r.home)
	if home and home.owner and home.places.wake and Homes.able(r.player) and Homes.can(r.player, home, "enter") then
		LM.character.teleport(r.player, { x = home.places.wake.x, y = home.places.wake.y, z = home.places.wake.z })
	end
end
-- Waits. Only somebody who left in order: after a crash, or a restart of the core, they go on where they were.
local function recall(p)
	local id = p.citizenid
	local rows = Homes.read("SELECT wake, away_at FROM leonidamp_residence_people WHERE citizenid = ?", id)
	local row = rows and rows[1]
	if not row then return end
	wakes[id] = tonumber(row.wake)
	local left = tonumber(row.away_at)
	if left <= 0 then return end
	remember(id, wakes[id], 0)
	if Config.wake and wakes[id] > 0 and os.time() - left >= Config.wake.away * 60 and rising[p.source] and rising[p.source].player == p then
		rising[p.source].home = wakes[id]
		rise(p.source)
	end
end
LM.events.on("playerLoaded", function(p)
	rising[p.source] = { player = p, placed = false }
	if Homes.ready() then
		recall(p)
		Homes.deliver(p)
	end
end)
Homes.hook("ready", function()
	for _, p in LM.players.getPlayers() do
		recall(p)
		Homes.deliver(p)
	end
end)
LM.network.listen("leonidamp:spawned", function(source)
	if rising[source] then
		rising[source].placed = true
		LM.events.thread(rise, source)
	end
end)
-- Waits.
local function set_wake(p, home, on_: boolean)
	if not Config.wake then return nil, "not_allowed" end
	if on_ and not mine(p, home) then return nil, "not_allowed" end
	if on_ and not home.places.wake then return nil, "no_place" end
	local id = if on_ then home.id else 0
	if not remember(p.citizenid, id, 0) then return nil, "database" end
	wakes[p.citizenid] = id
	tell(p, if on_ then "wakeOn" else "wakeOff", nil, "success")
	return true
end

LM.events.on("playerUnloaded", function(p, _, source)
	step_out(source, p, nil)
	for id in shown[source] or {} do Homes.fire("far", p, id) end
	views[source], opening[source], rising[source], on_screen[source] = nil, nil, nil, nil
	-- Their game stays, after /logout: it asks again with the next character.
	shown[source], mapped[source] = nil, nil
	local wake = wakes[p.citizenid]
	wakes[p.citizenid] = nil
	if not Homes.ready() then return end
	local owns = false
	for _, home in Homes.all() do owns = owns or home.owner == p.citizenid end
	if owns or (wake or 0) > 0 then remember(p.citizenid, wake or 0, os.time()) end
end)
LM.lifecycle.listen("player_left", function(who) shown[who.id], waiting[who.id], mapped[who.id] = nil, nil, nil end)

---------------------------------------------------------------------------
-- What a game asks for
---------------------------------------------------------------------------

function Homes.card(p, home)
	local card = entry(p, home)
	card.tenure = home.tenure
	local own = home.owner == p.citizenid
	card.rights, card.own, card.staff = rights(p, home), own, Homes.staff(p)
	card.locked, card.forced = Homes.isLocked(home) == true, Homes.isForced(home.id)
	card.doors = {}
	for i, door in home.doors do
		if not door.with then table.insert(card.doors, { n = i, locked = Homes.isLocked(home, i) == true }) end
	end
	card.missing = if card.staff then Homes.missing(home) else nil
	card.storage, card.spaces = Homes.room(home), Homes.spaces(home)
	card.police = police(p) or nil
	card.medic = (home.owner ~= nil and medic(p) and hurt_inside(home) ~= nil) or nil
	-- Whose home it is, is theirs to say: strangers at the door aren't told.
	card.ownerName = if mine(p, home) or card.staff or card.police then home.ownerName else nil
	card.has = {}
	for key in home.places do card.has[key] = if key == "wardrobe" then Config.outfits > 0 else true end
	card.wakes = wakes[p.citizenid] == home.id
	card.bank = p:getMoney(Config.account)
	card.sellShare, card.ahead, card.resale, card.remote = Config.sellBack, Config.rent.ahead, Config.resale, Config.remote ~= false
	if own then
		card.sellBack = Homes.worthBack(home)
		card.mostKeys, card.keys = Config.keys, {}
		for citizenid, key in home.keys do
			table.insert(card.keys, { citizenid = citizenid, name = key.name, rights = key.rights, at = key.at, untilAt = key.untilAt })
		end
		table.sort(card.keys, function(a, b) return if a.at ~= b.at then a.at < b.at else a.citizenid < b.citizenid end)
		if home.rented then
			card.paidUntil, card.rentDue = home.paidUntil, home.rentDue
			if home.lateSince > 0 then
				card.late = math.max(0, math.ceil((home.lateSince + Config.rent.grace * 86400 - os.time()) / 86400))
			end
		end
		card.furniture = if Homes.furnitureWorth then Homes.furnitureWorth(home) else nil
		-- For the summary: {pieces, worth, clean}, each only if interior knows it.
		card.home = if Homes.summaryOf then Homes.summaryOf(home) else { worth = card.furniture, clean = if Homes.clean then Homes.clean(home) else nil }
		card.moved = {}
		for key in home.own.places or {} do card.moved[key] = true end
	elseif mine(p, home) and home.keys[p.citizenid].untilAt > 0 then
		card.keyUntil = home.keys[p.citizenid].untilAt
	end
	card.held = {}
	for _, h in Homes.heldFor(p.citizenid) do
		table.insert(card.held, { home = h.home, name = h.name, tenure = h.tenure, days = math.ceil((h.untilAt - os.time()) / 86400) })
	end
	return card
end

-- Somebody beside them, by the number their game says.
function Homes.beside(p, source: any)
	local them = type(source) == "number" and LM.player(source)
	if not them or them == p or not Homes.able(them) or not p:isNear(them, Config.people) then return nil, "no_person" end
	return them
end
local asking = {} -- citizen id of a buyer, and "home <id>" -> true while an offer is open
-- Waits, for up to a minute.
local function offer(p, them, id: number, price: number)
	local ok, why = pcall(function()
		local home = Homes.get(id)
		tell(p, "offered", { name = them.fullname })
		if not them:confirm(home.name, say("askOffer", { name = p.fullname, home = home.name, price = LM.currency(price) })) then
			return p.source and tell(p, "refused", { name = them.fullname }, "warning")
		end
		local done, no
		if not Homes.able(p) or not Homes.beside(p, them.source) then
			done, no = nil, "too_far"
		else
			done, no = Homes.deal(p, them, id, price)
		end
		if not done then
			if p.source then refuse(p, no) end
			if them.source then refuse(them, no) end
		end
		return nil
	end)
	asking[them.citizenid], asking["home " .. id] = nil, nil
	if not ok then error(why, 0) end
end

local acts = {} -- action -> fn(p, home, args): waits, true or nil and why
function acts.buy(p, home, a)
	if Config.remote == false and not at_door(p, home) then return nil, "too_far" end
	return Homes.buy(p, home.id, a.expected)
end
function acts.rent(p, home, a)
	if Config.remote == false and not at_door(p, home) then return nil, "too_far" end
	return Homes.rent(p, home.id, a.expected)
end
function acts.pay(p, home, a) return Homes.payRent(p, home.id, a.weeks, a.expected) end
function acts.sell(p, home, a) return Homes.sell(p, home.id, a.expected) end
function acts.leave(p, home) return Homes.quit(p, home.id) end
function acts.lock(p, home, a) return lock(p, home, a.on == true, a.door) end
function acts.ring(p, home) return ring(p, home) end
function acts.warrant(p, home) return warrant(p, home) end
function acts.rescue(p, home) return rescue(p, home) end
function acts.wake(p, home, a) return set_wake(p, home, a.on == true) end
function acts.offer(p, home, a)
	local them, why = Homes.beside(p, a.to)
	if not them then return nil, why end
	local ok
	ok, why = Homes.mayDeal(p, them, home.id, a.price)
	if not ok then return nil, why end
	local key = "home " .. home.id
	if asking[them.citizenid] or asking[key] then return nil, "busy" end
	asking[them.citizenid], asking[key] = true, true
	LM.events.thread(offer, p, them, home.id, a.price)
	return true -- asked; what comes of it is told to both
end
-- Waits, for up to a minute: a key is theirs when they take it.
local function offer_key(p, them, id: number, rights_: any, hours: number?)
	local home = Homes.get(id)
	local yes = them:confirm(home.name, say("askKey", { name = p.fullname, home = home.name }))
	if not p.source then return end
	if not yes then return tell(p, "refused", { name = them.fullname }, "warning") end
	if not Homes.able(p) or not Homes.beside(p, them.source) then return refuse(p, "too_far") end
	local ok, why = Homes.setKey(p, id, them.citizenid, them.fullname, rights_, hours)
	if not ok then return refuse(p, why) end
	Homes.tell(them.citizenid, "keyGot", { name = p.fullname, home = home.name }, "success")
	Homes.tell(p.citizenid, "keyGave", { name = them.fullname }, "success")
	return
end
function acts.key(p, home, a)
	local them, why = Homes.beside(p, a.to)
	if not them then return nil, why end
	if home.owner ~= p.citizenid then return nil, "not_allowed" end
	local hours = if a.hours ~= nil then (type(a.hours) == "number" and LM.sdk.int(a.hours, 1, 720)) else nil
	if a.hours ~= nil and not hours then return nil, "invalid" end
	local n = 0
	for _ in home.keys do n += 1 end
	if not home.keys[them.citizenid] and n >= Config.keys then return nil, "too_many_keys" end
	if asking[them.citizenid] then return nil, "busy" end
	asking[them.citizenid] = true
	local given = if type(a.rights) == "table" then table.clone(a.rights) else {}
	LM.events.thread(function()
		local ok, problem = pcall(offer_key, p, them, home.id, given, hours or nil)
		asking[them.citizenid] = nil
		if not ok then error(problem, 0) end
	end)
	return true
end
function acts.rename(p, home, a)
	local ok, why = Homes.rename(p, home.id, a.name)
	local after = ok and Homes.get(home.id)
	if after then tell(p, "renamed", { name = after.label or after.name }, "success") end
	return ok, why
end
-- Where they stand, by the server's own word: never a place their game sends.
function acts.spot(p, home, a)
	local who = record(p.source)
	if a.off ~= true and not on_foot(p) then return nil, "unable" end
	local ok, why = Homes.setSpot(p, home.id, a.what, if a.off == true then nil else { x = who.pos.x, y = who.pos.y, z = who.pos.z, h = tonumber(who.heading) or 0 })
	if ok then tell(p, if a.off == true then "spotBack" else "spotSet", nil, "success") end
	return ok, why
end
acts["rights"] = function(p, home, a) return Homes.setKey(p, home.id, a.citizenid, nil, a.rights) end
function acts.unkey(p, home, a) return Homes.takeKey(p, home.id, a.citizenid) end
function acts.collect(p, home, a)
	if not at(p, home.doors[1], Config.reach + SLACK) then return nil, "too_far" end
	return collect(p, home.id, tonumber(a.tenure) or 0, home.doors[1])
end

local acting = {} -- player number -> true
local QUIET = { lock = true, ring = true } -- also asked for quickly after something else

-- Waits. `fn` for a player, one thing at a time, so a double click is one.
local function once(p, pause: number, fn)
	local source = p.source
	if not Homes.ready() then return nil, "not_ready" end
	if not Homes.able(p) then return nil, "unable" end
	if acting[source] or not LM.events.cooldown(source, "act", pause) then return nil, "slow" end
	acting[source] = true
	local ok, done, why = pcall(fn)
	acting[source] = nil
	if not ok then error(done, 0) end
	return done, why
end
-- Waits.
local function act(p, action: any, id: any, args: any)
	local fn = type(action) == "string" and acts[action]
	if not fn or type(id) ~= "number" then return nil, "invalid" end
	args = if type(args) == "table" then args else {}
	return once(p, if QUIET[action] then 0.3 else 0.7, function()
		local home = Homes.get(id)
		if not home or not known_to(p, home) then return nil, "not_found" end
		return fn(p, home, args)
	end)
end
LM.lifecycle.listen("player_left", function(who) acting[who.id] = nil end)

LM.network.limit("leonidamp:cb:leonidamp_residence", 40, 5000)
LM.events.registerCallback("act", act)
Homes.act = act
function Homes.askCard(p, id: any)
	local home = Homes.get(id)
	if not Homes.ready() then return nil, "not_ready" end
	if not home or not known_to(p, home) then return nil, "not_found" end
	if not mine(p, home) and Homes.state(home) ~= "free" and not Homes.staff(p) and not (shown[p.source] or {})[id] then return nil, "too_far" end
	return Homes.card(p, home)
end
LM.events.registerCallback("card", Homes.askCard)
local function theirs(p)
	local list = {}
	for _, home in Homes.all() do
		if mine(p, home) then table.insert(list, entry(p, home)) end
	end
	table.sort(list, function(a, b) return if a.mine ~= b.mine then a.mine == "own" else a.id < b.id end)
	return list
end
LM.events.registerCallback("mine", theirs)
function Homes.askCars(p, id: any)
	if not Homes.ready() then return nil, "not_ready" end
	if not LM.events.cooldown(p.source, "cars", 0.3) then return nil, "slow" end
	return Homes.carList(p, id)
end
function Homes.askCar(p, action: any, vehicle: any, args: any)
	return once(p, 0.7, function() return Homes.carAct(p, action, vehicle, args) end)
end
LM.events.registerCallback("cars", Homes.askCars)
LM.events.registerCallback("car", Homes.askCar)
local DIARY = { key = true, ["key taken"] = true, ["key over"] = true, storage = true, forced = true, searched = true, ["paid rent"] = true, ["rent late"] = true }
LM.events.registerCallback("diary", function(p, id)
	local home = Homes.get(id)
	if not home or home.owner ~= p.citizenid then return nil, "not_allowed" end
	if not LM.events.cooldown(p.source, "diary", 1) then return nil, "slow" end
	return Homes.diary(id, DIARY)
end)

---------------------------------------------------------------------------
-- The key at a door or a place
---------------------------------------------------------------------------

-- Waits. Without a page of ours in their game: the same with the menus of the core.
local function plain_menu(p, id: number)
	local home = Homes.get(id)
	if not home then return nil, "not_found" end
	local rows, state = {}, Homes.state(home)
	local function row(value: string, key: string?, right: string?) table.insert(rows, { label = say(key or value), value = value, right = right }) end
	if state == "free" then
		if home.price > 0 then row("buy", nil, LM.currency(home.price)) end
		if home.rent > 0 then row("rent", "hire", LM.currency(home.rent)) end
	elseif home.owner == p.citizenid then
		row("lock", if Homes.isLocked(home) then "unlock" else "lock")
		if home.rented then row("leave", "quit") elseif Config.sellBack > 0 then row("sell", nil, LM.currency(Homes.worthBack(home))) end
	elseif home.owner then
		row("ring")
		if police(p) then row("warrant", "force") end
		if medic(p) then row("rescue", "lineRescue") end
	end
	for _, h in Homes.heldFor(p.citizenid) do
		if h.home == id then table.insert(rows, { label = say("collect"), value = { tenure = h.tenure } }) end
	end
	if #rows == 0 then rows[1] = { label = say(if state == "closed" then "closed" else "owned"), disabled = true } end
	local seen = { buy = home.price, rent = home.rent, sell = Homes.worthBack(home) }
	local pick = p:menu({ title = home.name, subtitle = home.area, items = rows })
	if not pick then return end
	if type(pick) == "table" then
		local ok, why = act(p, "collect", id, pick)
		if not ok and p.source then refuse(p, why) end
		return
	end
	local fields = { home = home.name, price = LM.currency(seen[pick] or 0), days = Config.rent.days }
	local question = ({ buy = "askBuy", rent = "askRent", sell = "askSell", leave = "askQuit" })[pick]
	if question and not p:confirm(home.name, say(question, fields)) then return end
	if not p.source then return end
	home = Homes.get(id)
	local ok, why = act(p, pick, id, { expected = seen[pick], on = home and not Homes.isLocked(home) })
	if not ok and p.source then refuse(p, why) end
end

local uses = { storage = storage, garage = garage }
function uses.wardrobe(p, id: number)
	local home = Homes.get(id)
	if not home or not mine(p, home) then return nil, "not_allowed" end
	if not home.places.wardrobe or Config.outfits <= 0 then return nil, "no_place" end
	local function valid()
		local h = Homes.get(id)
		return h ~= nil and mine(p, h) ~= nil and Homes.able(p) and at(p, h.places.wardrobe, Config.reach + SLACK)
	end
	if not valid() then return nil, "too_far" end
	return Homes.wardrobe(p, home, valid)
end
function uses.door(p, id: number, wanted: any)
	local home = Homes.get(id)
	if not home then return nil, "not_found" end
	local n = at_door(p, home, wanted)
	if not n then return nil, "too_far" end
	local locked = Homes.isLocked(home, n) == true
	if home.owner and (Homes.can(p, home, "enter") or (locked and getting_out(p, home))) then return lock(p, home, not locked, n) end
	LM.network.send(p.source, CHANNEL .. "open", id)
	return true
end

local using = {} -- player number -> the player
local function busy_with(p, fn, ...)
	local source = p.source
	if using[source] == p then return end
	using[source] = p
	LM.events.thread(function(...)
		local ok, done, why = pcall(fn, p, ...)
		if using[source] == p then using[source] = nil end
		if not ok then error(done, 0) end
		if done == nil and why and p.source then refuse(p, why) end
	end, ...)
end
LM.events.on("playerUnloaded", function(_, _, source) using[source] = nil end)

LM.network.limit(CHANNEL .. "use", 10, 5000)
LM.network.listen(CHANNEL .. "use", function(source, id, what, n)
	local p = LM.player(source)
	local fn = type(what) == "string" and uses[what]
	if not p or not fn or type(id) ~= "number" or not Homes.ready() or not LM.events.cooldown(source, "use", 0.4) then return end
	if not Homes.able(p) then return refuse(p, "unable") end
	if not Homes.get(id) or not known_to(p, Homes.get(id)) then return end
	busy_with(p, fn, id, n)
end)
LM.network.limit(CHANNEL .. "menu", 4, 5000)
LM.network.listen(CHANNEL .. "menu", function(source, id, what)
	local p, home = LM.player(source), Homes.get(id)
	if p and home and known_to(p, home) and Homes.ready() and Homes.able(p) then busy_with(p, if what == "garage" then garage_menu else plain_menu, id) end
end)

-- The home at whose door they stand.
function Homes.atDoorOf(p)
	for id in shown[p.source] or {} do
		local home = Homes.get(id)
		if home and at_door(p, home) then return home end
	end
	return nil
end
-- Shows them the home they are in or at, else their own.
function Homes.show(p)
	local home = Homes.current(p.source) or Homes.atDoorOf(p)
	if home and not known_to(p, home) then home = nil end
	local id = home and home.id or (theirs(p)[1] or {}).id
	if not id then return nil, "no_home" end
	LM.network.send(p.source, CHANNEL .. "open", id)
	return true
end
if Config.command ~= "" then
	LM.events.registerCommand(Config.command, { playersOnly = true, help = function() return say("helpHome") end }, function(ctx)
		local ok, why = Homes.show(ctx.player)
		if not ok then refuse(ctx.player, why) end
	end)
end

---------------------------------------------------------------------------
-- For other resources
---------------------------------------------------------------------------

-- call("leonidamp_residence", "homesOf", source or citizen id) -> {{id, name, state, mine = "own"|"key", rights}, ...}
provide("homesOf", function(who)
	local citizenid = who
	if type(who) == "number" then
		local p = LM.player(who)
		citizenid = p and p.citizenid
	end
	local list = {}
	if type(citizenid) ~= "string" then return list end
	for _, home in Homes.all() do
		local key = home.owner and home.keys[citizenid]
		if home.owner == citizenid or key then
			local all = {}
			for _, right in Homes.RIGHTS do all[right] = home.owner == citizenid or (key and key.rights[right] == true) end
			table.insert(list, { id = home.id, name = home.name, state = Homes.state(home), mine = if key then "key" else "own", rights = all })
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end)
-- The home a player is in, looked at once a second: its id, or nil.
provide("homeAt", function(source) return inside[source] end)
-- Whether they have the right, not whether the door is open.
provide("mayEnter", function(source, id)
	local p, home = LM.player(source), Homes.get(id)
	return p ~= nil and home ~= nil and home.owner ~= nil and Homes.can(p, home, "enter")
end)
-- Opens the storage for them, by the same rules as the prompt. True when the request was taken on.
provide("openStorage", function(source, id)
	local p = LM.player(source)
	if not p or not Homes.get(id) or not Homes.able(p) then return false end
	busy_with(p, storage, id)
	return true
end)
-- For tests and whoever watches the server.
provide("summary", function()
	local n = 0
	for _ in Homes.all() do n += 1 end
	return { ready = Homes.ready(), homes = n, open = Homes.unsettled() }
end)

---------------------------------------------------------------------------
-- The clock, and the end
---------------------------------------------------------------------------

LM.lifecycle.every(2000, function()
	Homes.settle()
	if LM.ready() and Homes.ready() then Homes.bringCars() end
end)
LM.lifecycle.every(math.max(1, Config.sweep) * 1000, Homes.sweep)

LM.events.on("ready", function() table.clear(views) end) -- the core started again and has shut everything
on("resource_stopping", function()
	local people = {}
	for _, view in views do table.insert(people, view.player) end
	standin.stopping(people)
end)
-- Not before the copy from before a restart is gone: what it had asked for is in the tables by then.
on("resource_started", Homes.start)
