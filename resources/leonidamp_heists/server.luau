-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Heists, all decided here. A player's game only says "here", for a place or a spot of the heist it is in.
-- There is no way to be paid for the game's own shop robberies: only a player's game speaks of those.
local record = player

local function words() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say = LM.messages(words, Config.text.en)
local function word(list, key) return (words()[list] or {})[key] or Config.text.en[list][key] or key end
Heist = { say = say }
-- Down, in cuffs or a rope, or serving a sentence: no part in anything here.
function Heist.free(p) return not p.metadata.isDead and not p.metadata.cuffed and not p.metadata.leonidamp_jail end

for name, def in Config.valuables do
	LM.registry.registerItem(name, { weight = def.weight,
		label = function() return word("items", name)[1] end,
		description = function() return word("items", name)[2] end })
end

---------------------------------------------------------------------------
-- Cooldowns, by the type and name of a place: they outlive a restart and a place that is moved
---------------------------------------------------------------------------

local cooldowns, loaded = {}, false
-- Seconds this place still rests, of `most` at most. Longer means that the clock was set back: put right here too.
local function resting(key, most)
	local till, at = cooldowns[key] or 0, os.time()
	local rest = Rules.rest(till, at, most)
	if till > at + rest then
		cooldowns[key] = at + rest
		db.run("UPDATE leonidamp_heists_rest SET until_at = ? WHERE place = ?", { at + rest, key }, function(_, problem)
			if problem then print("database: " .. tostring(problem)) end
		end)
	end
	return rest
end
LM.events.thread(function()
	if not Loot.run("CREATE TABLE IF NOT EXISTS leonidamp_heists_rest(place TEXT PRIMARY KEY, until_at BIGINT NOT NULL)", {})
		or not Loot.run("DELETE FROM leonidamp_heists_rest WHERE until_at < ?", { os.time() }) then
		return print("no heists until a restart: the database can't be written")
	end
	local rows = LM.events.await(function(done) db.all("SELECT place, until_at FROM leonidamp_heists_rest", {}, done) end)
	if not rows or not Loot.load() then return print("no heists until a restart: the database can't be read") end
	local most = 0
	for _, def in Config.scores do most = math.max(most, def.rest) end
	for _, row in rows do
		cooldowns[row.place] = tonumber(row.until_at)
		resting(row.place, most)
	end
	loaded = true
end)

---------------------------------------------------------------------------
-- Who is who
---------------------------------------------------------------------------

local function here(p) return p.source ~= nil and LM.players.getPlayer(p.source) == p end
local function police(p) return p.job.onDuty == true and table.find(Config.officers, p.job.type) ~= nil end
local function able(p)
	local who = here(p) and record(p.source)
	return who and who.zone == 0 and who.pos ~= nil and type(who.car) ~= "table" and Heist.free(p)
end
-- Hands up is giving up, by the server's own record of who does what gesture.
local function surrendered(p)
	local ok, gesture = pcall(call, "leonidamp_emotes", "currentGesture", p.source)
	return ok and type(gesture) == "string" and gesture:sub(1, 7) == "handsup"
end
local function armed(p)
	local who, list = record(p.source), {}
	for name, hash in Config.weapons do
		local item = LM.sdk.shared.items[name]
		table.insert(list, { item = name, weapon = item and item.weapon or name, hash = hash })
	end
	return Rules.armed(list, p.items, p.metadata.weapons, who and who.weapon)
end
local function guns()
	local list = {}
	for name in Config.weapons do
		local item = LM.sdk.shared.items[name]
		table.insert(list, item and item.label or name)
	end
	table.sort(list)
	return table.concat(list, ", ")
end

---------------------------------------------------------------------------
-- Heists
---------------------------------------------------------------------------

local active = {} -- key of the place -> {key, run, place, kind, def, spots, crew = {source -> player}, began, over?}
local working = {} -- source -> true: one thing at a time
local runs = 0
local timer = nil

local function inside(p, r) return able(p) and not police(p) and p:isNear(r.place, r.def.area) end

local function left(r)
	local n = 0
	for _, spot in r.spots do
		if not spot.done then n += 1 end
	end
	return n
end

local function tell(r)
	local spots = {}
	for i, spot in r.spots do
		local ready = not spot.done and not spot.busy and not Rules.blocked(r.def, r.spots, spot, now())
		spots[i] = { x = spot.x, y = spot.y, z = spot.z, label = word("what", spot.what), ready = ready }
	end
	local count = left(r)
	local state = {
		run = r.run, spots = spots, reach = Config.reach, title = r.place.label, text = say("panel", { left = count }),
		done = #r.spots - count, count = #r.spots, seconds = math.max(0, r.began + r.def.lasts - now()),
	}
	for source in r.crew do LM.network.send(source, "leonidamp_heists:state", state) end
end

local function drop(r, source, quiet)
	local p = r.crew[source]
	if not p then return end
	r.crew[source] = nil
	LM.network.send(source, "leonidamp_heists:state", false)
	if here(p) and not quiet then p:notify(say("left"), "warning") end
end

-- The person behind the counter: with a server after build 196, whose games can do it. On an older one nothing is new.
local keepers = type(world_system) == "table"
-- Every game has its own people, so all of them are told what the one behind the counter does. `act`: "hands_up",
-- "cower", or false to stand again.
local function react(r, act, to)
	if not keepers or Config.reaction == false or r.place.id == nil then return end
	r.act = act
	LM.network.send(to or -1, "leonidamp_heists:keeper", r.place.id, act, math.ceil(math.max(1, r.began + r.def.lasts - now())))
end

-- `failed`: it never began, as it could not be written down.
local function finish(r, failed)
	if r.over then return end
	r.over = true
	active[r.key] = nil
	if r.act then react(r, false) end
	for source, p in table.clone(r.crew) do
		drop(r, source, true)
		if here(p) then
			if failed then p:notify(say("failed"), "error") else p:notify(say("over", { place = r.place.label }), "info") end
		end
	end
	if not next(active) and timer then
		clear_timer(timer)
		timer = nil
	end
end

local function leave(source)
	for _, r in table.clone(active) do
		if r.crew[source] then
			drop(r, source)
			if not next(r.crew) then finish(r) end
		end
	end
end

-- Once a second, and only while there is a heist: who left, and one that lasts too long.
local function sweep()
	for _, r in table.clone(active) do
		for source, p in table.clone(r.crew) do
			if not inside(p, r) or surrendered(p) then drop(r, source) end
		end
		if not next(r.crew) or now() - r.began > r.def.lasts then finish(r) end
	end
end

-- Also when they are gone by then: it did happen.
local function alarm(r)
	local place = r.place.label
	local ok, id, why = pcall(call, "leonidamp_incidents", "alert", {
		title = say("alert"), kind = "heist", place = place, x = r.place.x, y = r.place.y, z = r.place.z,
		jobs = Config.officers, radius = Config.incident.radius, expires = Config.incident.seconds,
	})
	if not ok or (type(id) ~= "number" and why ~= "nobody") then
		-- Without the incident board: told, as any call.
		for _, p in LM.players.getPlayers() do
			if police(p) then
				local text = say("alertText", { place = place })
				p:notify(text, "warning", 10000)
				LM.network.send(p.source, "chat:add", { kind = "system", text = text })
			end
		end
	end
	for _, p in r.crew do p:notify(say("alarm"), "warning") end
	if r.act then react(r, "cower") end
end

local function join(r, p)
	r.crew[p.source] = p
	p:notify(say("joined", { place = r.place.label }), "info")
	tell(r)
end

-- A place that can't be done to its end: said once to the console, and to staff each time it is tried.
local warned = {}
local function incomplete(key, place, stage)
	local text = say("missing", { place = place.label, stage = stage })
	if not warned[key] then print(text) end
	warned[key] = true
	for _, p in LM.players.getPlayers() do
		if p:can("command.place") then p:notify(text, "warning", 10000) end
	end
end

-- A place that staff put into a home of leonidamp_residence, or a home made around it: no heist where somebody lives.
local function in_home(key, place, spots): boolean
	local id = nil
	for _, at in { place, table.unpack(spots) } do
		local ok, home = pcall(call, "leonidamp_residence", "homeOn", { x = at.x, y = at.y, z = at.z })
		if ok and type(home) == "number" then id = home break end
	end
	if not id then return false end
	if not warned["home:" .. key] then print(`no heist at "{place.label}": it or one of its spots is in home {id} of leonidamp_residence`) end
	warned["home:" .. key] = true
	return true
end

-- Waits. `place` as the core gives it, `field` how its spots name it, `kind` one of Config.scores.
local function start(p, place, field, kind)
	local function no(key, values) p:notify(say(key, values), "error") end
	if not loaded then return no("notReady") end
	local def = Config.scores[kind]
	if not def then return no("notHere") end
	local points = LM.registry.getPlaces("heist_point") or {}
	-- Nothing waits from here until the place is taken.
	if not here(p) then return end
	if not able(p) or surrendered(p) then return no("notAble") end
	if police(p) then return no("isPolice") end
	if not p:isNear(place, math.max(Config.entry, (place.radius or 0) + 3)) then return no("notHere") end
	if not Rules.allowed(place, p) then return no("notHere") end
	-- Here and not only at the key: the command and a gun pointed at somebody come this way too, also for a shop.
	if not LM.discord.at(p, place) then return end
	if not armed(p) then return no("notArmed", { guns = guns() }) end
	local key = field .. ":" .. place.name
	local r = active[key]
	if r and r.crew[p.source] then return end
	local function elsewhere(source)
		for _, other in active do
			if other.crew[source] then return true end
		end
		return false
	end
	if elsewhere(p.source) then return no("elsewhere") end
	if r then return join(r, p) end
	local rest = resting(key, def.rest)
	if rest > 0 then return no("cooldown", { minutes = math.ceil(rest / 60) }) end
	local spots = Rules.spots(def, place, field, points)
	if in_home(key, place, spots) then return no("notHere") end
	local missing = Rules.missing(def, spots)
	if missing then
		incomplete(key, place, missing)
		return no("notHere")
	end
	local officers, crew, count = 0, {}, 0
	for _, other in LM.players.getPlayers() do
		if police(other) then
			if Heist.free(other) then officers += 1 end
		elseif other ~= p and able(other) and not surrendered(other) and not elsewhere(other.source) and other:isNear(place, def.area) and Rules.allowed(place, other)
			and not LM.discord.missing(other, place.data.requires) and armed(other) then
			crew[other.source] = other
			count += 1
		end
	end
	if officers < def.officers then return no("noPolice", { count = def.officers }) end
	if count + 1 < def.hands then return no("noCrew", { count = def.hands }) end
	if def.hands <= 1 then crew = {} end -- alone is enough: nobody is taken along who didn't ask
	crew[p.source] = p
	runs += 1
	r = { key = key, run = runs, place = place, kind = kind, def = def, crew = crew, began = now(),
		spots = spots }
	active[key] = r
	-- Written before anything can be taken: a crash never makes a place that was robbed ready again.
	local till = os.time() + def.rest
	if not Loot.run([[INSERT INTO leonidamp_heists_rest(place, until_at) VALUES(?, ?)
		ON CONFLICT(place) DO UPDATE SET until_at = excluded.until_at]], { key, till }) then
		return finish(r, true)
	end
	cooldowns[key] = till
	LM.lifecycle.after(math.max(0, def.callAfter) * 1000, function() alarm(r) end)
	if r.over then return end -- the last of them left meanwhile
	react(r, "hands_up")
	timer = timer or LM.lifecycle.every(1000, sweep)
	for _, other in r.crew do
		if here(other) then other:notify(say("started", { place = place.label }), "warning") end
	end
	r.open = true
	tell(r)
end

local function near(p, r, spot) return p:isNear(spot, Config.reach + 1) end

-- Waits. One player at one spot, from the first second to the last.
local function work(p, r, spot)
	local function no(key, values) p:notify(say(key, values), "error") end
	if not inside(p, r) or not near(p, r, spot) or spot.done then return end
	local owed = Loot.waiting(p)
	if owed then
		Loot.settle(p)
		if Loot.waiting(p) then no("heldFirst", { what = Loot.words(owed) }) end
		return
	end
	if spot.busy then return no("busy") end
	local why, value = Rules.blocked(r.def, r.spots, spot, now())
	if why then return no(why, { what = word("names", value), seconds = value }) end
	local step = Rules.step(r.def, spot.what)
	local function stays() return not r.over and r.crew[p.source or 0] == p and inside(p, r) and near(p, r, spot) end
	spot.busy = true
	tell(r)
	local began = now()
	local held = p:progress({ label = word("working", spot.what), ms = step.ms, stop = function() return not stays() end })
	-- The bar runs in their game and may say it is full a little early. The time is ours.
	while held and stays() and now() - began < step.ms / 1000 do
		LM.events.wait(math.max(20, (step.ms / 1000 - (now() - began)) * 1000))
	end
	if held and stays() and not surrendered(p) and LM.discord.at(p, r.place) then
		-- Drawn once: what couldn't be written down is the same at the next try.
		spot.loot = spot.loot or Rules.draw(step, math.random)
		if Rules.empty(spot.loot) or Loot.give(p, spot.loot, r.place.label) then
			spot.done = true
			if Rules.empty(spot.loot) and here(p) then p:notify(say("done"), "success") end
		else
			no("failed")
		end
	elseif here(p) then
		p:notify(say("stopped"), "warning")
	end
	spot.busy = nil
	if r.over then return end
	if spot.done and step.delay then
		spot.opens = now() + step.delay
		for _, other in r.crew do other:notify(say("opening", { seconds = step.delay }), "info") end
		LM.lifecycle.after(step.delay * 1000 + 20, function()
			if r.over then return end
			for _, other in r.crew do other:notify(say("open"), "success") end
			tell(r)
		end)
	end
	if left(r) == 0 then return finish(r) end
	tell(r)
end

LM.network.limit("leonidamp_heists:work", 10, 5000)
LM.network.listen("leonidamp_heists:work", function(source, run, index)
	local p = LM.players.getPlayer(source)
	if not p or type(run) ~= "number" or type(index) ~= "number" or working[source] then return end
	for _, r in active do
		if r.run ~= run or not r.open or r.crew[source] ~= p then continue end
		local spot = r.spots[index]
		if not spot or not LM.events.cooldown(source, "work", Config.pause) then return end
		working[source] = p
		LM.events.thread(function()
			local ok, problem = pcall(work, p, r, spot)
			if working[source] == p then working[source] = nil end
			if not ok then
				spot.busy = nil
				error(problem, 0)
			end
		end)
		return
	end
end)

---------------------------------------------------------------------------
-- Ways in, and out
---------------------------------------------------------------------------

LM.registry.registerPlaceType("heist", {
	radius = 2, blip = Config.blips.heist ~= false, icon = Config.blips.heist or nil, colour = "red", ped = "random", group = "heist",
	label = function() return say("heist") end, prompt = function() return say("heistPrompt") end,
	description = function() return say("heistHelp") end, fields = function() return { score = say("fieldScore") } end,
}, function(p, place)
	if LM.events.cooldown(p.source, "start", Config.pause) then start(p, place, "heist", tostring(place.data.score or "cornerstore")) end
end)
LM.registry.registerPlaceType("heist_point", {
	hidden = true, group = "heist", label = function() return say("spot") end, description = function() return say("spotHelp") end,
	fields = function() return { heist = say("fieldHeist"), shop = say("fieldShop"), stage = say("fieldStage") } end,
}, function() end)

if Config.command then
	LM.events.registerCommand(Config.command, { playersOnly = true, help = function() return say("help") end }, function(context)
		local p = context.player
		if not LM.events.cooldown(p.source, "start", Config.pause) then return end
		local best, least, kindOf, fieldOf = nil, math.huge, nil, nil
		local function look(field, kinds)
			for _, place in LM.registry.getPlaces(field) or {} do
				if not Rules.allowed(place, p) then continue end
				local kind = kinds(place)
				local at = here(p) and p:position()
				local far = kind and at and LM.sdk.distance(at, place) or math.huge
				if far < least then best, least, kindOf, fieldOf = place, far, kind, field end
			end
		end
		look("heist", function(place) return tostring(place.data.score or "cornerstore") end)
		if next(Config.counters) then look("shop", function(place) return Config.counters[tostring(place.data.stock or "general")] end) end
		if not best or least > Config.entry then return p:notify(say("notHere"), "error") end
		start(p, best, fieldOf, kindOf)
	end)
end

-- Their game says whom they point a gun at. It may say anything: what start() asks is asked all the same, and nothing is
-- gained by it that the prompt doesn't give.
if keepers then
	LM.network.limit("leonidamp_heists:aimed", 3, 5000)
	LM.network.listen("leonidamp_heists:aimed", function(source, id)
		local p = LM.players.getPlayer(source)
		if not p or not Config.aim or type(id) ~= "number" or police(p) or not LM.events.cooldown(source, "start", Config.pause) then return end
		LM.events.thread(function()
			for _, field in { "heist", "shop" } do
				for _, place in LM.registry.getPlaces(field) or {} do
					if place.id ~= id then continue end
					local kind = if field == "heist" then tostring(place.data.score or "cornerstore") else Config.counters[tostring(place.data.stock or "general")]
					if kind and here(p) and p:isNear(place, math.max(Config.entry, (place.radius or 0) + 3)) then start(p, place, field, kind) end
					return
				end
			end
		end)
	end)
	-- A game whose scripts start: whether aiming counts, and who has their hands up already.
	LM.network.limit("leonidamp_heists:aim", 3, 5000)
	LM.network.listen("leonidamp_heists:aim", function(source)
		LM.network.send(source, "leonidamp_heists:aim", Config.aim)
		for _, r in active do
			if r.act then react(r, r.act, source) end
		end
	end)
end

LM.events.on("playerDown", function(p) leave(p.source) end)
LM.events.on("playerUpdated", function(p, key)
	if key == "metadata" and p.source and not Heist.free(p) then leave(p.source) end
end)
LM.events.on("playerUnloaded", function(_, _, source)
	working[source] = nil
	leave(source)
end)

-- Read only, for other scripts: the heists going on.
provide("active", function()
	local list = {}
	for _, r in active do
		table.insert(list, { place = r.place.name, label = r.place.label, score = r.kind, x = r.place.x, y = r.place.y, z = r.place.z, left = left(r) })
	end
	return list
end)

-- Ends the heist this player is in, for the whole crew. The caller has checked who may. true, or false and why.
provide("stop", function(source)
	for _, r in active do
		if r.crew[source] then
			finish(r)
			return true
		end
	end
	return false, "no_heist"
end)
