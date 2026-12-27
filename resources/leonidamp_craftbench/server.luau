-- Benches and the people at them. A player's game only says which button was pressed. Where they stand, what they have and
-- how long a piece takes is looked at here. Nothing is taken before a piece is finished: then the materials go and the
-- product comes in one exchange of the core, so stopping, leaving or a crash costs nothing.

local CHANNEL = "leonidamp_craftbench:"
local say = Text.say
Config.text.en.noRight = Config.text.en.noRight or "{why}" -- a text.luau from before
local ready = {} -- player number -> true: their game has the page
local sessions = {} -- citizen id, with "/hands" for what is made without a bench -> {p, bench, recipes, queue, open, ...}
local places = {} -- place id -> place, as the core has them
local serial = 0

---------------------------------------------------------------------------
-- Who may work where
---------------------------------------------------------------------------

local function where(p)
	local at = p.source and player(p.source)
	return at and at.pos and at.zone == 0 and at or nil
end

-- On their feet, not in handcuffs or rope, not in jail.
local function able(p): boolean
	local at = where(p)
	return at ~= nil and type(at.car) ~= "table" and not p.metadata.isDead and not p.metadata.cuffed and not p.metadata.leonidamp_jail
end

local function member(p, bench): boolean
	if bench.job and p.job.name ~= bench.job then return false end
	if bench.gang and p.gang.name ~= bench.gang then return false end
	local kind = Config.benches[bench.kind]
	if kind.jobs then
		local least = kind.jobs[p.job.name]
		if not least or p.job.grade.level < least then return false end
	end
	return not kind.duty or p.job.onDuty == true
end

-- A bench of the map has a number; one that another resource opened has none or a name.
local function on_map(bench): boolean return type(bench.id) == "number" end

-- What keeps this person from working at the bench now: a text and its values, or nil.
local function hindered(p, bench): (string?, any)
	if not p.source or LM.players.getPlayer(p.source) ~= p then return "left" end
	if on_map(bench) and not places[bench.id] then return "left" end
	local at = where(p)
	if bench.kind ~= "hands" and (not at or LeonidaMP.distance(at.pos, bench) > bench.reach + 1) then return "left" end -- the position is a moment old
	if not able(p) then return "unable" end
	if not member(p, bench) then return "notYours" end
	local why = LM.discord.missing(p, bench.requires) or LM.discord.missing(p, Config.benches[bench.kind].requires)
	if why then return "noRight", { why = why } end
	return nil
end

local function bench_of(place)
	return {
		id = place.id, kind = place.data.bench or "workshop", x = place.x, y = place.y, z = place.z,
		job = place.data.job, gang = place.data.gang, requires = place.data.requires, label = place.label,
		reach = math.max(Config.reach, tonumber(place.data.radius) or 0),
	}
end

local function title(bench): string
	if bench.label and bench.label ~= say("place") then return bench.label end
	return Text.entry("benches", bench.kind) or bench.kind
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function send(s, message)
	if s.p.source then LM.network.send(s.p.source, CHANNEL .. "page", message) end
end

local function key_of(p, bench): string
	return if bench.kind == "hands" then p.citizenid .. "/hands" else p.citizenid
end

-- On the page while it is open, else as a notice.
local function tell(s, kind: string, name: string, values)
	local text = say(name, values)
	if s.open then
		serial += 1
		s.told = { text = text, kind = kind, n = serial }
	else
		LM.ui.notify(s.p, text, kind)
	end
end

local function sheet(s)
	local rows, categories, used = {}, {}, {}
	for i, recipe in s.recipes do
		local needs = {}
		for n, line in recipe.needs do needs[n] = { item = line.name, label = Text.item(line.name), need = line.count } end
		local name = recipe.makes or recipe.mends
		local item, tool = LM.sdk.shared.items[name], recipe.tool
		rows[i] = {
			id = recipe.id, category = recipe.category, item = name, label = Recipes.label(recipe), text = item and item.description,
			count = recipe.count, by = recipe.by, seconds = recipe.seconds, needs = needs, limit = recipe.perHour,
			tool = tool and { item = tool.item, label = Text.item(tool.item), wear = tool.wear } or nil,
		}
		used[recipe.category] = true
	end
	for _, id in Config.categories do
		if used[id] then table.insert(categories, { id = id, label = Text.entry("categories", id) or id }) end
	end
	local page = table.clone(Config.text.en.page)
	for key, text in Text.words().page or {} do page[key] = text end
	return { id = s.id, title = title(s.bench), eyebrow = say("place"), words = page, categories = categories, recipes = rows, most = Config.queue }
end

-- For the Crafting tab of the pockets, which the core draws: one table with all of it, as an event of the server's.
local function hand_over(s, news)
	local whole = sheet(s)
	for i, row in whole.recipes do
		for key, value in news.recipes[i] do
			if key == "have" then
				for n, need in row.needs do need.have = value[n] end
			elseif key == "tool" then
				row.tool.left = value
			else
				row[key] = value
			end
		end
	end
	whole.queue, whole.shelf, whole.told, whole.run = news.queue, news.shelf, news.told, news.run
	emit("leonidamp:craftbench:hands", s.p.source, whole)
end

local function state(s, pockets, book)
	local rows, queue, shelf = {}, {}, {}
	for i, recipe in s.recipes do
		local have = {}
		for n, line in recipe.needs do have[n] = pockets.have[line.name] or 0 end
		local left, again = Rules.allowance(recipe, book, os.time())
		local tool = recipe.tool and (pockets.slots[recipe.tool.item] or {})[1]
		rows[i] = {
			have = have, most = Rules.most(recipe, pockets), left = left, again = if left == 0 then math.ceil(again / 60) else nil,
			tool = tool and math.ceil(Rules.left(tool.metadata)) or nil, why = Rules.obstacle(recipe, pockets),
		}
	end
	for i, entry in s.queue do
		queue[i] = { id = entry.id, item = entry.recipe.makes or entry.recipe.mends, label = Recipes.label(entry.recipe), left = entry.left }
	end
	for i, entry in book.shelf do shelf[i] = { item = entry.name, label = Text.item(entry.name), count = entry.count } end
	return { recipes = rows, queue = queue, shelf = shelf, told = s.told }
end

-- Waits. Pockets and book as they are now, or nil.
local function look(s)
	local bag, book = s.p:getInventory(), Book.of(s.p)
	if not bag or not book then return nil end
	return Rules.pockets(bag.items), book
end

-- Sends what has changed; with `whole` everything. Waits for the pockets, so one at a time for each person, and what comes
-- meanwhile is looked at after.
local function refresh(s, whole: boolean?)
	s.whole = s.whole or whole
	if s.looking then
		s.again = true
		return
	end
	s.looking = true
	repeat
		s.again = false
		if s.over or s.menu or not (s.open or #s.queue > 0) then break end
		local pockets, book = look(s)
		if pockets and not s.over then
			local news = state(s, pockets, book)
			local sum = json.encode(news) .. tostring(s.began) .. tostring(s.open)
			if s.whole or sum ~= s.sum then
				s.sum = sum
				if s.began then news.run = { key = s.began, ms = s.ms, left = math.max(0, s.ms - (now() - s.began) * 1000) } end
				if s.open and s.bench.kind == "hands" then
					s.whole = false
					hand_over(s, news)
					continue
				end
				send(s, { sheet = if s.whole then sheet(s) else nil, state = news, folded = not s.open, theme = LM.sdk.shared.config.theme })
				s.whole = false
			end
		end
	until not s.again
	s.looking = false
end

local function finish(s)
	if s.over then return end
	s.over, s.open, s.began = true, false, nil
	table.clear(s.queue)
	local key = key_of(s.p, s.bench)
	if sessions[key] == s then sessions[key] = nil end
	send(s, { close = true, id = s.id })
	if s.bench.kind == "hands" and s.p.source then emit("leonidamp:craftbench:hands", s.p.source, { closed = true }) end
end

---------------------------------------------------------------------------
-- Work
---------------------------------------------------------------------------

-- Everything that waits is dropped, and they are told why.
local function halt(s, kind: string, name: string, values)
	table.clear(s.queue)
	s.began = nil
	tell(s, kind, name, values)
end

-- What keeps the next piece from being made: a text and its values, or nil.
local function stopped_by(s, recipe, pockets, book): (string?, any)
	if not Recipes.usable(recipe, s.bench.kind) then return "gone" end
	local lacks = LM.discord.missing(s.p, recipe.requires)
	if lacks then return "noRight", { why = lacks } end
	if #book.shelf >= Config.shelf then return "shelfFull" end
	local left, again = Rules.allowance(recipe, book, os.time())
	if left == 0 then return "limit", { minutes = math.ceil(again / 60) } end
	local why, values = Rules.obstacle(recipe, pockets)
	return why, values and { item = Text.item(values.item), count = values.count }
end

local function full(reason: string?): boolean
	return reason == "too_heavy" or reason == "no_room"
end

-- Waits. The materials for the product, once. True when the piece is made.
local function make(s, recipe): boolean
	local p = s.p
	local pockets, book = look(s)
	local why, values
	if pockets then why, values = stopped_by(s, recipe, pockets, book) else why = "notReady" end
	if why then
		halt(s, "warning", why, values)
		return false
	end
	if s.over or hindered(p, s.bench) then return false end -- `labour` says why
	local piece, at, kept = Rules.piece(recipe, pockets), os.time(), false
	local give = table.clone(piece.back)
	table.insert(give, piece.product)
	local function late()
		if s.over then return end
		tell(s, "warning", "unsure")
		LM.events.thread(refresh, s)
	end
	local ok, reason = Book.write(p, { take = piece.take, give = give }, function(new) Rules.count(recipe, new, at) end, late)
	if not ok and full(reason) then
		kept = true
		ok, reason = Book.write(p, { take = piece.take, give = piece.back }, function(new)
			Rules.count(recipe, new, at)
			table.insert(new.shelf, piece.product)
		end, late)
	end
	if not ok then
		halt(s, "error", if full(reason) then "pocketsFull" elseif reason == "not_enough_items" then "changed" else "failed")
		return false
	end
	local name, count = piece.product.name, piece.product.count
	emit("leonidamp:craftbench:made", p.source, {
		citizenid = p.citizenid, recipe = recipe.id, item = name, count = count, bench = s.bench.kind, place = s.bench.id,
		mended = recipe.mends ~= nil, kept = kept,
	})
	if kept then
		tell(s, "warning", "kept", { item = Text.item(name) })
	elseif piece.broke then
		tell(s, "warning", "broke", { item = Text.item(piece.broke) })
	else
		tell(s, "success", if recipe.mends then "mended" else "made", { item = Text.item(name), count = count })
	end
	return true
end

-- Waits for one piece. False when they left, or it was taken off the list.
local function labour(s, entry): boolean
	local over = now() + entry.recipe.seconds
	s.began, s.ms = now(), entry.recipe.seconds * 1000
	LM.events.thread(refresh, s)
	while true do
		if s.over or s.queue[1] ~= entry then return false end
		local why, values = hindered(s.p, s.bench)
		if why then
			s.open = false -- a page can't stay without its bench: they read it as a notice
			halt(s, "warning", why, values)
			return false
		end
		if now() >= over then return true end
		LM.events.wait(math.clamp((over - now()) * 1000, 10, 250))
	end
end

local function work(s)
	while s.queue[1] and not s.over do
		local entry = s.queue[1]
		local pockets, book = look(s)
		local why, values
		if pockets then why, values = stopped_by(s, entry.recipe, pockets, book) else why = "notReady" end
		if s.over or s.queue[1] ~= entry then continue end
		if why then
			halt(s, "warning", why, values)
		elseif labour(s, entry) and make(s, entry.recipe) and s.queue[1] == entry then
			entry.left -= 1
			if entry.left <= 0 then table.remove(s.queue, 1) end
		end
		s.began = nil
	end
end

local function begin(s)
	if s.working then return end
	s.working = true
	LM.events.thread(function()
		local ok, problem = pcall(work, s)
		s.working, s.began = false, nil
		if not ok then table.clear(s.queue) end
		if s.open then refresh(s) elseif not s.menu then finish(s) end
		if not ok then error(problem, 0) end
	end)
end

-- People who work at the same bench now, without this one.
local function others(s): number
	local n = 0
	for _, other in sessions do
		if other ~= s and s.bench.id and other.bench.id == s.bench.id and #other.queue > 0 then n += 1 end
	end
	return n
end

---------------------------------------------------------------------------
-- What the page asks for
---------------------------------------------------------------------------

local ACTIONS = {}

function ACTIONS.make(s, id, amount)
	local recipe = Recipes.get(id)
	local count = LM.sdk.int(amount, 1, Config.queue)
	if not recipe or not count or not table.find(s.recipes, recipe) then return end
	local lacks = LM.discord.missing(s.p, recipe.requires)
	if lacks then return tell(s, "warning", "noRight", { why = lacks }) end
	local waiting = 0
	for _, entry in s.queue do waiting += entry.left end
	if waiting + count > Config.queue then return tell(s, "warning", "queueFull", { count = Config.queue }) end
	local other = sessions[if s.bench.kind == "hands" then s.p.citizenid else s.p.citizenid .. "/hands"]
	if other and #other.queue > 0 then return tell(s, "warning", "oneThing") end
	if Config.room > 0 and waiting == 0 and others(s) >= Config.room then return tell(s, "warning", "full") end
	serial += 1
	table.insert(s.queue, { id = serial, recipe = recipe, left = count })
	s.told = nil
	begin(s)
end

-- Takes a line off the list. The piece in hand has cost nothing yet.
function ACTIONS.drop(s, id)
	for i, entry in s.queue do
		if entry.id == id then
			table.remove(s.queue, i)
			return
		end
	end
end

-- The page goes, the work goes on while they stay near.
function ACTIONS.fold(s)
	if #s.queue == 0 then return finish(s) end
	s.open, s.told = false, nil
end

ACTIONS.close = finish

-- Waits. What waited for them comes into their pockets, each piece whole or not at all.
function ACTIONS.take(s)
	local book = Book.of(s.p)
	if not book then return tell(s, "warning", "wait") end
	if #book.shelf == 0 then return tell(s, "info", "nothingWaits") end
	local i, heavy = 1, false
	while book and book.shelf[i] do
		local ok, why = Book.write(s.p, { give = { book.shelf[i] } }, function(new) table.remove(new.shelf, i) end)
		if not ok then
			if why == "busy" then return tell(s, "warning", "wait") end
			if not full(why) and why ~= "unknown_item" then return tell(s, "error", "failed") end
			heavy = heavy or full(why)
			i += 1
		end
		book = Book.of(s.p)
	end
	tell(s, if heavy then "warning" else "success", if heavy then "pocketsFull" else "taken")
end

local function act(s, action: string, a, b): boolean
	local run = ACTIONS[action]
	if not s.open or s.acting or not run then return false end
	local why, values = hindered(s.p, s.bench)
	-- What is finished is theirs, whatever they may still make.
	if why and action ~= "close" and not (why == "noRight" and action == "take") then
		finish(s)
		LM.ui.notify(s.p, say(why, values), "warning")
		return false
	end
	s.acting = true
	LM.events.thread(function()
		local ok, problem = pcall(run, s, a, b)
		s.acting = false
		refresh(s)
		if not ok then error(problem, 0) end
	end)
	return true
end

LM.network.limit(CHANNEL .. "do", 12, 2000)
LM.network.listen(CHANNEL .. "do", function(source, id, action, a, b)
	local p = LM.players.getPlayer(source)
	local s = p and sessions[p.citizenid]
	if s and s.p == p and s.id == id and type(action) == "string" then act(s, action, a, b) end
end)

LM.network.limit(CHANNEL .. "ready", 4, 10000)
LM.network.listen(CHANNEL .. "ready", function(source)
	ready[source] = true
	-- Loaded again in the middle of it: a new copy knows nothing.
	local p = LM.players.getPlayer(source)
	for _, key in if p then { p.citizenid, p.citizenid .. "/hands" } else {} do
		if sessions[key] then LM.events.thread(refresh, sessions[key], true) end
	end
end)
local open -- below

---------------------------------------------------------------------------
-- The places, and the look at them with leonidamp_spotlight
---------------------------------------------------------------------------

local lit = {} -- place id -> what spotlight was told of it

local function spotlight(method: string, ...): boolean
	local ok, done = pcall(call, "leonidamp_spotlight", method, ...)
	return ok and done == true
end

local function light(place): string?
	local mark = table.concat({ place.x, place.y, place.z, tostring(place.label), tostring(place.data.bench), tostring(place.data.radius) }, "|")
	if lit[place.id] == mark then return mark end
	local bench = bench_of(place)
	local name = title(bench)
	local cut = utf8.len(name) and utf8.offset(name, 41)
	local done = spotlight("add", {
		id = "bench:" .. place.id, kind = "zone", at = { x = place.x, y = place.y, z = place.z }, radius = 1.2,
		distance = math.clamp(bench.reach, 0.5, 10), title = if cut then name:sub(1, cut - 1) else name, bucket = 0,
		options = { { id = "open", label = say("prompt"), icon = "toolbox" } },
		handler = function(source)
			local p, now_ = LM.players.getPlayer(source), places[place.id]
			if p and now_ then LM.events.thread(open, p, bench_of(now_)) end
		end,
	})
	return if done then mark else nil
end

-- `anew`: spotlight knows of none of them.
local function survey(anew: boolean?)
	local list = LM.core.getPlaces("craftbench")
	if type(list) ~= "table" then return end
	places = {}
	if anew then table.clear(lit) end
	for _, place in list do
		places[place.id] = place
		lit[place.id] = light(place)
	end
	for id in table.clone(lit) do
		if not places[id] then
			lit[id] = nil
			spotlight("remove", "bench:" .. id)
		end
	end
end

LM.lifecycle.listen("leonidamp:placesChanged", function() survey() end)
LM.lifecycle.listen("leonidamp:spotlight:ready", function() survey(true) end)
LM.lifecycle.listen("other_resource_stopping", function(name) Recipes.dropOwner(name) end)
LM.lifecycle.listen("resource_started", function()
	survey(true)
	emit("leonidamp:craftbench:ready") -- other resources add their recipes now
end)

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------

local function page_word(key: string, values): string
	return LM.lib.format((Text.words().page or {})[key] or Config.text.en.page[key], values or {})
end

-- Waits. The core's bar for each piece, beside the clock of `labour`, which decides. Whoever ends the bar ends the work.
local function bars(s)
	while #s.queue > 0 and not s.over do
		local key, entry = s.began, s.queue[1]
		if key then
			local left = math.max(100, s.ms - (now() - key) * 1000)
			local done = LM.ui.progress(s.p, { label = Recipes.label(entry.recipe), ms = left, stop = function() return s.over or s.began ~= key end })
			if not done and s.began == key and (now() - key) * 1000 < s.ms - 100 then table.clear(s.queue) end
			while s.began == key and #s.queue > 0 and not s.over do LM.events.wait(50) end
		else
			LM.events.wait(50)
		end
	end
	while s.working do LM.events.wait(50) end
end

-- Waits. The same bench with the core's menu, for a game that can't show pages.
local function by_menu(s)
	while not s.over and not hindered(s.p, s.bench) do
		local pockets, book = look(s)
		if not pockets then break end
		local all, rows = state(s, pockets, book), {}
		if #all.shelf > 0 then
			table.insert(rows, { value = "take", icon = "bag", label = page_word("take"), description = page_word("shelf"), right = tostring(#all.shelf) })
		end
		for i, recipe in s.recipes do
			local needs, now_ = {}, all.recipes[i]
			for n, line in recipe.needs do needs[n] = `{line.count} x {Text.item(line.name)}` end
			local most = if now_.why then 0 else math.min(now_.most, now_.left or math.huge, Config.queue)
			table.insert(rows, { value = i, most = most, label = Recipes.label(recipe), description = table.concat(needs, ", "), disabled = most < 1,
				right = if most > 0 then page_word("ready", { count = most }) elseif now_.left == 0 then page_word("spent") else page_word("lack") })
		end
		local at = where(s.p)
		local choice, row = LM.ui.menu(s.p, { title = title(s.bench), subtitle = say("place"), items = rows, near = at and s.bench or nil, reach = s.bench.reach + 1 })
		if not choice or s.over then break end
		if choice == "take" then
			ACTIONS.take(s)
			continue
		end
		local count = 1
		if row.most > 1 then
			local form = LM.ui.input(s.p, { title = row.label, fields = { { name = "count", label = page_word("amount"), type = "number", min = 1, max = row.most, default = 1, required = true } } })
			if not form then continue end
			count = form.count
		end
		if s.over or hindered(s.p, s.bench) then break end
		ACTIONS.make(s, s.recipes[choice].id, count)
		bars(s)
	end
	finish(s)
end

-- Waits. The player is told when it can't be.
function open(p, bench)
	local function refuse(name: string, values) LM.ui.notify(p, say(name, values), "warning") end
	if not Config.benches[bench.kind] or bench.kind == "hands" then
		print(`the bench "{bench.label or bench.kind}": config.luau has no kind "{bench.kind}"`)
		return refuse("closed")
	end
	if on_map(bench) and not places[bench.id] then survey() end
	local why, values = hindered(p, bench)
	if why then
		refuse(if why == "left" then "tooFar" else why, values)
		local book = why == "noRight" and Book.of(p)
		if book and #book.shelf > 0 then ACTIONS.take({ p = p }) end -- only that: no page, no work
		return
	end
	local s = sessions[p.citizenid]
	if s and s.p == p and not s.menu and s.bench.id == bench.id and s.bench.kind == bench.kind and LeonidaMP.distance(s.bench, bench) < 0.5 then
		s.open, s.told = true, nil
		return refresh(s, true)
	end
	if s then finish(s) end
	local recipes = Recipes.at(bench.kind)
	if #recipes == 0 then return refuse("closed") end
	if not Book.of(p) then return refuse("notReady") end
	if sessions[p.citizenid] or hindered(p, bench) then return end -- it was a wait
	serial += 1
	s = { id = serial, p = p, bench = bench, recipes = recipes, queue = {}, open = ready[p.source] == true, menu = not ready[p.source] }
	sessions[p.citizenid] = s
	if s.menu then by_menu(s) else refresh(s, true) end
end

-- Their browser is gone.
LM.network.limit(CHANNEL .. "nopage", 4, 10000)
LM.network.listen(CHANNEL .. "nopage", function(source)
	ready[source] = nil
	local p = LM.players.getPlayer(source)
	local s = p and sessions[p.citizenid]
	if s and not s.menu then
		finish(s)
		LM.events.thread(open, p, s.bench)
	end
end)

local kinds = {}
for kind in Config.benches do if kind ~= "hands" then table.insert(kinds, kind) end end
table.sort(kinds)
LM.registry.registerPlaceType("craftbench", {
	radius = Config.reach, icon = "blip_ambient_toolbox",
	label = function() return say("place") end, prompt = function() return say("prompt") end,
	description = function() return say("placeHelp") end,
	fields = { bench = Config.text.en.field .. table.concat(kinds, ", ") },
}, function(p, place) open(p, bench_of(place)) end, true) -- it asks for `requires` by itself: see `open`

LM.lifecycle.every(1000, function()
	for _, s in table.clone(sessions) do
		if #s.queue == 0 and not s.working and hindered(s.p, s.bench) then finish(s) else LM.events.thread(refresh, s) end
	end
end)

LM.events.on("playerUnloaded", function(p)
	for _, key in { p.citizenid, p.citizenid .. "/hands" } do
		if sessions[key] then finish(sessions[key]) end
	end
end)
LM.lifecycle.listen("player_left", function(p) ready[p.id] = nil end)

---------------------------------------------------------------------------
-- For other resources
---------------------------------------------------------------------------

local function piece_of(spec)
	for _, axis in { "x", "y", "z" } do
		local n = spec[axis]
		if type(n) ~= "number" or n ~= n or math.abs(n) > 1e6 then return nil end
	end
	if type(spec.id) ~= "string" or #spec.id < 1 or #spec.id > 80 then return nil end
	local name = type(spec.title) == "string" and utf8.len(spec.title) and spec.title:match("%S") and #spec.title <= 160 and spec.title or nil
	return { id = spec.id, kind = spec.kind, x = spec.x, y = spec.y, z = spec.z, label = name, reach = Config.reach }
end

-- call("leonidamp_craftbench", "open", source)              the nearest bench, if they stand at it
-- call("leonidamp_craftbench", "open", source, 12)          the bench with this number of /place, if they stand at it
-- call("leonidamp_craftbench", "open", source, "kitchen")   a bench of this kind where they stand: a kitchen at home
-- call("leonidamp_craftbench", "open", source, {kind = "sewing", x =, y =, z =, id = "home:3:12", title = "My table"})
--     a bench that somebody has put up: a piece of furniture. Whoever opens it looks after the right to be there, and says
--     `shut` when that ends or the piece goes
-- True when it is on its way, or nil and why. The player's rights and place are looked at each time.
provide("open", function(source, which)
	local p = type(source) == "number" and LM.players.getPlayer(source)
	local at = p and where(p)
	if not at then return nil, "inactive_character" end
	local bench
	if type(which) == "string" then
		bench = { kind = which, x = at.pos.x, y = at.pos.y, z = at.pos.z, reach = Config.reach }
	elseif type(which) == "table" then
		bench = piece_of(which)
	else
		local place, least = places[which], math.huge
		for _, other in if which == nil then places else {} do
			local d = LeonidaMP.distance(at.pos, other)
			if d < least then place, least = other, d end
		end
		bench = place and bench_of(place)
	end
	if not bench or not Config.benches[bench.kind] or bench.kind == "hands" then return nil, "bad_bench" end
	local why = hindered(p, bench)
	if why then return nil, if why == "left" then "too_far" elseif why == "unable" then "unable" else "not_allowed" end
	LM.events.thread(open, p, bench)
	return true
end)

-- call("leonidamp_craftbench", "shut", id, source?) -> how many were sent away from the bench of that id, or only that person
provide("shut", function(id, source)
	local n = 0
	for _, s in table.clone(sessions) do
		if type(id) == "string" and s.bench.id == id and (source == nil or s.p.source == source) then
			n += 1
			if #s.queue > 0 then LM.ui.notify(s.p, say("left"), "warning") end
			finish(s)
		end
	end
	return n
end)

-- What of a bench's work can stand in a home: {{item, label}}.
provide("homeThings", function()
	local list = {}
	for _, name in Config.atHome do
		if LM.sdk.shared.items[name] then table.insert(list, { item = name, label = Text.item(name) }) end
	end
	return list
end)

-- call("leonidamp_craftbench", "recipes", source) -> what the benches open to this person make. Without a player number:
-- everything. {{id, label, benches, category, makes or mends, count, by, seconds, needs = {{name, count}}, tool, perHour}}
provide("recipes", function(source)
	local p = type(source) == "number" and LM.players.getPlayer(source) or nil
	if source ~= nil and not p then return nil, "inactive_character" end
	local out, seen = {}, {}
	for _, kind in { "hands", table.unpack(kinds) } do
		if not Config.benches[kind] then continue end
		if p and (not member(p, { kind = kind }) or LM.discord.missing(p, Config.benches[kind].requires)) then continue end
		for _, recipe in Recipes.at(kind) do
			if seen[recipe.id] then
				table.insert(seen[recipe.id].benches, kind)
				continue
			end
			local copy = Rules.copy(recipe)
			copy.label, copy.benches = Recipes.label(recipe), { kind }
			seen[recipe.id] = copy
			table.insert(out, copy)
		end
	end
	return out
end)

-- The Crafting tab of the pockets. The core draws it and passes on what is pressed; every answer comes as the server's event
-- `leonidamp:craftbench:hands`(source, all) with all there is to show, at once and whenever something changes. {closed = true}
-- when it is over from this side, as in handcuffs: `handsOpen` again shows it again.
--   handsOpen(source)    the tab is shown: true, or nil and why ("closed": nothing can be made by hand here)
--   handsAct(source, what, a, b)    make (recipe id, pieces), drop (id of a line), take (what waits). True when it was taken up
--   handsClose(source)   the tab or the screen is gone. What is in hand goes on, with this resource's own small bar
provide("handsOpen", function(source)
	local p = type(source) == "number" and LM.players.getPlayer(source)
	local bench = { kind = "hands" }
	if not p then return nil, "inactive_character" end
	if not Config.benches.hands then return nil, "closed" end
	if hindered(p, bench) then return nil, "unable" end
	local key = key_of(p, bench)
	local s = sessions[key]
	if not s or s.p ~= p then
		local recipes = Recipes.at("hands")
		if #recipes == 0 then return nil, "closed" end
		serial += 1
		s = { id = serial, p = p, bench = bench, recipes = recipes, queue = {} }
		sessions[key] = s
	elseif not s.open then
		send(s, { close = true, id = s.id }) -- the small bar: the tab has its own
	end
	s.open, s.told = true, nil
	LM.events.thread(refresh, s, true)
	return true
end)

local function by_hand(source)
	local p = type(source) == "number" and LM.players.getPlayer(source)
	return p and sessions[p.citizenid .. "/hands"] or nil
end
provide("handsAct", function(source, what, a, b)
	local s = by_hand(source)
	return s ~= nil and (what == "make" or what == "drop" or what == "take") and act(s, what, a, b)
end)
provide("handsClose", function(source)
	local s = by_hand(source)
	if not s or not s.open then return false end
	if #s.queue == 0 then
		finish(s)
	else
		s.open, s.told = false, nil
		LM.events.thread(refresh, s, true)
	end
	return true
end)

-- call("leonidamp_craftbench", "addRecipe", spec) -> true and its id here, or nil and why. See README.md.
provide("addRecipe", Recipes.add)
