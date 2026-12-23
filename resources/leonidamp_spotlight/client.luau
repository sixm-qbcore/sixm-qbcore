-- What the player looks at, and the list beside the middle of the screen.
--
-- The platform finds it: it has the key (Left Alt, or LB + Y), looks along the camera about eight times a second while
-- the key is held, and asks each resource about its own targets in turn (`target_check`), the nearest first. Ours all
-- answer no, so the platform's own list never opens for them, and its questions tell us what is in sight. Nothing is
-- looked for a second time here, and nothing at all while the key is up.

local word = Focus.word
local able = type(target) == "table" and type(target.add) == "function" and type(target.remove) == "function"
	and type(SendNUIMessage) == "function"
local NAME = "leonidamp_spotlight"

---------------------------------------------------------------------------
-- What can be looked at
---------------------------------------------------------------------------

local rows = {} -- key -> thing: the server's by their number, those of this game's resources as "l1", "l2"
local byKey, last = {}, 0
local stale = true -- the platform's targets don't fit `rows` any more

local function here()
	local self = me()
	local p = self and player(self.id)
	return p and p.pos, self and self.id
end

if able then
	LM.network.listen("leonidamp_spotlight:reset", function()
		for n in table.clone(rows) do
			if type(n) == "number" then
				rows[n] = nil
			end
		end
		stale = true
	end)
	LM.network.listen("leonidamp_spotlight:things", function(list)
		for _, row in list do
			rows[row.n] = row
		end
		stale = true
	end)
	LM.network.listen("leonidamp_spotlight:gone", function(list)
		for _, n in list do
			rows[n] = nil
		end
		stale = true
	end)
end

-- The same functions as on the server, for this game alone.
local function drop(key: string)
	rows[byKey[key]], byKey[key] = nil, nil
	stale = true
end
local function open(fn)
	return function(...)
		local owner = type(invoking) == "function" and invoking()
		if not able then
			return false, "unsupported"
		elseif not owner then
			return false, "unknown_caller"
		end
		return fn(owner, ...)
	end
end
local function clear(owner: string): number
	local count = 0
	for key, n in table.clone(byKey) do
		if rows[n].owner == owner then
			drop(key)
			count += 1
		end
	end
	return count
end
provide("add", open(function(owner, spec)
	local row, why = Focus.read(spec)
	if not row then
		return false, why
	end
	local key = owner .. "/" .. row.id
	local old = rows[byKey[key] or ""]
	if old and Focus.mark(old) == Focus.mark(row) then
		old.handler, old.data, old.options, old.players = row.handler, row.data, row.options, row.players
		return true
	elseif old then
		drop(key)
	end
	last += 1
	row.n, row.owner, row.mine = "l" .. last, owner, true
	rows[row.n], byKey[key], stale = row, row.n, true
	return true
end))
provide("remove", open(function(owner, id)
	local key = owner .. "/" .. tostring(id)
	if not byKey[key] then
		return false
	end
	drop(key)
	return true
end))
provide("clear", open(clear))
provide("has", open(function(owner, id) return byKey[owner .. "/" .. tostring(id)] ~= nil end))
provide("show", open(function(owner, id, players)
	local row, set = rows[byKey[owner .. "/" .. tostring(id)] or ""], Focus.players(players)
	if not row then
		return false, "unknown"
	elseif set == false then
		return false, "bad_players"
	end
	row.players = set
	return true
end))
LM.lifecycle.listen("other_resource_stopping", clear)
LM.lifecycle.listen("resource_started", function()
	emit("leonidamp:spotlight:ready")
end)

if not able then
	-- Said once. The key and command menus of leonidamp_quickmenu go on as they are.
	local told = false
	LM.events.on("playerLoaded", function()
		if not told then
			told = true
			LM.events.notify(word("old"), 8000)
		end
	end)
	return
end

---------------------------------------------------------------------------
-- The platform's targets
---------------------------------------------------------------------------

-- The platform keeps 256 of a resource: the nearest spots and people go first. Six more stand around the player and
-- are always in sight, whichever way they look: with those it says that the key is held, also where there is nothing.
local MOST, REACH = 240, 40
local AROUND = { { 18, 0, 0 }, { -18, 0, 0 }, { 0, 18, 0 }, { 0, -18, 0 }, { 0, 0, 18 }, { 0, 0, -18 } }
local probes, about = {}, {} -- what we asked for -> its id, and back: what it stands for
local centre, crowded = nil, false

local function wanted(at)
	local list, near, far = {}, {}, {}
	for _, row in rows do
		if row.kind == "zone" then
			local d = Focus.gap(row.at, at) - row.radius
			if d <= REACH then
				table.insert(near, { d = d, row = row })
			end
		else
			-- One for all vehicles, one for everybody else, one for each person of the server and each model.
			local key = `{row.kind}:{row.npc or row.model or ""}`
			far[key] = if far[key] and far[key].distance >= row.distance then far[key] else row
		end
	end
	for key, row in far do
		-- Where a person of the server stood when we heard of them.
		table.insert(near, { d = if row.kind == "npc" and row.at then Focus.gap(row.at, at) else 0, row = row, key = key })
	end
	table.sort(near, function(a, b) return a.d < b.d end)
	if #near > MOST and not crowded then
		crowded = true
		print(`{#near} things around the player: only the nearest {MOST} answer`)
	end
	local function whole_kind(key, row)
		list[`{key}:{row.distance}`] = {
			kind = if row.kind == "vehicle" then "car" else row.kind, npc = row.npc, model = row.model, distance = row.distance, about = {},
		}
	end
	for i = 1, math.min(#near, MOST) do
		local row = near[i].row
		if near[i].key then
			whole_kind(near[i].key, row)
			continue
		end
		list[`zone:{row.n}`] = {
			kind = "zone", zone = { x = row.at.x, y = row.at.y, z = row.at.z, radius = row.radius }, distance = row.distance,
			about = { zone = row.n },
		}
	end
	if next(rows) ~= nil then
		for i, o in AROUND do
			list[`around:{i}:{at.x}:{at.y}:{at.z}`] = {
				kind = "zone", zone = { x = at.x + o[1], y = at.y + o[2], z = at.z + o[3], radius = 50 }, distance = 10, about = { around = true },
			}
		end
	end
	return list
end

local function refresh()
	local at = LM.player() and here()
	if at and not stale and centre and Focus.gap(at, centre) < 3 then
		return
	end
	stale, centre = false, at or nil
	local want = if at then wanted(at) else {}
	for key, id in table.clone(probes) do
		if not want[key] then
			target.remove(id)
			probes[key], about[id] = nil, nil
		end
	end
	for key, t in want do
		if not probes[key] then
			local id, why = target.add({ kind = t.kind, npc = t.npc, model = t.model, zone = t.zone, distance = t.distance, label = NAME })
			if not id then
				stale = true -- too many at once: the rest next time
				if why ~= nil and not tostring(why):find("a second", 1, true) then print(`{key}: {why}`) end
				break
			end
			probes[key], about[id] = id, t.about
		end
	end
end
LM.lifecycle.every(500, refresh)

---------------------------------------------------------------------------
-- What is in sight
---------------------------------------------------------------------------

local GAP = 0.3 -- seconds without a question: the key is up. The platform asks every 0.12 s
local beat = nil -- when it asked last, while the key is held
local fresh = false -- it asked since the last frame
local hits = {} -- what it asked about, the nearest first

LM.lifecycle.listen("target_check", function(id, what)
	local known = about[id]
	if known then
		if not fresh then
			fresh = true
			table.clear(hits)
		end
		beat = now()
		if not known.around and type(what) == "table" then
			table.insert(hits, { kind = if what.kind == "car" then "vehicle" else what.kind, zone = known.zone, npc = what.npc, model = what.model,
				vehicle = what.car, player = what.player, x = what.x, y = what.y, z = what.z })
		end
	end
	return false
end)

local function on(row, hit): boolean
	if row.kind ~= hit.kind then
		return false
	elseif row.kind == "zone" then
		return row.n == hit.zone
	elseif row.kind == "model" then
		return row.model == hit.model
	elseif row.kind == "vehicle" and not row.mine and not hit.vehicle then
		return false -- a car of the street: the server doesn't know it
	end
	return row[row.kind] == nil or row[row.kind] == hit[row.kind]
end

-- A spot, a person of the server and an object within a metre of each other are one thing: a clerk and their counter.
local function same(a, b): boolean
	return a == b or (a.kind ~= "player" and a.kind ~= "vehicle" and b.kind ~= "player" and b.kind ~= "vehicle" and Focus.gap(a, b) <= 1)
end

local function thing_of(hit)
	return { kind = hit.kind, npc = hit.npc, model = hit.model, vehicle = hit.vehicle, player = hit.player, x = hit.x, y = hit.y, z = hit.z }
end

local token = 0
local asked = nil -- {key, token, at, fit}: the conditions only the server knows
local ASK_AGAIN, PATIENCE = 1.5, 0.4

LM.network.listen("leonidamp_spotlight:fit", function(t, list)
	if asked and asked.token == t then
		asked.fit = {}
		for _, one in list do
			asked.fit[one[1] .. "/" .. one[2]] = one[3] or true -- or why not
		end
	end
end)

-- What can be done with a hit: the title and the lines, or nil. A third value is true while the server is being asked.
local function lines_of(hit, at, id)
	local found, asking = {}, {}
	for _, h in hits do
		if same(hit, h) then
			for _, row in rows do
				if on(row, h) and (row.players == nil or row.players[id]) and Focus.gap(at, h) <= row.distance + Focus.size(row) then
					table.insert(found, { row = row, what = thing_of(h) })
				end
			end
		end
	end
	if #found == 0 then
		return nil
	end
	table.sort(found, function(a, b)
		if a.row.mine ~= b.row.mine then
			return b.row.mine == true
		end
		return if a.row.mine then #a.row.n < #b.row.n or (#a.row.n == #b.row.n and a.row.n < b.row.n) else a.row.n < b.row.n
	end)
	local key = { hit.kind, tostring(hit.vehicle or hit.player or hit.zone or hit.npc or hit.model) }
	for _, f in found do
		if not f.row.mine and #asking < 24 then
			for _, o in f.row.options do
				if o.asks then
					table.insert(asking, f)
					table.insert(key, tostring(f.row.n))
					break
				end
			end
		end
	end
	local fit, waiting = {}, false
	if #asking > 0 then
		local k = table.concat(key, ":")
		if not asked or asked.key ~= k or now() - asked.at > ASK_AGAIN then
			token += 1
			local numbers = {}
			for i, f in asking do numbers[i] = f.row.n end
			asked = { key = k, token = token, at = now(), fit = if asked and asked.key == k then asked.fit else nil }
			local what = asking[1].what
			for _, f in asking do
				if f.what.model then what = f.what end -- the one kind of which the server knows no place
			end
			LM.network.send("leonidamp_spotlight:look", token, numbers, what)
		end
		fit, waiting = asked.fit or {}, asked.fit == nil and now() - asked.at < PATIENCE
	end
	local title, list = nil, {}
	for _, f in found do
		for _, o in f.row.options do
			local yes, off = true, nil
			if o.when then
				local ok, answer, why = pcall(o.when, id, { id = f.row.id, option = o.id, data = f.row.data, what = f.what })
				yes, off = ok and answer == true, if ok then Focus.short(why, 120) else nil
			elseif o.asks then
				local answer = fit[f.row.n .. "/" .. o.id]
				yes, off = answer == true, if type(answer) == "string" then answer else nil
			end
			if yes then
				off = nil
			end
			if (yes or off) and #list < 12 then
				title = title or f.row.title
				table.insert(list, { key = f.row.n .. "/" .. o.id, row = f.row, option = o, what = f.what, off = off })
			end
		end
	end
	if waiting then
		return nil, nil, true
	elseif #list == 0 then
		return nil
	end
	return title or word(if hit.kind == "vehicle" then "vehicle" elseif hit.kind == "player" then "person" else "thing"), list
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local RTL = { ar = true, he = true, fa = true, ur = true }
local shown = false -- the square is on the screen
local list, title, at, mark, since = nil, nil, 1, nil, 0
local missed = 0
local spent = false -- picked or sent away: nothing more until the key was up
local answered = false -- the core's key was pressed for our prompt
local held = nil -- which key is held, once we know it

local serial = 0 -- of the list on the page: a click on one before it means nothing
local function send_list()
	serial += 1
	local out = {}
	for i, l in list or {} do
		out[i] = { label = l.option.label, icon = l.option.icon, description = l.option.description, off = l.off }
	end
	SendNUIMessage({ action = "list", title = title, rows = out, at = at, serial = serial })
end

local function send_open()
	SendNUIMessage({ action = "open", theme = LM.sdk.shared.config.theme, motion = if Config.reduceMotion then "reduced" else "full",
		dir = if RTL[LM.locale(Config.locale)] then "rtl" else "ltr",
		lang = LM.locale(Config.locale) })
end

-- While the list is open its keys are not the game's: Escape its menu, Enter and the D-pad what they do on a pad.
local PAUSE = { "INPUT_FRONTEND_PAUSE", "INPUT_FRONTEND_PAUSE_ALTERNATE" }
local taken, free_at = false, nil
local function take(on_: boolean)
	if on_ then
		free_at = nil
	end
	if taken == on_ then
		return
	end
	taken = on_
	for _, control in if type(input.block) == "function" then PAUSE else {} do
		input.block(control, on_)
	end
	for _, button in if type(input.hide_pad) == "function" then { "a", "up", "down" } else {} do
		input.hide_pad(button, on_)
	end
end

-- The numbers are the core's quick slots too: it leaves them alone while it hears this at least once a second, and a
-- moment longer than the list. A core without quick slots knows nothing of it, which is as good.
local hold_until = 0
local function hold_numbers(on_: boolean)
	if not on_ or now() >= hold_until then
		hold_until = if on_ then now() + 0.5 else 0
		call("leonidamp_core", "holdNumbers", NAME, on_)
	end
end

-- The pointer, for those who would rather point: the camera and the feet rest meanwhile. The platform goes on looking,
-- since the page takes no keys, so letting go of the key ends this like everything else.
local STILL = { "INPUT_LOOK_LR", "INPUT_LOOK_UD", "INPUT_MOVE_UD", "INPUT_MOVE_LR", "INPUT_MOVE_UP_ONLY" }
local has_pointer = type(SetNuiFocus) == "function" and type(SetNuiFocusKeepInput) == "function" and type(input.block) == "function"
local pointing, unwanted = false, false
local function point(on_: boolean)
	if pointing == on_ or not has_pointer then
		return
	end
	pointing = on_
	SetNuiFocusKeepInput(on_)
	SetNuiFocus(false, on_)
	for _, control in STILL do
		input.block(control, on_, "pointer")
	end
	SendNUIMessage({ action = "pointer", on = on_ })
end

local function empty()
	if not list then
		return
	end
	point(false)
	hold_numbers(false)
	unwanted = false
	list, title, at, mark, answered = nil, nil, 1, nil, false
	free_at = now() + 0.35 -- the key that picked is still down
	LM.core.prompt(NAME, false) -- E is the place's again
	SendNUIMessage({ action = "list" })
end

local function close()
	empty()
	asked = nil
	if shown then
		shown = false
		SendNUIMessage({ action = "close" })
	end
end

local function fill(name: string, lines)
	local parts = { name }
	for i, l in lines do
		parts[i + 1] = l.key .. (l.off or "")
	end
	local new = table.concat(parts, "|")
	if new == mark then
		-- The same lines: what they are on may have moved.
		for i, l in lines do list[i].what = l.what end
		return
	end
	-- The same line stays chosen when others come or go.
	local chosen = list and list[at].key
	at, since = 1, now()
	for i, l in lines do
		if l.key == chosen then at = i end
	end
	list, title, mark = lines, name, new
	take(true)
	hold_numbers(true)
	send_list()
end

local function look()
	local p = LM.player()
	local pos, id = here()
	if not p or not pos or Focus.blocked(p.metadata) then
		return close()
	end
	-- The core says with its prompt whether something of its own is open.
	local hit, busy = LM.core.prompt(NAME, if list then word("pick") else false)
	answered = answered or hit == true
	if busy == true then
		return close()
	end
	if not shown then
		shown = true
		send_open()
	end
	for _, hit in hits do
		local name, lines, waiting = lines_of(hit, pos, id)
		if waiting then
			return -- the server answers in a moment: what is there stays
		elseif name then
			missed = 0
			return fill(name, lines)
		end
	end
	-- One look that misses is a hand that shakes.
	missed += 1
	if missed >= 2 then
		empty()
	end
end

---------------------------------------------------------------------------
-- The keys
---------------------------------------------------------------------------

-- On a pad the platform keeps looking until a pick of its own, and lets go of that when the keys are somebody else's.
local letting = false
local function done(by_pad: boolean)
	spent = true
	close()
	if by_pad then
		letting = true
		input.capture(true)
	end
end

local function pick(i: number, by_pad: boolean)
	local line = list[i]
	if not line or now() - since < 0.15 then
		return -- the list has only just come under their finger
	end
	if line.off then
		at = i
		SendNUIMessage({ action = "refused", at = i })
		return
	end
	SendNUIMessage({ action = "picked", at = i })
	done(by_pad)
	if not line.row.mine then
		LM.network.send("leonidamp_spotlight:pick", line.row.n, line.option.id, line.what)
		return
	end
	local _, id = here()
	local ok, why = pcall(line.row.handler, id, { id = line.row.id, option = line.option.id, data = line.row.data, what = line.what })
	if not ok then
		print(`{line.row.owner}: {line.row.id}/{line.option.id}: {why}`)
		LM.events.notify(word("failed"))
	end
end

local function pad(button: string): boolean
	return type(input.pad_pressed) == "function" and input.pad_pressed(button) == true
end

local function keys()
	hold_numbers(true)
	-- The core's own key for places, E or what the server made of it, is ours while a list is open: one press never opens
	-- the place as well. It also says whether something of its own came up meanwhile, whose keys are the same.
	local hit, busy = LM.core.prompt(NAME, word("pick"))
	if busy == true then
		return close()
	end
	answered = answered or hit == true
	if input.pressed("escape") or input.pressed("backspace") then
		return done(false)
	end
	for i = 1, math.min(#list, 9) do
		if input.pressed(tostring(i)) then
			return pick(i, false)
		end
	end
	if input.pressed("mouse2") then
		unwanted = pointing -- sent away: it doesn't come back by itself
		point(not pointing)
	elseif Config.pointer and not pointing and not unwanted and now() - since > 0.25 and held then
		point(true)
	end
	if pad("a") then
		return pick(at, true)
	elseif (input.pressed("mouse1") and not pointing) or input.pressed("enter") then
		return pick(at, false)
	elseif answered then
		answered = false
		return pick(at, held == nil)
	end
	local step = if type(input.wheel) == "function" then -math.sign(input.wheel()) else 0
	if input.pressed("up") or pad("up") or (pointing and input.pressed("w")) then
		step = -1
	elseif input.pressed("down") or input.pressed("tab") or pad("down") or (pointing and input.pressed("s")) then
		step = 1
	end
	if step ~= 0 and #list > 1 then
		at = (at - 1 + step) % #list + 1
		SendNUIMessage({ action = "at", at = at })
	end
end

-- The keys the platform lets a player hold for this, by the names scripts read them with.
local HOLD = { "lalt", "mouse4", "mouse5", "mouse3", "capslock", "ctrl", "shift", "rcontrol", "rshift" }
local function which(): string?
	-- A letter or the like, when the player bound one.
	local bound = type(input.action_key) == "function" and input.action_key("target")
	if type(bound) == "string" and #bound > 0 and input.has_key(bound:lower()) and input.down(bound:lower()) then
		return bound:lower()
	end
	for _, key in HOLD do
		if input.down(key) then
			return key
		end
	end
	return nil
end

LM.lifecycle.listen("tick", function()
	if letting then
		letting = false
		input.capture(false)
	end
	if free_at and now() >= free_at then
		free_at = nil
		take(false)
	end
	if not beat then
		return -- the key is up
	end
	if fresh and not held and not shown then
		held = which()
	end
	if now() - beat > GAP or (held and not input.down(held)) then
		beat, fresh, held, spent, missed = nil, false, nil, false, 0
		return close()
	end
	if fresh then
		fresh = false
		if not spent then
			look()
		end
	end
	if list and not spent then
		keys()
	end
end)

---------------------------------------------------------------------------
-- What a built-in line does in this game
---------------------------------------------------------------------------

local LICENCES = { driver = true, bike = true, truck = true, weapon = true }
LM.network.listen("leonidamp_spotlight:run", function(how, what, who, first, second)
	if not LM.player() then
		return
	elseif how == "place" and type(what) == "number" then
		LM.network.send("leonidamp:place:use", what) -- as if they had pressed the key there
		return
	end
	-- As if they had typed the command, about the person they looked at.
	local command = how == "person" and Focus.COMMANDS[what]
	if not command or type(who) ~= "string" or not who:match("^[%w_%-]+$") then
		return
	elseif what == "givecash" or what == "fine" then
		if Focus.whole(first) and first > 0 then
			execute(`{command} {who} {string.format("%d", first)}`)
		end
	elseif what == "licence" then
		if (first == "give" or first == "remove") and LICENCES[second] then
			execute(`{command} {first} {who} {second}`)
		end
	else
		execute(`{command} {who}`)
	end
end)

-- From the page, while it has the pointer.
if has_pointer and type(RegisterNUICallback) == "function" then
	local function line_of(m): number?
		return type(m) == "table" and pointing and list and not spent and m.serial == serial and list[m.at] and m.at or nil
	end
	RegisterNUICallback("over", function(m, reply)
		reply({ ok = true })
		at = line_of(m) or at
	end)
	RegisterNUICallback("choose", function(m, reply)
		reply({ ok = true })
		local i = line_of(m)
		if i then pick(i, false) end
	end)
	RegisterNUICallback("aside", function(_, reply)
		reply({ ok = true })
		if pointing and list and not spent then done(false) end
	end)
end

LM.network.listen("leonidamp:client:unload", close)
LM.lifecycle.listen("nui_unloaded", close)
LM.lifecycle.listen("nui_ready", function()
	if shown then
		send_open()
		if list then send_list() end
	end
end)
LM.lifecycle.listen("resource_started", function()
	if type(SetNuiPersistent) == "function" then
		SetNuiPersistent(true) -- the first look shows at once
	end
	LM.network.send("leonidamp_spotlight:hello")
end)
LM.lifecycle.listen("resource_stopping", function()
	close()
	take(false)
end)
