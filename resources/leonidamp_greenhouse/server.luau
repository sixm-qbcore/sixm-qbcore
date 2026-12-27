-- Plants and stations in the world: who sees them, and what a player may do with one. A player's game only says which
-- object the key was pressed at. Everything else is looked at here, before and after each bar and each menu.
--
-- What a plant is follows from two numbers, the second it was put down and the second it is now (rules.luau). Nothing
-- counts along, and it grows on while the server is off.

local things = Store.things
local CHANNEL = "leonidamp_greenhouse:"
local HOUR = 60 -- minutes

---------------------------------------------------------------------------
-- Words and items
---------------------------------------------------------------------------

Text = {}
local function words() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say = LM.messages(words, Config.text.en)
Text.say = say

local function entry(list: string, key: string)
	return (words()[list] or {})[key] or Config.text.en[list][key]
end

function Text.item(name: string): string
	local item = LM.sdk.shared.items[name]
	return item and item.label or name
end

for name, def in Config.items do
	LM.registry.registerItem(name, {
		weight = def.weight, stack = def.stack,
		label = function() return entry("items", name)[1] end,
		description = function() return entry("items", name)[2] end,
	})
end
for name, def in Config.products do
	for i, grade in Config.grades do
		LM.registry.registerItem(Rules.itemName(name, i), {
			weight = def.weight,
			label = function() return say("graded", { item = entry("items", name)[1], grade = entry("grades", grade.name) or grade.name }) end,
			description = function() return entry("items", name)[2] end,
		})
	end
end

for _, problem in Rules.check(Config) do print("config.luau: " .. problem) end
if Config.clock ~= 1 then print(`config.luau: the clock runs {Config.clock} times as fast. That is for tests.`) end

---------------------------------------------------------------------------
-- What an object is now
---------------------------------------------------------------------------

local function plantNow(t)
	return Rules.plant(Config.species[t.type], t.born, t.tended, os.time(), Config.clock)
end

local function finished(t): boolean
	return t.batch ~= nil and os.time() >= t.batch.ready
end

-- Its prompt and the colour of its mark.
local function looks(t): (string, string)
	if t.kind == "station" then
		if finished(t) then return say("promptReady"), "green" end
		return say("promptStation"), "blue"
	end
	local state = plantNow(t)
	if state.withered then return say("promptWithered"), "red" end
	if state.ripe then return say("promptRipe"), "green" end
	return say("promptPlant"), "blue"
end

local function modelOf(t): string?
	if t.kind == "station" then return Config.benches[t.type].model end
	local model = Config.species[t.type].model
	if type(model) ~= "table" then return model end
	return model[math.min(#model, plantNow(t).stage)]
end

---------------------------------------------------------------------------
-- Who sees what
---------------------------------------------------------------------------

local CELL = 50
local props = Config.props and type(prop) == "table" and type(prop.place) == "function" and type(prop.remove) == "function"
local PROPS = 500 -- the platform takes 512 from one resource
local placed, count, told = {}, 0, {} -- object id -> {handle, model, seen}; how many; player number -> what they were sent
local refused = {}

local function where(source: number?)
	local at = source and player(source)
	return at and at.pos and at.zone == 0 and at or nil
end

local function key(x: number, y: number): number
	return math.floor(x / CELL) * 100000 + math.floor(y / CELL)
end

local function grid()
	local cells = {}
	for _, t in things do
		if not t.pending then
			local cell = key(t.x, t.y)
			if not cells[cell] then cells[cell] = {} end
			table.insert(cells[cell], t)
		end
	end
	return cells
end

local function around(cells, pos, radius: number)
	local found = {}
	for x = math.floor((pos.x - radius) / CELL), math.floor((pos.x + radius) / CELL) do
		for y = math.floor((pos.y - radius) / CELL), math.floor((pos.y + radius) / CELL) do
			for _, t in cells[x * 100000 + y] or {} do
				local d = LeonidaMP.distance(t, pos)
				if d <= radius then table.insert(found, { t = t, d = d }) end
			end
		end
	end
	table.sort(found, function(a, b) return if a.d == b.d then a.t.id < b.t.id else a.d < b.d end)
	return found
end

local function takeProp(id: number)
	local old = placed[id]
	if old then
		placed[id] = nil
		count -= 1
		pcall(prop.remove, old.handle)
	end
end

local function showProp(t)
	local model, old = modelOf(t), placed[t.id]
	if old and old.model == model then
		old.seen = now()
		return
	end
	takeProp(t.id)
	if not model or count >= PROPS or refused[model] then return end
	local ok, handle = pcall(prop.place, { model = "0x" .. model, x = t.x, y = t.y, z = t.z, heading = t.h, zone = 0, distance = Config.propDistance })
	if ok and type(handle) == "number" then
		placed[t.id] = { handle = handle, model = model, seen = now() }
		count += 1
	else
		refused[model] = true
		print(`model {model} isn't shown: {handle}`)
	end
end

local function look()
	if not Store.loaded then return end
	local cells = grid()
	for _, p in LM.players.getPlayers() do
		local at = where(p.source)
		local list, parts = {}, {}
		if at then
			for _, near in around(cells, at.pos, if props then math.max(Config.view, Config.propDistance) else Config.view) do
				local t = near.t
				if props and near.d <= Config.propDistance then showProp(t) end
				if near.d <= Config.view and #list < Config.shown then
					local text, colour = looks(t)
					table.insert(list, { id = t.id, x = t.x, y = t.y, z = t.z, text = text, colour = if Config.marks then colour else nil })
				end
			end
		end
		table.sort(list, function(a, b) return a.id < b.id end)
		for i, row in list do parts[i] = row.id .. row.text end
		local sum = table.concat(parts, "|")
		if (told[p.source] or "") ~= sum then
			told[p.source] = sum
			LM.network.send(p.source, CHANNEL .. "near", list, Config.useDistance)
		end
	end
	for id, old in table.clone(placed) do
		if not things[id] or now() - old.seen > 10 then takeProp(id) end
	end
end
LM.lifecycle.every(1000, look)

local soon = false
function Store.changed()
	if soon then return end
	soon = true
	LM.lifecycle.after(50, function()
		soon = false
		look()
	end)
end

LM.events.on("playerLoaded", function(p)
	told[p.source] = nil
	Store.back(p.citizenid) -- not left to the sweep: they may be gone again by then
end)
LM.events.on("playerUnloaded", function(_, _, source) if source then told[source] = nil end end)
LM.lifecycle.listen("player_left", function(p) told[p.id] = nil end)

---------------------------------------------------------------------------
-- What a player may do
---------------------------------------------------------------------------

Act = {}

local function refuse(p, name: string, values)
	LM.ui.notify(p, say(name, values), "error")
	return nil
end
Act.refuse = refuse

-- On their feet, not in handcuffs or rope, not in jail, and in the world everyone shares.
local function able(p): boolean
	local at = where(p.source)
	return at ~= nil and type(at.car) ~= "table" and not p.metadata.isDead and not p.metadata.cuffed
		and not p.metadata.leonidamp_jail
end
Act.able = able

local function near(p, t): boolean
	local at = where(p.source)
	return at ~= nil and LeonidaMP.distance(at.pos, t) <= Config.useDistance + 1
end

local function law(p): boolean
	local job = LM.sdk.shared.jobs[p.job.name]
	return p.job.onDuty == true and p.job.grade.level >= Config.lawmen.grade and job ~= nil and table.find(Config.lawmen.types, job.type) ~= nil
		and select(2, pcall(call, "leonidamp_jobs", "barred", p.source)) ~= true
end

local function staff(p): boolean return p:can("command.greenhouse") end
local function owns(p, t): boolean return t.owner == p.citizenid end

local function tellOwner(p, t, name: string)
	local owner = not owns(p, t) and LM.players.getPlayerByCitizenId(t.owner)
	if owner then LM.ui.notify(owner, say(name), "warning", 8000) end
end

-- Someone may have seen it. Works without leonidamp_incidents too.
function Act.alert(p, what: string)
	local at = where(p.source)
	if not at or math.random() * 100 >= (Config.alert[what] or 0) then return end
	pcall(call, "leonidamp_incidents", "alert", {
		title = say("alertTitle"), x = at.pos.x, y = at.pos.y, z = at.pos.z, radius = 40, jobs = Config.lawmen.types,
		except = p.source, -- an officer who does it isn't called to it
	})
end

local working = {} -- citizen id -> true

-- Runs fn(p, t, ...) for someone who does nothing else, at an object nobody else is at.
function Act.alone(p, t, fn, ...)
	local id = p.citizenid
	if not Store.loaded then return refuse(p, "notReady") end
	if working[id] or Store.busy(id) or not LM.events.cooldown(p.source, "act", Config.actionDelay) then return refuse(p, "wait") end
	if t and (t.lock or t.step) then return refuse(p, "busy") end
	working[id] = true
	if t then t.lock = id end
	local ok, problem = pcall(fn, p, t, ...)
	working[id] = nil
	if t then t.lock = nil end
	if not ok then error(problem, 0) end
end

-- Waits for a bar. False when they stopped, left, or the object went.
local function work(p, t, label: string, ms: number): boolean
	local function lost() return not able(p) or (t ~= nil and (things[t.id] ~= t or not near(p, t))) end
	if lost() then
		refuse(p, if t and things[t.id] ~= t then "gone" else "unable")
		return false
	end
	local done = LM.ui.progress(p, { label = say(label), ms = ms, stop = lost })
	if done == true and p.source and not lost() then return true end
	refuse(p, if t and things[t.id] ~= t then "gone" else "stopped")
	return false
end

local function explain(p, why: string?, item: string?, need: number?)
	if why == "too_heavy" or why == "no_room" then return refuse(p, "pocketsFull") end
	if why == "not_enough_items" and item then return refuse(p, "missing", { item = Text.item(item), count = need or 1 }) end
	return refuse(p, if why == "unsure" then "unsure" else "failed")
end
Act.explain = explain

local function good(p, name: string, values) LM.ui.notify(p, say(name, values), "success") end
Act.good = good

---------------------------------------------------------------------------
-- Putting down
---------------------------------------------------------------------------

local function in_home(p, pos): boolean
	local ok, id = pcall(call, "leonidamp_residence", "homeOn", pos)
	if not ok or type(id) ~= "number" then return false end
	return Config.homes ~= true or call("leonidamp_residence", "mayEnter", p.source, id) ~= true
end

-- Where in front of them, or nil, why not and values for the text.
local function spot(p, kind: string)
	local at = able(p) and where(p.source)
	if not at then return nil, "unable" end
	local h = tonumber(at.heading) or 0
	local x, y = at.pos.x - math.sin(math.rad(h)) * Config.placeAhead, at.pos.y + math.cos(math.rad(h)) * Config.placeAhead
	local pos = { x = x, y = y, z = at.pos.z - Config.groundBelow }
	if in_home(p, pos) then return nil, "inHome" end
	for _, circle in Config.blocked do
		if LeonidaMP.distance(circle, pos) <= circle.radius then return nil, "blocked" end
	end
	local all, mine, close = 0, 0, 0
	for _, t in things do
		all += 1
		if t.kind == kind and t.owner == p.citizenid then mine += 1 end
		local d = LeonidaMP.distance(t, pos)
		if d < Config.gap then return nil, "tooClose" end
		if t.kind == "plant" and d <= Config.crowd.radius then close += 1 end
	end
	if mine >= Config.quota[kind] then return nil, "tooMany", { count = mine } end
	if all >= Config.worldLimit then return nil, "full" end
	if kind == "plant" and close >= Config.crowd.limit then return nil, "crowded" end
	return pos, h
end

local function putDown(p, _, kind: string, type_: string, item: string)
	local plant = kind == "plant"
	local pos, why, values = spot(p, kind)
	if not pos then return refuse(p, why, values) end
	if not work(p, nil, if plant then "planting" else "placing", if plant then Config.bars.plant else Config.bars.place) then return end
	pos, why, values = spot(p, kind) -- the bar took a while
	if not pos then return refuse(p, why, values) end
	local t = Store.reserve({
		kind = kind, type = type_, owner = p.citizenid, x = pos.x, y = pos.y, z = pos.z, h = why, born = os.time(), tended = 0,
	})
	local ok, reason = Store.commit(p, t, { take = { { name = item, count = 1 } } }, { kind = "create" })
	if not ok then return explain(p, reason, item) end
	good(p, if plant then "planted" else "placed")
	if plant then Act.alert(p, "plant") end
end

for type_, def in Config.species do
	LM.registry.registerUsableItem(def.spore, function(p) Act.alone(p, nil, putDown, "plant", type_, def.spore) end)
end
for type_, def in Config.benches do
	LM.registry.registerUsableItem(def.item, function(p) Act.alone(p, nil, putDown, "station", type_, def.item) end)
end

---------------------------------------------------------------------------
-- Plants
---------------------------------------------------------------------------

local ACTIONS = {}

function ACTIONS.tend(p, t)
	if not plantNow(t).wants then return refuse(p, "tendLater") end
	if not work(p, t, "tending", Config.bars.tend) then return end
	local state = plantNow(t)
	if not state.wants then return refuse(p, "tendLater") end
	local before = t.tended
	t.tended += 2 ^ state.window
	if not Store.save(t) then
		t.tended = before
		return refuse(p, "failed")
	end
	good(p, "tended")
end

function ACTIONS.harvest(p, t)
	if not Config.openHarvest and not owns(p, t) then return refuse(p, "notYours") end
	if not plantNow(t).ripe then return refuse(p, "notRipe") end
	if not work(p, t, "harvesting", Config.bars.harvest) then return end
	local state = plantNow(t)
	if not state.ripe then return refuse(p, "notRipe") end
	local name = Rules.itemName(Config.species[t.type].makes, Rules.gradeOf(state.quality, Config.grades))
	local ok, why = Store.commit(p, t, { give = { { name = name, count = state.crop } } }, { kind = "delete" })
	if not ok then return explain(p, why) end
	good(p, "harvested", { count = state.crop, item = Text.item(name) })
	tellOwner(p, t, "stolen")
	Act.alert(p, "harvest")
end

function ACTIONS.clear(p, t)
	if not owns(p, t) and not plantNow(t).withered then return refuse(p, "notYours") end
	if not work(p, t, "clearing", Config.bars.clear) then return end
	if not owns(p, t) and not plantNow(t).withered then return refuse(p, "notYours") end
	if not Store.remove({ t }) then return refuse(p, "failed") end
	good(p, "cleared")
end

---------------------------------------------------------------------------
-- Stations
---------------------------------------------------------------------------

local function have(p)
	return function(item: string): number return p:itemCount(item) end
end

local function mostRuns(p, recipe): number
	local counts = {}
	local function total(item)
		if not Config.products[item] then return p:itemCount(item) end
		local n = 0
		for grade in Config.grades do n += p:itemCount(Rules.itemName(item, grade)) end
		return n
	end
	for _, line in recipe.uses do table.insert(counts, total(line[1]) // line[2]) end
	return math.min(recipe.most, table.unpack(counts))
end

local function start(p, t, name: string, runs: number)
	local recipe = Config.blends[name]
	if not owns(p, t) then return refuse(p, "notYours") end
	if t.batch then return refuse(p, "notEmpty") end
	if not work(p, t, "starting", Config.bars.start) then return end
	if t.batch then return refuse(p, "notEmpty") end
	local takes, grade, need = Rules.craft(recipe, runs, have(p), Config.products, Config.grades)
	if not takes then return refuse(p, "missing", { count = need, item = entry("items", grade)[1] }) end
	local span = Rules.span(recipe.minutes, Config.clock)
	local batch = { item = Rules.itemName(recipe.makes, grade), count = recipe.count * runs, ready = os.time() + span }
	local ok, why = Store.commit(p, t, { take = takes }, { kind = "batch", batch = batch })
	if not ok then return explain(p, why, takes[1].name, takes[1].count) end
	good(p, "started", { left = math.ceil(span / 60) })
	Act.alert(p, "craft")
end

function ACTIONS.collect(p, t)
	if not Config.openHarvest and not owns(p, t) then return refuse(p, "notYours") end
	if not finished(t) then return refuse(p, "notRipe") end
	if not work(p, t, "collecting", Config.bars.collect) then return end
	if not finished(t) then return refuse(p, "notRipe") end
	local batch = t.batch
	local ok, why = Store.commit(p, t, { give = { { name = batch.item, count = batch.count } } }, { kind = "batch" })
	if not ok then return explain(p, why) end
	good(p, "harvested", { count = batch.count, item = Text.item(batch.item) })
	tellOwner(p, t, "stolen")
end

function ACTIONS.pack(p, t)
	if not owns(p, t) then return refuse(p, "notYours") end
	if t.batch then return refuse(p, "notEmpty") end
	if not work(p, t, "clearing", Config.bars.clear) then return end
	local ok, why = Store.commit(p, t, { give = { { name = Config.benches[t.type].item, count = 1 } } }, { kind = "delete" })
	if not ok then return explain(p, why) end
	good(p, "packed")
end

---------------------------------------------------------------------------
-- Police and staff
---------------------------------------------------------------------------

function ACTIONS.seize(p, t)
	if not law(p) then return refuse(p, "unable") end
	if not work(p, t, "seizing", Config.bars.seize) then return end
	if not law(p) then return refuse(p, "unable") end
	local give = {}
	if Config.lawmen.evidence then
		give[1] = { name = Config.lawmen.evidence, count = 1, metadata = { what = entry(t.kind .. "s", t.type), case = t.id, at = os.time() } }
	end
	local ok, why = Store.commit(p, t, { give = give }, { kind = "delete" })
	if not ok then return explain(p, why) end
	good(p, "seized")
	tellOwner(p, t, "seizedYours")
end

function ACTIONS.remove(p, t)
	if not staff(p) then return refuse(p, "unable") end
	if not Store.remove({ t }) then return refuse(p, "failed") end
	good(p, "cleared")
end

---------------------------------------------------------------------------
-- The menu of an object
---------------------------------------------------------------------------

local function minutes(seconds: number): number return math.ceil(seconds / 60) end

local function status(t): string
	if t.kind == "station" then
		if not t.batch then return say("idle") end
		if finished(t) then return say("finished", { count = t.batch.count, item = Text.item(t.batch.item) }) end
		return say("working", { left = minutes(t.batch.ready - os.time()) })
	end
	local state = plantNow(t)
	if state.withered then return say("withered") end
	if state.ripe then return say("ripe", { quality = state.quality }) end
	return say("growing", { stage = state.stage, stages = Config.species[t.type].looks, left = minutes(state.left), quality = state.quality })
end

local function rows(p, t)
	local list = {}
	local function add(action: string, label: string?, more)
		local row = more or {}
		row.label, row.value = label or say(action), row.value or action
		table.insert(list, row)
	end
	if t.kind == "plant" then
		local state = plantNow(t)
		if state.ripe and (Config.openHarvest or owns(p, t)) then add("harvest") end
		if state.window then
			add("tend", nil, { disabled = not state.wants, description = if state.wants then nil else say("tendLater") })
		end
		if owns(p, t) or state.withered then add("clear") end
	else
		if finished(t) and (Config.openHarvest or owns(p, t)) then add("collect") end
		if owns(p, t) and not t.batch then
			for _, name in Config.benches[t.type].blends do
				local recipe, parts = Config.blends[name], {}
				for i, line in recipe.uses do parts[i] = `{line[2]} x {entry("items", line[1])[1]}` end
				add("start", say("start", { item = entry("items", recipe.makes)[1] }), {
					value = "start:" .. name, right = `x {recipe.count}`, description = say("needs", { list = table.concat(parts, ", ") }),
					disabled = mostRuns(p, recipe) < 1,
				})
			end
			add("pack")
		end
	end
	if law(p) then add("seize") end
	if staff(p) then add("remove") end
	return list
end

local function choose(p, t)
	local list = rows(p, t)
	if #list == 0 then return LM.ui.notify(p, status(t)) end
	local at = { x = t.x, y = t.y, z = t.z }
	local value = LM.ui.menu(p, { title = entry(t.kind .. "s", t.type), subtitle = status(t), items = list, near = at, reach = Config.useDistance + 1 })
	if type(value) ~= "string" or not p.source then return end
	local recipe = value:match("^start:(.+)$")
	local runs
	if recipe then
		local most = mostRuns(p, Config.blends[recipe])
		if most < 1 then return refuse(p, "failed") end
		local form = LM.ui.input(p, { title = entry("items", Config.blends[recipe].makes)[1],
			fields = { { name = "count", label = say("howMany"), type = "number", min = 1, max = most, default = 1, required = true } } })
		runs = form and form.count
		if not runs or not p.source then return end
	end
	if things[t.id] ~= t then return refuse(p, "gone") end
	if not able(p) or not near(p, t) then return refuse(p, "unable") end
	if recipe then return Act.alone(p, t, start, recipe, runs) end
	Act.alone(p, t, ACTIONS[value])
end

LM.network.limit(CHANNEL .. "use", 4, 2000)
LM.network.listen(CHANNEL .. "use", function(source, id)
	local p = LM.players.getPlayer(source)
	local t = p and type(id) == "number" and things[id]
	if not t or t.pending or not able(p) or not near(p, t) then return end
	LM.events.thread(choose, p, t)
end)

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------

LM.lifecycle.every(2000, function() if Store.loaded then Store.settle() end end)

-- What nobody needs any more goes, 50 at a time: withered plants, and everything of an owner who is deleted or has been
-- away for long. Never something of a person who plays, or that somebody is at.
local function clear(gone)
	local old = {}
	for _, t in things do
		if #old < 50 and not t.pending and not t.lock and not t.step and gone(t) then
			t.lock = "clearing"
			table.insert(old, t)
		end
	end
	if #old > 0 and not Store.remove(old) then
		for _, t in old do t.lock = nil end
	end
end

local asked = {} -- citizen id -> when the core last said that they exist
local function recently(id: string): boolean
	return asked[id] ~= nil and now() - asked[id] < Rules.span(HOUR, Config.clock)
end
-- Waits. Whether the core has no such character any more.
local function deleted(id: string): boolean
	local who, why = LM.sdk.call("character.get", id)
	if who then asked[id] = now() end
	return not who and why == "not_found"
end

local ASK = 5 -- characters looked up in one sweep
local last, saved = now(), now()
local function sweep()
	local passed, here = now() - last, {}
	last = now()
	if not LM.ready() then return end -- nobody can be seen: that is no absence
	for _, p in LM.players.getPlayers() do here[p.citizenid] = true end
	local due = now() - saved >= Rules.span(5, Config.clock)
	if due then saved = now() end
	Store.away(passed, here, due)

	if Config.clearHours > 0 then
		local most = Rules.span(Config.clearHours * HOUR, Config.clock)
		clear(function(t) return t.kind == "plant" and plantNow(t).witheredFor >= most end)
	end
	local function after(limit: number) -- owners away for so many minutes
		local list, most = {}, Rules.span(limit, Config.clock)
		for id, seconds in Store.idle do
			if limit > 0 and seconds >= most and not here[id] then table.insert(list, id) end
		end
		return list
	end
	local gone = {}
	for _, id in after(Config.abandonedDays * 24 * HOUR) do gone[id] = Store.idle[id] end
	local looked = 0
	for _, id in after(Config.deletedHours * HOUR) do
		if not gone[id] and looked < ASK and not recently(id) then
			looked += 1
			local seconds = Store.idle[id]
			if deleted(id) then gone[id] = seconds end
		end
	end
	if next(gone) then
		-- The questions took a while: whoever is back by now, or was, keeps everything.
		clear(function(t) return gone[t.owner] ~= nil and gone[t.owner] == Store.idle[t.owner] and not LM.players.getPlayerByCitizenId(t.owner) end)
	end
end

-- Their phone (leonidamp_phone) tells the owner once when something is ready. What was ready before this start isn't told again.
local told, first = {}, true -- id -> true
local function news()
	for id in told do if not things[id] then told[id] = nil end end
	for id, t in things do
		local state = t.kind == "plant" and plantNow(t) or nil
		local ready = if state then state.ripe else finished(t)
		if not ready then
			told[id] = nil
		elseif not told[id] then
			told[id] = true
			if first then continue end
			pcall(call, "leonidamp_phone", "notify", t.owner, {
				app = "os", title = if state then entry("plants", t.type) else entry("stations", t.type),
				text = if state then say("ripe", { quality = state.quality }) else say("finished", { count = t.batch.count, item = Text.item(t.batch.item) }),
			})
		end
	end
	first = false
end
LM.lifecycle.every(15000, function() if Store.loaded and LM.ready() then news() end end)

local sweeping = false
LM.lifecycle.every(math.max(1, Config.sweep) * 1000, function()
	if not Store.loaded or sweeping then return end
	sweeping = true
	LM.events.thread(function()
		local ok, problem = pcall(sweep)
		sweeping = false
		if not ok then error(problem, 0) end
	end)
end)

---------------------------------------------------------------------------
-- For other resources
---------------------------------------------------------------------------

-- call("leonidamp_greenhouse", "summary") -> {ready, plants, stations, open, props}
provide("summary", function()
	local n = { plant = 0, station = 0 }
	for _, t in things do if not t.pending then n[t.kind] += 1 end end
	return { ready = Store.loaded, plants = n.plant, stations = n.station, open = Store.open(), props = count }
end)

-- call("leonidamp_greenhouse", "object", 12) -> what it is now, or nil and "not_found"
provide("object", function(id)
	local t = type(id) == "number" and things[id]
	if not t or t.pending then return nil, "not_found" end
	local out = { id = t.id, kind = t.kind, type = t.type, owner = t.owner, x = t.x, y = t.y, z = t.z, born = t.born, busy = t.lock ~= nil or t.step ~= nil }
	if t.kind == "station" then
		out.batch, out.ready = t.batch, finished(t)
	else
		for name, value in plantNow(t) do out[name] = value end
	end
	return out
end)

-- call("leonidamp_greenhouse", "objects", {x=, y=, z=}, 30) -> the numbers of those around, nearest first, 200 at most
provide("objects", function(pos, radius)
	if type(pos) ~= "table" or type(pos.x) ~= "number" or type(pos.y) ~= "number" or type(pos.z) ~= "number"
		or type(radius) ~= "number" or not (radius > 0 and radius <= 1000) then return nil, "invalid_place" end
	local ids = {}
	for i, found in around(grid(), pos, radius) do
		if i > 200 then break end
		ids[i] = found.t.id
	end
	return ids
end)

Store.start(look)
