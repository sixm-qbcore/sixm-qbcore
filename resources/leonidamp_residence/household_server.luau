-- Server. How clean a home is, and the cleaner. Of "homes interior".
--
-- A lived-in home gets a little less clean each day. That is no more than a number, but furniture from a home that nobody
-- cleans sells for less (Homes.dust, which interior_server.luau asks).
--
-- A cleaner comes once, every day at an hour, or once a week. The visit is a time in our table, so a restart in the middle of
-- one goes on where it was, and one that was due while the server was off is made once when it is back. It is paid when it is
-- over, once, by its own number: sent away before, it costs nothing and nothing is clean. Who can't pay owes that one visit,
-- and nobody comes again until it is paid. Nobody opens a door for it: the cleaner is only drawn inside, by the game of
-- whoever is near.

Config.household = {
	dirt = 6, -- how much less clean a home is each day, of 100. 0: homes stay clean
	-- Below `from` the furniture sells for less, down to `share` of the usual in a home of 0.
	dust = { from = 50, share = 0.7 },
	-- What one visit costs. 0: free of charge.
	fees = { once = 150, daily = 90, weekly = 120 },
	soon = 60, -- seconds until the cleaner is there who was called once
	minutes = 4, -- how long a visit lasts
	tips = { 10, 50, 100 }, -- what one can give, once a visit. {}: no tips
	-- The person, one of the game's own, as leonidamp_core/config/peds.luau has them: s_m_x_yh_yhotelstaffhousekeeper_00.
	-- What he does is in household_client.luau.
	model = "12989d28f74c1339",
	-- The game's own residents out of homes somebody has, and its street cars off the garage exit. Only while somebody is
	-- near, and only what a player's own game made: players, their cars and what scripts made stay.
	residents = true,
	cars = true,
}

local SET = Config.household
local CHANNEL = Homes.CHANNEL .. "house:"
local TABLE = "leonidamp_residence_household"
local DAY = 86400
local LASTS = math.max(20, math.floor(SET.minutes * 60))
local PLANS = { none = true, daily = true, weekly = true }

local started = false
local kept = {} -- home id -> {tenure, cleaned, plan, hour, day, due, extra, start, kind, tipped, debt}; times in unix seconds, 0: none
local working = {} -- home id -> true
local unsure = {} -- key of a payment -> function(done)
local FIELDS = { "cleaned", "plan", "hour", "day", "due", "extra", "start", "kind", "tipped", "debt" }

---------------------------------------------------------------------------
-- The table
---------------------------------------------------------------------------

local function write(list): boolean
	local ok, problem = LM.events.await(function(done) db.transaction(list, done) end)
	if ok ~= true then print("household: " .. tostring(problem)) end
	return ok == true
end
local function read(sql: string, values: any?)
	local rows, problem = LM.events.await(function(done) db.all(sql, values or {}, done) end)
	if not rows then print("household: " .. tostring(problem)) end
	return rows
end
-- The whole line of a home, only for when there is none yet, or one of whoever lived there before.
local function making(id: number, r)
	local names, marks, sets, values = { "home", "tenure" }, { "?", "?" }, { "tenure = excluded.tenure" }, { id, r.tenure }
	for _, field in FIELDS do
		table.insert(names, field)
		table.insert(marks, "?")
		table.insert(sets, `{field} = excluded.{field}`)
		table.insert(values, r[field])
	end
	return { query = `INSERT INTO {TABLE}({table.concat(names, ", ")}) VALUES({table.concat(marks, ", ")}) `
		.. `ON CONFLICT(home) DO UPDATE SET {table.concat(sets, ", ")} WHERE {TABLE}.tenure < excluded.tenure`, values = values }
end
-- Only the fields that change, so that a payment which is settled late never writes an old plan over a newer one.
-- when: what the line must still say, or nothing changes.
local function changing(id: number, r, more, when: any?)
	local sets, wheres, values = {}, { "home = ?", "tenure = ?" }, {}
	for _, field in FIELDS do
		if more[field] ~= nil then
			table.insert(sets, `{field} = ?`)
			table.insert(values, more[field])
		end
	end
	table.insert(values, id)
	table.insert(values, r.tenure)
	for field, value in when or {} do
		table.insert(wheres, `{field} = ?`)
		table.insert(values, value)
	end
	return { query = `UPDATE {TABLE} SET {table.concat(sets, ", ")} WHERE {table.concat(wheres, " AND ")}`, values = values }
end
local function lineOf(row)
	return { tenure = tonumber(row.tenure), cleaned = tonumber(row.cleaned), plan = if PLANS[row.plan] then row.plan else "none", hour = tonumber(row.hour),
		day = tonumber(row.day), due = tonumber(row.due), extra = tonumber(row.extra), start = tonumber(row.start), kind = row.kind,
		tipped = tonumber(row.tipped), debt = tonumber(row.debt) }
end
-- Waits. What changes nobody's money: the table first, then the memory.
local function set(id: number, r, more): boolean
	if not write({ making(id, r), changing(id, r, more) }) then return false end
	for k, v in more do r[k] = v end
	return true
end

local function lived(home): boolean return home ~= nil and home.owner ~= nil end
-- The line of a home somebody lives in. It begins clean with them.
local function lineFor(home)
	local r = kept[home.id]
	if not r or r.tenure ~= home.tenure then
		r = { tenure = home.tenure, cleaned = os.time(), plan = "none", hour = 12, day = 2, due = 0, extra = 0, start = 0, kind = "once", tipped = 0, debt = 0 }
		kept[home.id] = r
	end
	return r
end

---------------------------------------------------------------------------
-- Clean, and when
---------------------------------------------------------------------------

local function clean(r): number
	return math.clamp(100 - math.floor(math.max(0, os.time() - r.cleaned) / DAY * SET.dirt), 0, 100)
end
-- What furniture sells for because of the dust: 1, or less.
function Homes.dust(home): number
	local r = kept[home.id]
	if not started or not r or r.tenure ~= home.tenure or not lived(home) or SET.dust.from <= 0 then return 1 end
	return SET.dust.share + (1 - SET.dust.share) * math.min(1, clean(r) / SET.dust.from)
end
function Homes.clean(home): number?
	local r = kept[home.id]
	return if started and lived(home) then (if r and r.tenure == home.tenure then clean(r) else 100) else nil
end

-- Seconds between the clock of this machine and UTC at that moment, summer time included.
local function ahead(at: number): number return os.time(os.date("*t", at)) - os.time(os.date("!*t", at)) end
-- The next time it is `hour` here (and that day of the week, 1 is Sunday), later than now.
local function nextAt(plan: string, hour: number, day: number): number
	local t = os.time()
	local here = t + ahead(t)
	local at = here - here % DAY + hour * 3600
	if plan == "weekly" then
		-- 1 January 1970 was a Thursday, day 5.
		at += (day - ((at // DAY + 4) % 7 + 1)) % 7 * DAY
	end
	while at - ahead(at - ahead(t)) <= t do at += if plan == "weekly" then 7 * DAY else DAY end
	return at - ahead(at - ahead(t))
end

---------------------------------------------------------------------------
-- Visits
---------------------------------------------------------------------------

local function told(citizenid: string, key: string, fields, kind: string)
	if type(Homes.tell) == "function" then return Homes.tell(citizenid, key, fields, kind) end
	local p = LM.players.getPlayerByCitizenId(citizenid)
	if p then LM.ui.notify(p, Homes.say(key, fields), kind) end
end
local function nameOf(home): string return if (home.label or "") ~= "" then home.label else home.name end

-- For the games near: {since, lasts, spots} of a visit, or false.
local function visitOf(home)
	local r = kept[home.id]
	if not r or r.start == 0 or r.tenure ~= home.tenure or not home.inside then return false end
	local spots = if Homes.floorSpots then Homes.floorSpots(home) else {}
	if #spots == 0 then
		for _, what in { "storage", "wardrobe", "wake" } do
			local at = home.places[what]
			if at then table.insert(spots, { x = at.x, y = at.y, z = at.z - 0.92, h = 0 }) end
		end
	end
	if #spots == 0 then
		local x, y = 0, 0
		for _, c in home.inside.corners do x, y = x + c.x / #home.inside.corners, y + c.y / #home.inside.corners end
		if Homes.isInside(home.inside, { x = x, y = y, z = home.inside.bottom + 0.1 }) then
			-- The floor is somewhere above the bottom of the outline: the height of the main door says where.
			table.insert(spots, { x = x, y = y, z = math.max(home.inside.bottom, home.doors[1].z - 0.92), h = 0 })
		end
	end
	return { since = os.time() - r.start, lasts = LASTS, spots = spots, model = SET.model }
end
local function sayVisit(home)
	local visit = visitOf(home)
	for _, source in Homes.near(home) do LM.network.send(source, CHANNEL .. "visit", home.id, visit) end
end

local function begin(home, r, kind: string)
	local more = { start = os.time(), kind = kind, tipped = 0 }
	if kind == "once" then more.extra = 0 else more.due = nextAt(r.plan, r.hour, r.day) end
	if not set(home.id, r, more) then return end
	sayVisit(home)
	told(home.owner, "house_came", { home = nameOf(home) }, "info")
end

-- Waits. The visit is over: the money and the clean home, both or neither.
local function finish(home, r)
	local id, fee = home.id, SET.fees[r.kind] or 0
	-- The table knows it better than we do after a crash: a payment that was open then may have ended this visit already.
	local row = read(`SELECT * FROM {TABLE} WHERE home = ? AND tenure = ?`, { id, r.tenure })
	if not row then return end
	if not row[1] then
		if not write({ making(id, r) }) then return end -- the payment changes a line, so there has to be one
	elseif tonumber(row[1].start) == 0 then
		for k, v in lineOf(row[1]) do r[k] = v end
		return sayVisit(home)
	end
	local start = r.start
	local over = { start = 0, cleaned = os.time(), tipped = 0 }
	local function done(ok: boolean)
		if kept[id] ~= r or r.start ~= start then return end
		if ok then
			for k, v in over do r[k] = v end
			sayVisit(home)
			told(home.owner, "house_done", { home = nameOf(home), price = LM.currency(fee) }, "success")
		end
	end
	if fee <= 0 then return done(set(id, r, over)) end
	local key = `house:{id}:{start}`
	unsure[key] = done
	local p = LM.players.getPlayerByCitizenId(home.owner) or { citizenid = home.owner }
	local ok, why = Homes.pay(p, id, fee, key, { changing(id, r, over, { start = start }) })
	if ok then
		if unsure[key] then
			unsure[key] = nil
			done(true)
		end
		return
	end
	if why == "unsure" then return end -- the hook "settled" says which
	unsure[key] = nil
	if why ~= "not_enough_money" and why ~= "not_found" then return end -- again at the next look
	-- The work is done but not paid: one debt for one visit, and nobody comes until it is paid.
	over.debt = r.debt + fee
	if set(id, r, over) then
		sayVisit(home)
		told(home.owner, "house_owed", { home = nameOf(home), price = LM.currency(fee) }, "warning")
	end
end
Homes.hook("settled", function(key, ok)
	if type(key) ~= "string" or key:sub(1, 6) ~= "house:" then return end
	local done = unsure[key]
	unsure[key] = nil
	if done then return done(ok == true) end
	local id = tonumber(key:match("^house:(%d+):"))
	local r = id and kept[id]
	if not started or not r then return end
	-- Of before a restart: what the table says now.
	local rows = read(`SELECT * FROM {TABLE} WHERE home = ? AND tenure = ?`, { id, r.tenure })
	if rows and rows[1] and kept[id] == r then
		for k, v in lineOf(rows[1]) do r[k] = v end
		local home = Homes.get(id)
		if home then sayVisit(home) end
	end
end)

local function look()
	if not started then return end
	local t = os.time()
	for id, r in kept do
		local home = Homes.get(id)
		if working[id] or not home or home.tenure ~= r.tenure or not lived(home) or not home.inside then continue end
		local kind = if r.start > 0 then nil elseif r.debt > 0 then nil elseif r.extra > 0 and t >= r.extra then "once" elseif r.plan ~= "none" and r.due > 0 and t >= r.due then r.plan else nil
		local over = r.start > 0 and t >= r.start + LASTS and not unsure[`house:{id}:{r.start}`]
		if not kind and not over then continue end
		working[id] = true
		LM.events.thread(function()
			local ok, problem = pcall(if over then finish else begin, home, r, kind)
			working[id] = nil
			if not ok then error(problem, 0) end
		end)
	end
end
LM.lifecycle.every(1000, look)

---------------------------------------------------------------------------
-- What a player's game may ask
---------------------------------------------------------------------------

local function view(p, home)
	local r = lineFor(home)
	local t = os.time()
	local here = os.date("*t", t)
	local visit = if r.start > 0 then math.max(0, r.start + LASTS - t) else -1
	if not Homes.can(p, home, "own") then
		-- A guest: how it looks, and what a tip needs. When nobody is home and what is owed is the owner's business.
		return { clean = clean(r), dust = math.floor(Homes.dust(home) * 100 + 0.5), visit = visit, tipped = r.tipped == 1, tips = SET.tips, own = false }
	end
	return {
		clean = clean(r), dust = math.floor(Homes.dust(home) * 100 + 0.5), plan = r.plan, hour = r.hour, day = r.day, debt = r.debt,
		next = if r.debt > 0 then -1 elseif r.extra > 0 then math.max(0, r.extra - t) elseif r.plan ~= "none" then math.max(0, r.due - t) else -1,
		visit = visit, tipped = r.tipped == 1, once = r.extra > 0,
		fees = SET.fees, tips = SET.tips, own = true, clock = here.hour * 60 + here.min,
	}
end

local function whole(n: any, least: number, most: number): boolean return type(n) == "number" and n % 1 == 0 and n >= least and n <= most end

-- Each waits, and answers true, or nil and why. All but the tip are for whoever pays: the owner or tenant.
local ACTS = {}
function ACTS.once(p, home, r)
	if r.start > 0 or r.extra > 0 then return nil, "house_coming" end
	if not home.inside then return nil, "deco_area" end
	if p:getMoney(Config.account) < SET.fees.once then return nil, "not_enough_money" end
	return set(home.id, r, { extra = os.time() + SET.soon }) or nil, "failed"
end
function ACTS.plan(_, home, r, value)
	if type(value) ~= "table" or not PLANS[value.plan] or not whole(value.hour, 0, 23) or not whole(value.day, 1, 7) then return nil, "house_plan" end
	if not home.inside then return nil, "deco_area" end
	return set(home.id, r, { plan = value.plan, hour = value.hour, day = value.day,
		due = if value.plan == "none" then 0 else nextAt(value.plan, value.hour, value.day) }) or nil, "failed"
end
-- Home before the work is done: nothing is clean, nothing is paid. A plan goes on with its next day.
function ACTS.away(_, home, r)
	if r.start == 0 and r.extra == 0 then return nil, "house_nobody" end
	if unsure[`house:{home.id}:{r.start}`] then return nil, "busy" end
	if r.start > 0 and os.time() >= r.start + LASTS then return nil, "busy" end -- done already, and about to be paid
	if not set(home.id, r, { start = 0, extra = 0, tipped = 0 }) then return nil, "failed" end
	sayVisit(home)
	return true
end
function ACTS.debt(p, home, r, expected)
	if r.debt <= 0 then return nil, "house_no_debt" end
	if expected ~= r.debt then return nil, "price_changed" end
	local owed, key = r.debt, `house:{home.id}:debt{os.time()}`
	if not write({ making(home.id, r) }) then return nil, "failed" end
	unsure[key] = function(ok)
		if not ok or kept[home.id] ~= r then return end
		r.debt = 0
		-- The day that passed meanwhile is not made up for. By the plan as it is now, which may be another one.
		set(home.id, r, { due = if r.plan == "none" then 0 else nextAt(r.plan, r.hour, r.day) })
	end
	local ok, why = Homes.pay(p, home.id, owed, key, { changing(home.id, r, { debt = 0 }, { debt = owed }) })
	if why ~= "unsure" and unsure[key] then
		local done = unsure[key]
		unsure[key] = nil
		done(ok == true)
	end
	return ok, why
end
function ACTS.tip(p, home, r, amount)
	if not table.find(SET.tips, amount) then return nil, "house_tip" end
	if r.start == 0 then return nil, "house_nobody" end
	if r.tipped == 1 then return nil, "house_tipped" end
	if not write({ making(home.id, r) }) then return nil, "failed" end
	local start = r.start
	local key = `house:{home.id}:tip{start}`
	unsure[key] = function(ok) if ok and kept[home.id] == r and r.start == start then r.tipped = 1 end end
	local ok, why = Homes.pay(p, home.id, amount, key, { changing(home.id, r, { tipped = 1 }, { start = start }) })
	if why ~= "unsure" and unsure[key] then
		unsure[key](ok == true)
		unsure[key] = nil
	end
	return ok, why
end

local function allowed(p, id: any, act: string?)
	if not started or not Homes.ready() then return nil, "not_ready" end
	local home = type(id) == "number" and Homes.get(id)
	if not home or not lived(home) then return nil, "deco_home" end
	if not p.source or not Homes.can(p, home, if act == nil or act == "tip" then "enter" else "own") then return nil, "house_right" end
	if act and not Homes.able(p) then return nil, "deco_unable" end
	if act == "tip" then
		local here = Homes.current(p.source)
		if not here or here.id ~= id then return nil, "deco_inside" end
	end
	return home
end
LM.events.registerCallback("house_get", function(p, id)
	local home, why = allowed(p, id)
	if not home then return nil, why end
	return view(p, home)
end)
LM.events.registerCallback("house_do", function(p, id, act, value)
	if type(act) ~= "string" or not ACTS[act] then return nil, "failed" end
	local home, why = allowed(p, id, act)
	if not home then return nil, why end
	if working[id] then return nil, "busy" end
	working[id] = true
	local r = lineFor(home)
	local called, ok, problem = pcall(ACTS[act], p, home, r, value)
	working[id] = nil
	if not called then error(ok, 0) end
	if not ok then return nil, problem or "failed" end
	home, why = allowed(p, id)
	if not home then return nil, why end
	return view(p, home)
end)

---------------------------------------------------------------------------
-- Who hears, and when a home changes hands
---------------------------------------------------------------------------

-- Where the game's own cars don't belong. Holders of a garage key know the place, but the cars are in everybody's game.
local function sayExit(source: number, home)
	local at = SET.cars and lived(home) and home.places.garage
	LM.network.send(source, CHANNEL .. "exit", home.id, if at then { x = at.x, y = at.y, z = at.z } else false)
end
-- Never changes while the resource runs: once for each time a game asks, not with every home that comes near.
LM.network.listen(Homes.CHANNEL .. "hello", function(source) LM.network.send(source, CHANNEL .. "settings", SET.residents == true) end)
Homes.hook("near", function(p, home)
	if not p or not p.source then return end
	sayExit(p.source, home)
	if visitOf(home) then LM.network.send(p.source, CHANNEL .. "visit", home.id, visitOf(home)) end
end)
local function sayAll(home)
	for _, source in Homes.near(home) do sayExit(source, home) end
	sayVisit(home)
end
Homes.hook("edited", sayAll)
Homes.hook("taken", function(home)
	if not started then return end
	local r = lineFor(home)
	write({ making(home.id, r) })
	sayAll(home)
end)
local function empty(id: number, tenure: number)
	if kept[id] and kept[id].tenure <= tenure then kept[id] = nil end
	write({ { query = `DELETE FROM {TABLE} WHERE home = ? AND tenure <= ?`, values = { id, tenure } } })
	local home = Homes.get(id)
	if home then sayAll(home) end
end
Homes.hook("released", empty)
Homes.hook("removed", function(id) empty(id, 2 ^ 52) end)

Homes.hook("ready", function()
	if started then return end
	if not write({ [[CREATE TABLE IF NOT EXISTS leonidamp_residence_household(home BIGINT PRIMARY KEY, tenure BIGINT NOT NULL, cleaned BIGINT NOT NULL,
		plan TEXT NOT NULL, hour BIGINT NOT NULL, day BIGINT NOT NULL, due BIGINT NOT NULL, extra BIGINT NOT NULL, start BIGINT NOT NULL, kind TEXT NOT NULL,
		tipped BIGINT NOT NULL, debt BIGINT NOT NULL)]] }) then return print("No cleaner until a restart: the table can't be made.") end
	-- One line a home, 500 at most: in one answer, but in two when somebody made more homes than that by hand.
	local rows, last = {}, -1
	repeat
		local part = read(`SELECT * FROM {TABLE} WHERE home > ? ORDER BY home LIMIT 400`, { last })
		if not part then rows = nil break end
		table.move(part, 1, #part, #rows + 1, rows)
		last = if part[1] then tonumber(part[#part].home) else last
	until #part < 400
	if not rows then return print("No cleaner until a restart: the table can't be read.") end
	for _, row in rows do
		local id = tonumber(row.home)
		local home = Homes.get(id)
		if home and home.tenure == tonumber(row.tenure) and lived(home) then kept[id] = lineOf(row) end
	end
	-- Homes from before there was a household begin clean now.
	for _, home in Homes.all() do
		if lived(home) and not kept[home.id] then write({ making(home.id, lineFor(home)) }) end
	end
	started = true
end)
