-- Clock, calendar, notes and reminders: what a character writes down, and what is due. The weather, as the server has it.
-- The scores of the games. Pages are ui/apps/tools.js and ui/apps/games.js.

Phone.table("CREATE TABLE IF NOT EXISTS phone_items(id TEXT PRIMARY KEY, owner TEXT NOT NULL, kind TEXT NOT NULL, data TEXT NOT NULL, at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_items_owner ON phone_items(owner, kind)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_scores(owner TEXT NOT NULL, game TEXT NOT NULL, score BIGINT NOT NULL, at BIGINT NOT NULL, PRIMARY KEY(owner, game))")
Phone.table("CREATE INDEX IF NOT EXISTS phone_scores_game ON phone_scores(game, score)")
Phone.words({
	en = { alarm = "Alarm", ownTime = "{t}, your own time", dueNow = "It’s time.", dueLate = "This was due while you were away.", startsNow = "Starts now.", startsIn = "Starts in {n} min.", startsHours = "Starts in {n} h.", startsDays = "Starts in {n} days.", startsDay = "Starts tomorrow.", today = "Today." },
	fr = { alarm = "Réveil", ownTime = "{t}, à votre heure", dueNow = "C’est l’heure.", dueLate = "C’était prévu pendant votre absence.", startsNow = "Ça commence.", startsIn = "Commence dans {n} min.", startsHours = "Commence dans {n} h.", startsDays = "Commence dans {n} jours.", startsDay = "Commence demain.", today = "Aujourd’hui." },
})

local MOST, BYTES, PAGE = 200, 4096, 22000 -- things of a character, bytes of one, bytes of a page of a list
local DAY = 86400

-- A whole number from min to max, or nil.
local function int(v: any, min: number, max: number): number?
	return if type(v) == "number" and v == v and v % 1 == 0 and v >= min and v <= max then v else nil
end
-- Text that may be left out: "" then. nil: not to be taken.
local function words(v: any, max: number, long: boolean?): string?
	if v == nil or v == "" then return "" end
	if type(v) == "string" and v:match("^%s*$") and #v <= max * 4 then return "" end
	return Phone.clean(v, max, long)
end
local function soon(): number return os.time() + 5 * 366 * DAY end

---------------------------------------------------------------------------
-- What there is. check(d) -> data, at  or  nil, reason. `at` in phone_items: when it is due (0: never); of a note when it was
-- written. Below 0 it is an alarm by the city's clock: minus the time it last rang (-1: never).
---------------------------------------------------------------------------

-- The next time an alarm by the real clock rings. The player's own day: `tz` is their minutes east of Greenwich.
local function nextRing(d, now: number): number
	if not d.on then return 0 end
	if d.city then return -1 end
	local mine = now + d.tz * 60
	local midnight = mine - mine % DAY
	for i = 0, 7 do
		local at = midnight + i * DAY + d.h * 3600 + d.m * 60
		local weekday = (midnight // DAY + i + 4) % 7 -- 0 is Sunday; the first of January 1970 was a Thursday
		if at > mine and (#d.days == 0 or table.find(d.days, weekday)) then return at - d.tz * 60 end
	end
	return 0
end
local EVERY = { day = DAY, week = 7 * DAY }
local function after(due: number, every: string, now: number): number
	local step = EVERY[every]
	return if due > now then due else due + ((now - due) // step + 1) * step
end

local kinds = {}
function kinds.alarm(d)
	local h, m, tz, label = int(d.h, 0, 23), int(d.m, 0, 59), int(d.tz, -840, 840), words(d.label, 40)
	if not h or not m or not tz or not label then return nil, "invalid" end
	local days = {}
	for _, v in if type(d.days) == "table" then d.days else {} do
		if not int(v, 0, 6) or #days >= 7 then return nil, "invalid" end
		if not table.find(days, v) then table.insert(days, v) end
	end
	local city = d.city == true
	if city and #days > 0 then days = { 0, 1, 2, 3, 4, 5, 6 } end -- the city has no weekdays: once, or every day
	local data = { h = h, m = m, tz = tz, label = label, days = days, city = city, on = d.on ~= false }
	return data, nextRing(data, os.time())
end
function kinds.event(d)
	local title, note, start, warn, tint = Phone.clean(d.title, 80), words(d.note, 500, true), int(d.start, 1, soon()), nil, int(d.tint, 0, 7)
	if not title then return nil, "title" end
	if not note or not start or not tint then return nil, "invalid" end
	-- Minutes before the start; below 0 for a whole day: in the morning of that day.
	if d.warn ~= nil then
		warn = int(d.warn, -1440, 10080)
		if not warn then return nil, "invalid" end
	end
	local finish = if d.finish ~= nil then int(d.finish, start, start + 31 * DAY) else nil
	if d.finish ~= nil and not finish then return nil, "end" end
	local at = if warn then start - warn * 60 else 0
	return { title = title, note = note, start = start, finish = finish, all = d.all == true, warn = warn, tint = tint }, if at > os.time() then at else 0
end
function kinds.note(d)
	local title, body, tint = words(d.title, 120), words(d.body, 3000, true), int(d.tint, 0, 7)
	if not title or not body or not tint then return nil, "invalid" end
	local list = {}
	for _, v in if type(d.list) == "table" then d.list else {} do
		if type(v) ~= "table" or #list >= 60 then return nil, "invalid" end
		local text = words(v.t, 160)
		if not text then return nil, "invalid" end
		if text ~= "" then table.insert(list, { t = text, d = v.d == true }) end
	end
	if title == "" and body == "" and #list == 0 then return nil, "empty" end
	return { title = title, body = body, list = list, tint = tint, pin = d.pin == true }, os.time()
end
function kinds.list(d)
	local name, tint = Phone.clean(d.name, 30), int(d.tint, 0, 7)
	if not name or not tint then return nil, "title" end
	return { name = name, tint = tint }, 0
end
function kinds.todo(d)
	local title, note = Phone.clean(d.title, 120), words(d.note, 300, true)
	if not title then return nil, "title" end
	if not note or d.list ~= nil and (type(d.list) ~= "string" or #d.list > 40) then return nil, "invalid" end
	local due = if d.due ~= nil then int(d.due, 1, soon()) else nil
	if d.due ~= nil and not due or d.every ~= nil and (not EVERY[d.every] or not due) then return nil, "invalid" end
	local done = if d.done ~= nil then int(d.done, 1, os.time() + 60) else nil
	return { title = title, note = note, list = d.list, due = due, every = d.every, flag = d.flag == true, done = done }, if due and not done and due > os.time() then due else 0
end

---------------------------------------------------------------------------
-- Reading and writing
---------------------------------------------------------------------------

local function read(row)
	local ok, d = pcall(json.decode, row.data)
	if not ok or type(d) ~= "table" then return nil end
	d.id, d.at = row.id, tonumber(row.at)
	return d
end
-- Waits. All of a kind, or nil when the database didn't answer.
local function mine(p, kind: string)
	local rows = Phone.all("SELECT id,data,at FROM phone_items WHERE owner=? AND kind=? ORDER BY id LIMIT ?", { p.citizenid, kind, MOST })
	if not rows then return nil end
	local all = {}
	for _, row in rows do
		local d = read(row)
		if d then table.insert(all, d) end
	end
	return all
end
-- As much as one message holds; `more`: where the next page starts.
local function paged(all, from: any)
	local list, size = {}, 0
	for i = int(from, 1, MOST + 100) or 1, #all do
		size += #json.encode(all[i]) + 1
		if size > PAGE and #list > 0 then return { items = list, more = i } end
		table.insert(list, all[i])
	end
	return { items = list }
end
local function lister(kind: string, sort)
	return function(p, d)
		local all = mine(p, kind)
		if not all then return nil, "storage" end
		if sort then table.sort(all, sort) end
		return paged(all, d.from)
	end
end
local function known(id: any): boolean return type(id) == "string" and #id <= 40 end

-- Waits. A new thing, or an old one anew. The count is in the statement: two at once don't make 201.
local function save(p, kind: string, d)
	local data, at = kinds[kind](d)
	if not data then return nil, at end
	local text = json.encode(data)
	if #text > BYTES then return nil, "long" end
	local id = d.id
	if id ~= nil then
		if not known(id) then return nil, "invalid" end
		local n = Phone.run("UPDATE phone_items SET data=?,at=? WHERE id=? AND owner=? AND kind=?", { text, at, id, p.citizenid, kind })
		if not n then return nil, "storage" end
		if n == 0 then return nil, "not_found" end
	else
		id = Phone.id()
		local n = Phone.run("INSERT INTO phone_items(id,owner,kind,data,at) SELECT CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS BIGINT) WHERE (SELECT COUNT(*) FROM phone_items WHERE owner=?)<?", { id, p.citizenid, kind, text, at, p.citizenid, MOST })
		if not n then return nil, "storage" end
		if n == 0 then return nil, "full" end
	end
	data.id, data.at = id, at
	return data
end
local function saver(kind: string) return function(p, d) return save(p, kind, d) end end
local function remover(kind: string)
	return function(p, d)
		if not known(d.id) then return nil, "invalid" end
		local n = Phone.run("DELETE FROM phone_items WHERE id=? AND owner=? AND kind=?", { d.id, p.citizenid, kind })
		if not n then return nil, "storage" end
		return true
	end
end
local function one(p, kind: string, id: any)
	if not known(id) then return nil, "invalid" end
	local row, ok = Phone.one("SELECT id,data,at FROM phone_items WHERE id=? AND owner=? AND kind=?", { id, p.citizenid, kind })
	if not row then return nil, if ok then "not_found" else "storage" end
	local d = read(row)
	if not d then return nil, "not_found" end
	return d, row.data
end

---------------------------------------------------------------------------
-- The city's clock and sky
---------------------------------------------------------------------------

local past = {} -- the skies since the server started, the newest first
local function sky()
	local ok, w = pcall(world.get)
	if not ok or type(w) ~= "table" then return nil end
	return { weather = tostring(w.weather or "none"), cycle = w.cycle == true, hour = w.hour, minute = w.minute, ms = tonumber(w.minute_ms) or 0, past = past }
end
local function watch()
	local now = sky()
	if not now or past[1] and past[1].weather == now.weather then return end
	table.insert(past, 1, { weather = now.weather, hour = now.hour, minute = now.minute, at = os.time() })
	past[9] = nil
	if #past > 1 then
		for _, p in LM.players.getPlayers() do Phone.push(p, "weather", "now", now) end
	end
end
Phone.app("weather", { ask = { now = function() return sky() or nil, "missing" end }, state = sky })

---------------------------------------------------------------------------
-- The apps
---------------------------------------------------------------------------

-- The next one of a kind, for the widget: small.
local function upcoming(kind: string, pick)
	return function(p)
		return pick(mine(p, kind) or {}, os.time())
	end
end
Phone.app("clock", {
	ask = {
		list = lister("alarm"),
		save = saver("alarm"),
		delete = remover("alarm"),
		-- Rings again in nine minutes. Only one that has just rung.
		snooze = function(p, d)
			local it, text = one(p, "alarm", d.id)
			if not it then return nil, text end
			local at = os.time() + 540
			if (Phone.run("UPDATE phone_items SET at=? WHERE id=? AND owner=? AND data=?", { at, d.id, p.citizenid, text }) or 0) == 0 then return nil, "storage" end
			return { at = at }
		end,
	},
	state = upcoming("alarm", function(all, now)
		local best
		for _, d in all do
			if (d.at > now or d.at < 0 and d.on) and (not best or d.at > 0 and (best.at < 0 or d.at < best.at)) then best = d end
		end
		return { next = best }
	end),
})

local cityEvents = {} -- id -> entry of another resource, for everybody
Phone.app("calendar", {
	ask = {
		-- What touches a span of time (a month as the page shows it).
		list = function(p, d)
			local from, to = int(d.since, 0, soon() + 366 * DAY), int(d.to, 0, soon() + 366 * DAY)
			if not from or not to then return nil, "invalid" end
			local all = mine(p, "event")
			if not all then return nil, "storage" end
			for _, v in cityEvents do table.insert(all, v) end
			for _, v in Phone.familyDates and Phone.familyDates(p.citizenid) or {} do table.insert(all, v) end -- kept in the account app
			local list = {}
			for _, v in all do
				if v.start < to and (v.finish or v.start) >= from then table.insert(list, v) end
			end
			table.sort(list, function(a, b) return if a.start ~= b.start then a.start < b.start else a.id < b.id end)
			return paged(list, d.from)
		end,
		save = saver("event"),
		delete = remover("event"),
	},
	state = upcoming("event", function(all, now)
		for _, v in cityEvents do table.insert(all, v) end
		local best
		for _, d in all do
			if (d.start >= now or d.all and d.start + DAY > now) and (not best or d.start < best.start) then best = d end
		end
		return { next = best and { id = best.id, title = best.title, start = best.start, all = best.all, tint = best.tint } }
	end),
})

-- What a list shows of a note.
local function brief(d)
	local done = 0
	for _, v in d.list or {} do if v.d then done += 1 end end
	local text = (d.body or ""):gsub("%s+", " ")
	local cut = utf8.offset(text, 121)
	return { id = d.id, at = d.at, title = d.title, text = if cut then text:sub(1, cut - 1) else text, tint = d.tint, pin = d.pin, n = #(d.list or {}), done = done, first = d.list and d.list[1] and d.list[1].t }
end
local function newest(a, b)
	if (a.pin == true) ~= (b.pin == true) then return a.pin == true end
	return if a.at ~= b.at then a.at > b.at else a.id > b.id
end
Phone.app("notes", {
	limit = { list = 0.3 },
	ask = {
		list = function(p, d)
			local all = mine(p, "note")
			if not all then return nil, "storage" end
			local find = if type(d.find) == "string" and #d.find <= 240 and d.find ~= "" then d.find:lower() else nil
			local list = {}
			for _, v in all do
				local hit = not find or (v.title .. "\n" .. v.body):lower():find(find, 1, true) ~= nil
				if not hit then
					for _, line in v.list or {} do hit = hit or line.t:lower():find(find, 1, true) ~= nil end
				end
				if hit then table.insert(list, brief(v)) end
			end
			table.sort(list, newest)
			return paged(list, d.from)
		end,
		get = function(p, d) return one(p, "note", d.id) end,
		save = saver("note"),
		delete = remover("note"),
	},
	state = upcoming("note", function(all)
		table.sort(all, newest)
		return { top = all[1] and brief(all[1]) }
	end),
})

local function open(all, now: number)
	local best, late = nil, 0
	for _, d in all do
		if not d.done then
			if d.due and d.due <= now then late += 1 end
			if not best or d.due and (not best.due or d.due < best.due) then best = d end
		end
	end
	return best, late
end
Phone.app("reminders", {
	ask = {
		list = lister("todo"),
		lists = lister("list"),
		save = saver("todo"),
		delete = remover("todo"),
		saveList = saver("list"),
		-- A list goes with everything on it.
		deleteList = function(p, d)
			if not known(d.id) then return nil, "invalid" end
			local all = mine(p, "todo")
			if not all then return nil, "storage" end
			local ids, marks = { p.citizenid, d.id }, { "?" }
			for _, v in all do
				if v.list == d.id then
					table.insert(ids, v.id)
					table.insert(marks, "?")
				end
			end
			return Phone.run("DELETE FROM phone_items WHERE owner=? AND kind IN ('todo','list') AND id IN (" .. table.concat(marks, ",") .. ")", ids) ~= nil, "storage"
		end,
		-- Done, or not after all. One that comes again goes on to its next time.
		done = function(p, d)
			local it, text = one(p, "todo", d.id)
			if not it then return nil, text end
			local now = os.time()
			it.done = if d.done == true then now else nil
			-- Done before its time counts too: this one is over, and it doesn't ring for it any more.
			if it.done and it.every then it.done, it.due = nil, if it.due > now then it.due + EVERY[it.every] else after(it.due, it.every, now) end
			return save(p, "todo", it)
		end,
		clear = function(p)
			local all = mine(p, "todo")
			if not all then return nil, "storage" end
			local ids, marks = { p.citizenid }, {}
			for _, v in all do
				if v.done then
					table.insert(ids, v.id)
					table.insert(marks, "?")
				end
			end
			return #marks == 0 or Phone.run("DELETE FROM phone_items WHERE owner=? AND kind='todo' AND id IN (" .. table.concat(marks, ",") .. ")", ids) ~= nil, "storage"
		end,
	},
	state = function(p)
		local best, late = open(mine(p, "todo") or {}, os.time())
		return { next = best and { id = best.id, title = best.title, due = best.due } }, late
	end,
})

---------------------------------------------------------------------------
-- What is due: once a minute, for who is here with a phone. The row itself is moved on first, and only who moved it tells:
-- so it is told once, also when the server stops in the middle.
---------------------------------------------------------------------------

local function ring(row, d)
	local at = ("%02d:%02d"):format(d.h, d.m) -- the phone shows the city's time: another one says so
	Phone.push(row.owner, "clock", "ring", { id = row.id, label = d.label, h = d.h, m = d.m, city = d.city, on = d.on })
	Phone.notify(row.owner, { app = "clock", title = if d.label ~= "" then d.label else Phone.say("alarm"), text = if d.city then at else Phone.say("ownTime", { t = at }), params = { ring = row.id }, brief = true })
end
local function startsIn(minutes: number): string
	if minutes < 0 then return Phone.say("today") end
	if minutes == 0 then return Phone.say("startsNow") end
	if minutes < 60 then return Phone.say("startsIn", { n = minutes }) end
	if minutes < 1440 then return Phone.say("startsHours", { n = math.round(minutes / 60) }) end
	return if minutes < 2880 then Phone.say("startsDay") else Phone.say("startsDays", { n = math.round(minutes / 1440) })
end
local function due(row, now: number)
	local d, at = read(row), 0
	if not d then return Phone.run("UPDATE phone_items SET at=0 WHERE id=?", { row.id }) end
	local was = d.at
	d.id, d.at = nil, nil
	if row.kind == "alarm" then
		if #d.days == 0 then d.on = false else at = nextRing(d, now) end
	elseif row.kind == "todo" and d.every then
		at = after(was, d.every, now)
	end
	if (Phone.run("UPDATE phone_items SET data=?,at=? WHERE id=? AND at=?", { json.encode(d), at, row.id, was }) or 0) == 0 then return end
	local late = now - was > 300
	if row.kind == "alarm" then
		if not late then ring(row, d) end -- nobody wants yesterday's alarm
	elseif row.kind == "todo" then
		if not d.done then
			Phone.notify(row.owner, { app = "reminders", title = d.title, text = Phone.say(if late then "dueLate" else "dueNow"), params = { id = row.id } })
			Phone.push(row.owner, "reminders", "due", { id = row.id })
		end
	elseif row.kind == "event" then
		if now < math.max(d.start + 3600, was + 3600) or d.all and now < d.start + DAY then
			Phone.notify(row.owner, { app = "calendar", title = d.title, text = if late then startsIn(math.max(0, (d.start - now) // 60)) else startsIn(d.warn or 0), params = { at = d.start } })
		end
	end
end
-- By the city's clock: it runs faster than ours, so what comes before the next look gets its own wait. One day of the city
-- must be half over before the same one rings again; that covers the seam between two looks.
local waiting = {}
local function cityRing(row, ms: number)
	waiting[row.id] = nil
	local p = LM.players.getPlayerByCitizenId(row.owner)
	if not p or not Phone.can(p) then return end
	local fresh_ = Phone.one("SELECT id,data,at FROM phone_items WHERE id=?", { row.id })
	if not fresh_ or fresh_.data ~= row.data or tonumber(fresh_.at) ~= tonumber(row.at) then return end
	local d = read(row)
	d.id, d.at = nil, nil
	if #d.days == 0 then d.on = false end
	if (Phone.run("UPDATE phone_items SET data=?,at=? WHERE id=? AND at=?", { json.encode(d), if d.on then -os.time() else 0, row.id, row.at }) or 0) > 0 then ring(row, d) end
end
local function look(now: number)
	local who, marks = {}, {}
	for _, p in LM.players.getPlayers() do
		if Phone.can(p) then
			table.insert(who, p.citizenid)
			table.insert(marks, "?")
		end
	end
	local w = sky()
	for i = 1, #who, 60 do
		local some, last = {}, math.min(i + 59, #who)
		table.move(who, i, last, 1, some)
		local places = table.concat(marks, ",", i, last)
		local values = table.clone(some)
		table.insert(values, 1, now)
		for _, row in Phone.all(`SELECT id,owner,kind,data,at FROM phone_items WHERE at>0 AND at<=? AND kind<>'note' AND owner IN ({places}) ORDER BY at LIMIT 400`, values) or {} do due(row, now) end
		if w and w.ms > 0 and type(w.hour) == "number" then
			for _, row in Phone.all(`SELECT id,owner,data,at FROM phone_items WHERE at<0 AND kind='alarm' AND owner IN ({places})`, some) or {} do
				local d = read(row)
				local ms = d and ((d.h * 60 + d.m - w.hour * 60 - w.minute) % 1440) * w.ms
				if ms and ms <= 64000 and not waiting[row.id] and now + tonumber(row.at) > w.ms * 0.72 then
					waiting[row.id] = true
					LM.lifecycle.after(math.max(1, math.floor(ms)), function() LM.events.thread(cityRing, row) end)
				end
			end
		end
	end
end

LM.lifecycle.listen("resource_started", function()
	LM.events.thread(function()
		watch()
		while not Phone.ready do LM.events.wait(500) end
		local last = -1
		while true do
			local now = os.time()
			watch()
			-- On the minute, when things are due.
			if now // 60 ~= last then
				last = now // 60
				local ok, err = pcall(look, now)
				if not ok then print("error: phone tools: " .. tostring(err)) end
			end
			LM.events.wait(math.min(10, 60 - os.time() % 60) * 1000 + 100)
		end
	end)
end)

---------------------------------------------------------------------------
-- Games: the best of each character, and the city's table. A page can say anything, so a score must fit the time played.
---------------------------------------------------------------------------

-- most: more than this can't be. a: points a second at the very best. base: what the first moment may bring.
local GAMES = { serpent = { most = 30000, a = 60, base = 60 }, blocks = { most = 100000, a = 90, base = 60 }, pairs = { most = 12000, a = 150, base = 200 }, merge = { most = 1000000, a = 500, base = 100 } }
local runs = {} -- citizenid:game -> when it began
for game, rule in GAMES do
	Phone.app(game, {
		limit = { start = 0.3, score = 0.5, top = 0.3 },
		ask = {
			start = function(p, d)
				local key = p.citizenid .. ":" .. game
				if not (d.on == true and runs[key]) then runs[key] = os.clock() end
				return true
			end,
			score = function(p, d)
				local key = p.citizenid .. ":" .. game
				local score, began = int(d.score, 1, rule.most), runs[key]
				if not began then return nil, "run" end
				runs[key] = nil
				if not score or score > rule.base + (os.clock() - began) * rule.a then return nil, "run" end
				local n = Phone.run("INSERT INTO phone_scores(owner,game,score,at) VALUES(?,?,?,?) ON CONFLICT(owner,game) DO UPDATE SET score=excluded.score,at=excluded.at WHERE excluded.score>phone_scores.score", { p.citizenid, game, score, os.time() })
				if not n then return nil, "storage" end
				return { best = n > 0 }
			end,
			top = function(p)
				local rows = Phone.all("SELECT owner,score FROM phone_scores WHERE game=? ORDER BY score DESC,at,owner LIMIT 20", { game })
				if not rows then return nil, "storage" end
				Phone.preload(rows, "owner")
				local list = {}
				for _, row in rows do table.insert(list, { number = Phone.number(row.owner), score = tonumber(row.score), me = row.owner == p.citizenid or nil }) end
				local own = Phone.one("SELECT score FROM phone_scores WHERE owner=? AND game=?", { p.citizenid, game })
				local above = own and Phone.one("SELECT COUNT(*) AS n FROM phone_scores WHERE game=? AND score>?", { game, own.score })
				return { list = list, mine = own and tonumber(own.score), rank = above and tonumber(above.n) + 1 }
			end,
		},
	})
end
LM.events.on("playerUnloaded", function(p)
	for game in GAMES do runs[p.citizenid .. ":" .. game] = nil end
end)

---------------------------------------------------------------------------
-- For other resources: an entry in everybody's calendar while that resource runs.
-- call("leonidamp_phone", "cityEvent", {id, title, start = os.time() + 3600, finish?, note?}); removeCityEvent(id)
---------------------------------------------------------------------------

provide("cityEvent", function(def)
	if type(def) ~= "table" or not known(def.id) then return false, "id" end
	local data, why = kinds.event({ title = def.title, note = def.note, start = def.start, finish = def.finish, all = def.all, tint = 0 })
	if not data then return false, why end
	local n = 0
	for id in cityEvents do if id ~= def.id then n += 1 end end
	if n >= 40 then return false, "full" end
	data.id, data.at, data.city = "city:" .. def.id, 0, true
	cityEvents[def.id] = data
	return true
end)
provide("removeCityEvent", function(id)
	local was = cityEvents[id] ~= nil
	cityEvents[id] = nil
	return was
end)
