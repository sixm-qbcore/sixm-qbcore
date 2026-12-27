-- Server. Who owns, rents and has keys, and the money for it. Of "homes".
--
-- Money is the core's and homes are ours, in two databases. So a payment is written down first (leonidamp_residence_journal),
-- with the very statements that will make the home theirs. Then the core takes the money and leaves the payment's number with
-- the character in the same write (the receipt). Only when the core has that on disk are our statements run and the line
-- taken out, together. A line that is still there after a crash is settled by the receipt: with it the statements are run,
-- without it nothing had been taken and the line goes.
--
-- Money that goes to a player is the other way round: the line that says it is owed is written in the same transaction in
-- which the home leaves them, and is paid until the receipt says that it was.
--
-- One payment at a time for each character, so one receipt for each is enough. What is in memory is always read back from
-- our tables after a change: there is one way for it, whether the server went on or came back.

local KEY = "leonidamp_residence" -- of the receipt in the character's metadata
local LIMITS = Homes.LIMITS
local homes = {} -- id -> home
local held = {} -- "home:tenure" -> {home, tenure, citizenid, name, untilAt}: storage waiting for who lost the home
local steps = {} -- number of the payment -> {id, kind, home, citizenid, amount, change, data, state, at, working}
local holding = {} -- id of a home -> what is being done to it: nothing else changes it meanwhile
local lastId, isReady = 0, false
local DAY = 86400

local SCHEMA = {
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_homes(id BIGINT PRIMARY KEY, name TEXT NOT NULL, area TEXT NOT NULL, kind TEXT NOT NULL,
		price BIGINT NOT NULL, rent BIGINT NOT NULL, closed BIGINT NOT NULL, doors TEXT NOT NULL, inside TEXT NOT NULL, places TEXT NOT NULL,
		tenure BIGINT NOT NULL, owner TEXT NOT NULL, owner_name TEXT NOT NULL, worth BIGINT NOT NULL, rented BIGINT NOT NULL,
		rent_due BIGINT NOT NULL, paid_until BIGINT NOT NULL, late_since BIGINT NOT NULL, created_at BIGINT NOT NULL,
		spaces BIGINT NOT NULL DEFAULT 0, slots BIGINT NOT NULL DEFAULT 0, weight BIGINT NOT NULL DEFAULT 0,
		own TEXT NOT NULL DEFAULT '{}', unlocked TEXT NOT NULL DEFAULT '[]')]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_keys(home BIGINT NOT NULL, citizenid TEXT NOT NULL, name TEXT NOT NULL, rights TEXT NOT NULL,
		at BIGINT NOT NULL, until_at BIGINT NOT NULL DEFAULT 0, PRIMARY KEY(home, citizenid))]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_journal(id TEXT PRIMARY KEY, kind TEXT NOT NULL, home BIGINT NOT NULL, citizenid TEXT NOT NULL,
		amount BIGINT NOT NULL, at BIGINT NOT NULL, change TEXT NOT NULL, data TEXT NOT NULL)]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_held(home BIGINT NOT NULL, tenure BIGINT NOT NULL, citizenid TEXT NOT NULL, name TEXT NOT NULL,
		until_at BIGINT NOT NULL, PRIMARY KEY(home, tenure))]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_log(id TEXT PRIMARY KEY, home BIGINT NOT NULL, at BIGINT NOT NULL, actor TEXT NOT NULL,
		action TEXT NOT NULL, detail TEXT NOT NULL)]],
	"CREATE INDEX IF NOT EXISTS leonidamp_residence_log_home ON leonidamp_residence_log(home, at)",
	"CREATE TABLE IF NOT EXISTS leonidamp_residence_people(citizenid TEXT PRIMARY KEY, wake BIGINT NOT NULL, away_at BIGINT NOT NULL)",
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_cars(vehicle BIGINT PRIMARY KEY, home BIGINT NOT NULL, tenure BIGINT NOT NULL,
		citizenid TEXT NOT NULL, target TEXT NOT NULL, fee BIGINT NOT NULL, moving BIGINT NOT NULL)]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_carkeys(vehicle BIGINT NOT NULL, citizenid TEXT NOT NULL, owner TEXT NOT NULL, name TEXT NOT NULL,
		owner_name TEXT NOT NULL, PRIMARY KEY(vehicle, citizenid))]],
	"CREATE TABLE IF NOT EXISTS leonidamp_residence_mail(id TEXT PRIMARY KEY, citizenid TEXT NOT NULL, at BIGINT NOT NULL, note TEXT NOT NULL)",
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_outfits(citizenid TEXT NOT NULL, slot BIGINT NOT NULL, name TEXT NOT NULL, worn TEXT NOT NULL,
		PRIMARY KEY(citizenid, slot))]],
}

---------------------------------------------------------------------------
-- The database
---------------------------------------------------------------------------

-- Waits. Several statements, all or none.
local function write(list): boolean
	local plain, notes = {}, {}
	for i, one in list do
		plain[i] = { query = one.query, values = one.values }
		if one.note then table.insert(notes, one.note) end
	end
	local ok, problem = LM.events.await(function(done) db.transaction(plain, done) end)
	if ok ~= true then print("database: " .. tostring(problem)) end
	if ok ~= true then return false end
	-- For whoever keeps a log of the server: said once it is certain.
	for _, note in notes do emit("leonidamp:residence:log", note.home, note.actor, note.action, note.detail) end
	return true
end
-- Waits. Rows, or nil.
local function read(sql: string, ...)
	local values = { ... }
	local rows, problem = LM.events.await(function(done) db.all(sql, values, done) end)
	if not rows then print("database: " .. tostring(problem)) end
	return rows
end
local function q(sql: string, ...) return { query = sql, values = { ... } } end
Homes.write, Homes.read, Homes.q = write, read, q

-- Waits. A whole table, or nil when any part of it can't be read: never a part as if it were all. The runtime gives 1000 rows
-- and 1 MiB in one answer at most and refuses more, so it is read in pages by its primary key, `keys`, in smaller ones when
-- the rows are large. `where`: a condition without values, or nil.
local PAGE = 500
function Homes.readAll(name: string, keys, where: string?)
	local list, last, size = {}, nil, PAGE
	local order = table.concat(keys, ", ")
	while true do
		local conditions, values = {}, {}
		if where then table.insert(conditions, where) end
		if last then
			-- (a, b) > (x, y), written so that both databases take it
			local ways = {}
			for i, key in keys do
				local parts = {}
				for j = 1, i - 1 do
					table.insert(parts, keys[j] .. " = ?")
					table.insert(values, last[keys[j]])
				end
				table.insert(parts, key .. " > ?")
				table.insert(values, last[key])
				table.insert(ways, "(" .. table.concat(parts, " AND ") .. ")")
			end
			table.insert(conditions, "(" .. table.concat(ways, " OR ") .. ")")
		end
		table.insert(values, size)
		local sql = `SELECT * FROM {name} {if #conditions > 0 then "WHERE " .. table.concat(conditions, " AND ") else ""} ORDER BY {order} LIMIT ?`
		local rows, problem = LM.events.await(function(done) db.all(sql, values, done) end)
		if not rows then
			if size == 1 then
				print("database: " .. tostring(problem))
				return nil
			end
			size = size // 4 + (if size < 4 then 1 else 0)
			continue
		end
		table.move(rows, 1, #rows, #list + 1, list)
		if #rows < size then return list end
		last = rows[#rows]
	end
end

local function decoded(text: any)
	if type(text) ~= "string" then return nil end
	local ok, value = pcall(json.decode, text)
	return if ok and type(value) == "table" then value else nil
end
local function unique(): string
	local token = if type(random) == "table" then random.token(6) else string.format("%x%x", math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
	return `{os.time()}-{token}`
end
local entries = 0
local function logged(actor: string, id: number, action: string, detail: any)
	entries += 1 -- in their order, also within one second
	local text = tostring(detail or ""):sub(1, 400)
	local statement: any = q("INSERT INTO leonidamp_residence_log(id, home, at, actor, action, detail) VALUES(?, ?, ?, ?, ?, ?)",
		string.format("%d-%06d-%s", os.time(), entries % 1000000, unique():sub(-6)), id, os.time(), actor, action, text)
	statement.note = { home = id, actor = actor, action = action, detail = text }
	return statement
end

-- Waits. What happened to a home, for staff to read. `actor`: a citizen id, or "server".
function Homes.log(actor: string, id: number, action: string, detail: any): boolean
	print(`homes: {actor} {action} home {id} {detail or ""}`)
	return write({ logged(actor, id, action, detail) })
end
-- The same for what happens often: not in the server's log.
function Homes.note(actor: string, id: number, action: string, detail: any)
	LM.events.thread(write, { logged(actor, id, action, detail) })
end
-- Waits. What the one who lives there may read of it: `kinds` only, and nothing from before their time.
function Homes.diary(id: number, kinds)
	local rows = read("SELECT at, actor, action, detail FROM leonidamp_residence_log WHERE home = ? ORDER BY id DESC LIMIT 200", id)
	if not rows then return nil, "database" end
	local list = {}
	for _, row in rows do
		if row.action == "bought" or row.action == "rented" or row.action == "sold to" or row.action == "given" or row.action == "inherited" then break end
		if kinds[row.action] and #list < 50 then
			local officer = row.action == "forced" or row.action == "searched"
			table.insert(list, { at = tonumber(row.at), action = row.action, detail = if row.action == "paid rent" then row.detail else "",
				name = if officer or row.action == "paid rent" or row.action == "rent late" then "" else row.detail })
		end
	end
	return list
end
-- Waits. Newest first.
function Homes.history(id: number, limit: number?)
	return read("SELECT at, actor, action, detail FROM leonidamp_residence_log WHERE home = ? ORDER BY at DESC, id DESC LIMIT ?",
		id, math.clamp(math.floor(tonumber(limit) or 50), 1, 200))
end

---------------------------------------------------------------------------
-- Reading homes
---------------------------------------------------------------------------

local function flag(v: any): boolean return tonumber(v) == 1 end
local function from_row(row)
	local doors, inside, places = decoded(row.doors), decoded(row.inside), decoded(row.places)
	if not doors or not doors[1] or not inside or not places then return nil end
	local own = decoded(row.own) or {}
	local base = places
	places = table.clone(places)
	for key, at in if type(own.places) == "table" then own.places else {} do places[key] = at end
	local unlocked = {}
	for _, n in decoded(row.unlocked) or {} do unlocked[n] = true end
	return {
		own = own, base = base, label = if row.owner ~= "" then own.name else nil, unlocked = unlocked,
		spaces = tonumber(row.spaces), slots = tonumber(row.slots), weight = tonumber(row.weight),
		id = tonumber(row.id), name = row.name, area = row.area, kind = row.kind, price = tonumber(row.price), rent = tonumber(row.rent),
		closed = flag(row.closed), doors = doors, inside = if inside.corners then inside else nil, places = places, tenure = tonumber(row.tenure),
		owner = if row.owner ~= "" then row.owner else nil, ownerName = if row.owner ~= "" then row.owner_name else nil,
		worth = tonumber(row.worth), rented = flag(row.rented), rentDue = tonumber(row.rent_due), paidUntil = tonumber(row.paid_until),
		lateSince = tonumber(row.late_since), keys = {},
	}
end
local function add_key(home, row)
	local list, rights = decoded(row.rights) or {}, {}
	for _, right in Homes.RIGHTS do rights[right] = right == "enter" or list[right] == true end
	home.keys[row.citizenid] = { name = row.name, rights = rights, at = tonumber(row.at), untilAt = tonumber(row.until_at) }
end

function Homes.changed(_: number, _what: string?) end -- server.luau tells the games. "near": nothing that is on the map

-- Waits. One home as the tables have it now. False when they can't be read.
local function reload(id: number): boolean
	local rows = read("SELECT * FROM leonidamp_residence_homes WHERE id = ?", id)
	local keys = rows and read("SELECT * FROM leonidamp_residence_keys WHERE home = ?", id)
	if not rows or not keys then return false end
	local home = rows[1] and from_row(rows[1]) or nil
	homes[id] = home
	if home then
		for _, row in keys do add_key(home, row) end
	end
	Homes.changed(id)
	return true
end

function Homes.ready(): boolean return isReady end
function Homes.get(id: any) return if type(id) == "number" then homes[id] else nil end
function Homes.all() return homes end
function Homes.busy(id: number): boolean return holding[id] ~= nil end

function Homes.state(home): string
	if home.owner then return if home.rented then "rented" else "owned" end
	return if home.closed or (home.price <= 0 and home.rent <= 0) then "closed" else "free"
end
function Homes.stash(id: number, tenure: number): string return `residence:{id}:{tenure}` end

local function room_for(citizenid: string, rented: boolean): boolean
	local n = 0
	for _, home in homes do
		if home.owner == citizenid and home.rented == rented then n += 1 end
	end
	return n < (if rented then Config.limits.rent else Config.limits.own)
end

local function tell(citizenid: string, key: string, fields: any, kind: string?)
	local p = LM.players.getPlayerByCitizenId(citizenid)
	if p then return LM.ui.notify(p, Homes.say(key, fields), kind or "info", 8000) end
	-- Kept until they come back. In the language of that day.
	LM.events.thread(function()
		write({ q("INSERT INTO leonidamp_residence_mail(id, citizenid, at, note) VALUES(?, ?, ?, ?)",
			unique(), citizenid, os.time(), json.encode({ key = key, fields = fields or {}, kind = kind or "info" })) })
	end)
end
Homes.tell = tell
-- Waits. What happened while they were away: the last ten things.
function Homes.deliver(p)
	local rows = read("SELECT id, note FROM leonidamp_residence_mail WHERE citizenid = ? ORDER BY at DESC, id DESC LIMIT 50", p.citizenid)
	if not rows or #rows == 0 then return end
	local list = {}
	for i, row in rows do list[i] = q("DELETE FROM leonidamp_residence_mail WHERE id = ?", row.id) end
	if not write(list) or not p.source then return end
	for i = math.min(10, #rows), 1, -1 do
		local note = decoded(rows[i].note)
		if note and Homes.hasText(note.key) then LM.ui.notify(p, Homes.say(note.key, note.fields), note.kind, 12000) end
	end
end
local function source_of(citizenid: string): number
	local p = LM.players.getPlayerByCitizenId(citizenid)
	return p and p.source or 0
end
local function kept_seconds(): number return math.max(1, math.floor(Config.holdDays * DAY)) end
local function kept_days(): number return math.max(1, math.floor(Config.holdDays)) end

---------------------------------------------------------------------------
-- What a change is made of
---------------------------------------------------------------------------

local function s_owner(id: number, citizenid: string, name: string, worth: number)
	return q([[UPDATE leonidamp_residence_homes SET owner = ?, owner_name = ?, worth = ?, rented = 0, rent_due = 0, paid_until = 0, late_since = 0
		WHERE id = ?]], citizenid, name, worth, id)
end
local function s_held(home)
	return q([[INSERT INTO leonidamp_residence_held(home, tenure, citizenid, name, until_at) VALUES(?, ?, ?, ?, ?)
		ON CONFLICT(home, tenure) DO NOTHING]], home.id, home.tenure, home.owner, home.name, os.time() + kept_seconds())
end
local function s_step(step)
	return q("INSERT INTO leonidamp_residence_journal(id, kind, home, citizenid, amount, at, change, data) VALUES(?, ?, ?, ?, ?, ?, ?, ?)",
		step.id, step.kind, step.home, step.citizenid, step.amount, os.time(), json.encode({ list = step.change }), json.encode(step.data))
end
local function s_done(step) return q("DELETE FROM leonidamp_residence_journal WHERE id = ?", step.id) end
-- It leaves who has it: the next one finds neither their keys nor what they stored.
local function s_release(home)
	return {
		q([[UPDATE leonidamp_residence_homes SET owner = '', owner_name = '', worth = 0, rented = 0, rent_due = 0, paid_until = 0, late_since = 0,
			own = '{}', unlocked = '[]', tenure = tenure + 1 WHERE id = ?]], home.id),
		-- Their cars stay where the core has them. Without this home every garage gives them out.
		q("DELETE FROM leonidamp_residence_cars WHERE home = ? AND moving = 0", home.id),
		q("DELETE FROM leonidamp_residence_keys WHERE home = ?", home.id),
		s_held(home),
	}
end
local function keep_held(id: number, tenure: number, citizenid: string, name: string)
	held[`{id}:{tenure}`] = { home = id, tenure = tenure, citizenid = citizenid, name = name, untilAt = os.time() + kept_seconds() }
end

---------------------------------------------------------------------------
-- Payments
---------------------------------------------------------------------------

local after = {} -- data.what -> what is said and told once a payment is done, now or after a restart

local function new_step(kind: string, id: number, citizenid: string, amount: number, change, data)
	return { id = unique(), kind = kind, home = id, citizenid = citizenid, amount = amount, change = change, data = data, state = "open", at = now() }
end
-- Whether a payment of theirs isn't certain yet. One that is only owed to them waits for the others.
local function engaged(citizenid: string, but: any): boolean
	for _, step in steps do
		if step ~= but and step.citizenid == citizenid and step.state ~= "owed" then return true end
	end
	return false
end
local function close(step)
	steps[step.id] = nil
	if holding[step.home] == step then holding[step.home] = nil end
end
-- Waits. True once everything the core did for them before this is on its disk. A deleted character counts: the core looked.
local function on_disk(citizenid: string): boolean
	local rows, why = LM.sdk.call("money.history", citizenid, Config.account, 1)
	return rows ~= nil or why == "not_found"
end

-- Waits. The money has moved: ours follows. False: Homes.settle tries again.
local function finish(step): boolean
	if step.state ~= "written" then
		step.state = "done"
		if not on_disk(step.citizenid) then return false end
		local list = table.clone(step.change)
		table.insert(list, s_done(step))
		if not write(list) then return false end
		step.state = "written"
	end
	if step.kind == "charge" and homes[step.home] and not reload(step.home) then return false end
	close(step)
	local fn = after[step.data.what]
	if fn then fn(step) end
	return true
end
-- Waits. No money has moved.
local function undo(step): boolean
	step.state = "undone"
	if not write({ s_done(step) }) then return false end
	close(step)
	if step.data.what == "extra" then Homes.fire("settled", step.data.key, false) end
	return true
end
-- Waits. Whether the core has done it: true, false, or nil when it can't say yet.
local function receipt(step): boolean?
	local who, why = LM.sdk.call("character.get", step.citizenid)
	if not who then return if why == "not_found" then false else nil end
	local mark = type(who.metadata) == "table" and who.metadata[KEY]
	return type(mark) == "table" and mark.step == step.id
end
local function exchange(step, reason: string, items: any)
	return LM.sdk.call("exchange", step.citizenid, { account = Config.account, money = step.amount, meta = { [KEY] = { step = step.id } },
		take = items and items.take, give = items and items.give }, reason)
end
local function unsure(why: any): boolean return why == "timeout" or why == "failed" end

-- Waits. Takes `amount` from them and makes `change` (statements), both or neither. True, or nil and why.
-- "unsure": it is settled later, one way or the other, and `after` says so. `items`: {take, give}, in the same exchange.
-- `may`: asked after the last wait before the money moves: why it can't be, or nil.
local function charge(citizenid: string, id: number, amount: number, reason: string, change, data, items: any, may: any)
	if engaged(citizenid) or (id ~= 0 and holding[id]) then return nil, "busy" end
	local step = new_step("charge", id, citizenid, -amount, change, data)
	step.working = true
	steps[step.id] = step
	if id ~= 0 then holding[id] = step end -- 0: nothing of a home
	local function answer(...)
		step.working = nil
		return ...
	end
	if not write({ s_step(step) }) then
		undo(step)
		return answer(nil, "database")
	end
	local no = may and may()
	if no then
		undo(step)
		return answer(nil, no)
	end
	local ok, why = exchange(step, reason, items)
	if ok then
		if finish(step) then return answer(true) end
		return answer(nil, "unsure")
	elseif unsure(why) then
		step.state, step.at = "unsure", now()
		return answer(nil, "unsure")
	end
	undo(step)
	return answer(nil, if why == "not_ready" then "database" else why)
end

-- Waits. What is owed to them. False when it has to be tried again.
local function pay_out(step): boolean
	if step.state ~= "owed" or engaged(step.citizenid, step) or now() < (step.again or 0) then return false end
	step.state = "paying"
	local ok, why = exchange(step, Homes.say("moneySell", { home = step.data.name }))
	if ok then return finish(step) end
	if unsure(why) then
		step.state, step.at = "unsure", now()
	elseif why == "not_found" then
		print(`homes: {step.amount} for {step.data.name} was owed to {step.citizenid}, who doesn't exist any more`)
		step.data.what = "nobody"
		return finish(step)
	else
		step.state, step.again = "owed", now() + Config.settle * 10 -- a full account, or a core that can't save
	end
	return false
end
local function owe(id: number, name: string, citizenid: string, amount: number, stepId: string?)
	local step = new_step("payout", id, citizenid, amount, {}, { what = "paid", name = name })
	step.id, step.state = stepId or step.id, "owed"
	return step
end
local function worked(step, fn)
	if step.working then return end
	step.working = true
	local ok, problem = pcall(fn, step)
	step.working = nil
	if not ok then error(problem, 0) end
end

-- Waits. One payment that was left open.
local function settle(step)
	if step.state == "owed" then
		pay_out(step)
	elseif step.state == "done" or step.state == "written" then
		finish(step)
	elseif step.state == "undone" then
		undo(step)
	elseif step.state == "unsure" and now() - step.at >= Config.settle then
		local done = receipt(step)
		if done == true then
			finish(step)
		elseif done == false and step.kind == "payout" then
			step.state = "owed"
			pay_out(step)
		elseif done == false then
			undo(step)
		end
	end
end
function Homes.settle()
	if not LM.ready() then return end
	for _, step in table.clone(steps) do
		if not step.working then LM.events.thread(worked, step, settle) end
	end
end
function Homes.unsettled(): number
	local n = 0
	for _ in steps do n += 1 end
	return n
end

local function took(step)
	emit("leonidamp:residence:bought", source_of(step.citizenid), step.home)
	if homes[step.home] then Homes.fire("taken", homes[step.home]) end
end
function after.buy(step)
	tell(step.citizenid, "bought", { home = step.data.name }, "success")
	took(step)
end
function after.rent(step)
	tell(step.citizenid, "hired", { home = step.data.name, days = Config.rent.days }, "success")
	took(step)
end
function after.bring(step) Homes.carPaid(step.data.vehicle) end
function after.renew(step) tell(step.citizenid, "rentTaken", { home = step.data.name, price = LM.currency(-step.amount) }) end
function after.pay(step) tell(step.citizenid, "paidRent", { home = step.data.name, price = LM.currency(-step.amount) }, "success") end
function after.refund(step) tell(step.citizenid, "carRefund", { label = step.data.name, price = LM.currency(step.amount) }) end
function after.paid(step) tell(step.citizenid, "paidOut", { home = step.data.name, price = LM.currency(step.amount) }, "success") end
function after.extra(step) Homes.fire("settled", step.data.key, true) end

local function lost(id: number, tenure: number, citizenid: string, name: string, reason: string)
	keep_held(id, tenure, citizenid, name)
	Homes.freeCars(id, nil, name)
	tell(citizenid, "lostHome", { home = name, days = kept_days() }, "warning")
	emit("leonidamp:residence:sold", source_of(citizenid), id)
	Homes.fire("released", id, tenure, citizenid, reason)
end
-- Between two players: the seller is owed the price from the moment the home is the buyer's.
function after.deal(step)
	local d = step.data
	lost(step.home, d.tenure, d.seller, d.name, "sold")
	after.buy(step)
	if d.payout then
		local owed = owe(step.home, d.name, d.seller, -step.amount, d.payout)
		steps[owed.id] = owed
		LM.events.thread(worked, owed, pay_out)
	end
end

-- Waits. For cars.luau: a fee, with the statement that says what it is for; and that fee back, with one that says it isn't.
function Homes.carFee(citizenid: string, id: number, fee: number, vehicle: number, label: string, change)
	return charge(citizenid, id, fee, Homes.say("moneyCar", { label = label }), change, { what = "bring", vehicle = vehicle, name = label })
end
function Homes.carRefund(citizenid: string, id: number, fee: number, label: string, change): boolean
	local list, owed = table.clone(change), nil
	if fee > 0 then
		owed = owe(id, label, citizenid, fee)
		owed.data.what = "refund"
		table.insert(list, s_step(owed))
	end
	if not write(list) then return false end
	if owed then
		steps[owed.id] = owed
		LM.events.thread(worked, owed, pay_out)
	end
	return true
end

-- Waits. For furniture and the like, see the contract: `amount` from them (or to them, below 0) and at most 20 statements,
-- both or neither. `items` = {take = {{name, count}, ...}, give = ...}: things of theirs in the same deal. With them nothing is
-- owed: no room for a thing, or none to take, and nothing at all happens.
Homes.itemDeals = true
local function things(list: any)
	if list == nil then return {} end
	if type(list) ~= "table" or #list > 10 then return nil end
	local out = {}
	for i, one in list do
		if type(one) ~= "table" or type(one.name) ~= "string" or not LM.sdk.int(one.count, 1, 1000) then return nil end
		out[i] = { name = one.name, count = one.count, metadata = one.metadata, slot = one.slot }
	end
	return out
end
function Homes.pay(p, id: number, amount: number, key: string, change, items: any)
	if not isReady then return nil, "not_ready" end
	local home = homes[id]
	if not home then return nil, "not_found" end
	if not LM.sdk.int(amount, -LIMITS.price, LIMITS.price) or type(change) ~= "table" or #change == 0 or #change > 20 then return nil, "invalid" end
	local deal = nil
	if items ~= nil then
		local take, give = things(items.take), things(items.give)
		if not take or not give then return nil, "invalid" end
		deal = { take = take, give = give }
	end
	if holding[id] then return nil, "busy" end
	if amount > 0 or deal then
		return charge(p.citizenid, id, amount, `{Homes.say("home")}: {home.name}`, change, { what = "extra", key = key, name = home.name }, deal)
	end
	local token, list, owed = {}, table.clone(change), nil
	holding[id] = token
	if amount < 0 then
		owed = owe(id, home.name, p.citizenid, -amount)
		owed.data.what, owed.data.key = "extra", key
		table.insert(list, s_step(owed))
	end
	local ok = write(list)
	if holding[id] == token then holding[id] = nil end
	if not ok then return nil, "database" end
	if owed then
		steps[owed.id] = owed
		LM.events.thread(worked, owed, pay_out)
	else
		Homes.fire("settled", key, true)
	end
	return true
end

---------------------------------------------------------------------------
-- Buying, selling, renting. Each waits and returns true, or nil and why.
---------------------------------------------------------------------------

local function free(id: number)
	if not isReady then return nil, "not_ready" end
	local home = homes[id]
	if not home then return nil, "not_found" end
	if holding[id] then return nil, "busy" end
	if Homes.state(home) ~= "free" then return nil, "not_free" end
	return home
end
local function theirs(p, id: number)
	if not isReady then return nil, "not_ready" end
	local home = homes[id]
	if not home then return nil, "not_found" end
	if home.owner ~= p.citizenid then return nil, "not_allowed" end
	if holding[id] then return nil, "busy" end
	return home
end

-- Whether a right from Discord keeps them from getting this home. The page shows a short reason; the whole one is told.
local function barred(p, id: number, way: string): boolean
	local rules = Config.requires or {}
	local why = LM.discord.missing(p, rules[way]) or LM.discord.missing(p, (rules.homes or {})[id])
	if why then LM.ui.notify(p, why, "error") end
	return why ~= nil
end

function Homes.buy(p, id: number, expected: any)
	local home, why = free(id)
	if not home then return nil, why end
	if home.price <= 0 then return nil, "not_for_sale" end
	if home.price ~= expected then return nil, "price_changed" end
	if not room_for(p.citizenid, false) then return nil, "too_many" end
	if barred(p, id, "buy") then return nil, "no_right" end
	return charge(p.citizenid, id, home.price, Homes.say("moneyBuy", { home = home.name }), {
		s_owner(id, p.citizenid, p.fullname, home.price),
		logged(p.citizenid, id, "bought", home.price),
	}, { what = "buy", name = home.name }, nil, function() return if barred(p, id, "buy") then "no_right" else nil end)
end

local function rent_span(): number return math.max(1, math.floor(Config.rent.days * DAY)) end
Homes.rentSpan = rent_span
-- Until when it is paid after `n` more rents. Somebody who is behind, or whose server was off for long, owes no more
-- than the days that are running.
local function paid_to(home, n: number): number
	return math.max(home.paidUntil, os.time() - rent_span()) + n * rent_span()
end

function Homes.rent(p, id: number, expected: any)
	local home, why = free(id)
	if not home then return nil, why end
	if home.rent <= 0 then return nil, "not_for_rent" end
	if home.rent ~= expected then return nil, "price_changed" end
	if not room_for(p.citizenid, true) then return nil, "too_many" end
	if barred(p, id, "rent") then return nil, "no_right" end
	return charge(p.citizenid, id, home.rent, Homes.say("moneyRent", { home = home.name }), {
		q([[UPDATE leonidamp_residence_homes SET owner = ?, owner_name = ?, worth = 0, rented = 1, rent_due = ?, paid_until = ?, late_since = 0
			WHERE id = ?]], p.citizenid, p.fullname, home.rent, os.time() + rent_span(), id),
		logged(p.citizenid, id, "rented", home.rent),
	}, { what = "rent", name = home.name }, nil, function() return if barred(p, id, "rent") then "no_right" else nil end)
end

local function pay_rent(home, citizenid: string, n: number, what: string)
	return charge(citizenid, home.id, home.rentDue * n, Homes.say("moneyRent", { home = home.name }), {
		q("UPDATE leonidamp_residence_homes SET paid_until = ?, late_since = 0 WHERE id = ?", paid_to(home, n), home.id),
		logged(citizenid, home.id, "paid rent", home.rentDue * n),
	}, { what = what, name = home.name })
end
function Homes.payRent(p, id: number, n: any, expected: any)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	if not home.rented then return nil, "not_rented" end
	n = LM.sdk.int(n, 1, math.max(1, Config.rent.ahead))
	if not n then return nil, "invalid" end
	if home.rentDue * n ~= expected then return nil, "price_changed" end
	if paid_to(home, n) > os.time() + Config.rent.ahead * rent_span() then return nil, "paid_ahead" end
	return pay_rent(home, p.citizenid, n, "pay")
end

-- Waits. The home leaves who has it, with `amount` owed to them. Its checks are the caller's; nothing waited since.
local function release(home, reason: string, actor: string, amount: number, detail: any)
	local id, tenure, who, name = home.id, home.tenure, home.owner, home.name
	local token = {}
	holding[id] = token
	local list, owed = s_release(home), nil
	table.insert(list, logged(actor, id, reason, detail or (if amount > 0 then `{who} {amount}` else who)))
	if amount > 0 then
		owed = owe(id, name, who, amount)
		table.insert(list, s_step(owed))
	end
	local ok = write(list)
	-- It is so on the disk: until memory knows it too, nobody does anything here.
	while ok and not reload(id) do LM.events.wait(1000) end
	if holding[id] == token then holding[id] = nil end
	if not ok then return nil, "database" end
	lost(id, tenure, who, name, reason)
	if owed then
		steps[owed.id] = owed
		worked(owed, pay_out)
	end
	return true
end

function Homes.worthBack(home): number
	return if home.rented then 0 else math.floor(home.worth * math.clamp(Config.sellBack, 0, 1))
end
function Homes.sell(p, id: number, expected: any)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	if home.rented then return nil, "rented" end
	if Config.sellBack <= 0 then return nil, "no_buyback" end
	local price = Homes.worthBack(home)
	if price ~= expected then return nil, "price_changed" end
	return release(home, "sold back", p.citizenid, price)
end
function Homes.quit(p, id: number)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	if not home.rented then return nil, "not_rented" end
	return release(home, "left", p.citizenid, 0)
end

-- Whether `seller` may offer it to `buyer` for `price`: true, or nil and why.
function Homes.mayDeal(seller, buyer, id: number, price: any)
	local home, why = theirs(seller, id)
	if not home then return nil, why end
	if home.rented then return nil, "rented" end
	if Config.resale <= 0 then return nil, "no_resale" end
	if type(price) ~= "number" or not LM.sdk.int(price, 0, math.min(Config.resale, LIMITS.price)) then return nil, "bad_price" end
	if buyer.citizenid == seller.citizenid then return nil, "no_person" end
	if not room_for(buyer.citizenid, false) then return nil, "they_have_too_many" end
	if barred(buyer, id, "buy") then return nil, "they_have_no_right" end
	return true
end
-- The buyer has agreed, and both are beside each other: the caller's checks, right before this.
function Homes.deal(seller, buyer, id: number, price: number)
	local ok, why = Homes.mayDeal(seller, buyer, id, price)
	if not ok then return nil, why end
	local home = homes[id]
	local data = { what = "deal", name = home.name, tenure = home.tenure, seller = seller.citizenid }
	local change = {
		q("UPDATE leonidamp_residence_homes SET owner = ?, owner_name = ?, late_since = 0, own = '{}', unlocked = '[]', tenure = tenure + 1 WHERE id = ?",
			buyer.citizenid, buyer.fullname, id),
		q("DELETE FROM leonidamp_residence_cars WHERE home = ? AND moving = 0", id),
		q("DELETE FROM leonidamp_residence_keys WHERE home = ?", id),
		s_held(home),
		logged(seller.citizenid, id, "sold to", `{buyer.citizenid} {price}`),
	}
	if price > 0 then
		local owed = owe(id, home.name, seller.citizenid, price)
		data.payout = owed.id
		table.insert(change, s_step(owed))
	end
	return charge(buyer.citizenid, id, price, Homes.say("moneyBuy", { home = home.name }), change, data, nil,
		function() return if barred(buyer, id, "buy") then "they_have_no_right" else nil end)
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------

function Homes.staff(p): boolean return p.source ~= nil and p:can(Config.staff) end
function Homes.can(p, home, right: string): boolean
	if not home or not p then return false end
	if home.owner == p.citizenid then return true end
	if right == "enter" and Homes.staff(p) then return true end
	local key = home.owner and home.keys[p.citizenid]
	return key ~= nil and key ~= false and (key.untilAt == 0 or key.untilAt > os.time()) and key.rights[right] == true
end

-- Waits. A change of the tables only, with nothing else going on at the home.
local function with(home, list)
	local id, token = home.id, {}
	holding[id] = token
	local ok = write(list)
	while ok and not reload(id) do LM.events.wait(1000) end
	if holding[id] == token then holding[id] = nil end
	return ok or nil, if ok then nil else "database"
end
local function rights_of(wanted: any): string
	local list = {}
	for _, right in Homes.RIGHTS do list[right] = right == "enter" or (type(wanted) == "table" and wanted[right] == true) end
	return json.encode(list)
end
-- `name`: of somebody who has none yet. Without it only rights change.
function Homes.setKey(p, id: number, citizenid: any, name: string?, rights: any, hours: number?)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	if type(citizenid) ~= "string" or citizenid == p.citizenid then return nil, "invalid" end
	local old, n = home.keys[citizenid], 0
	for _ in home.keys do n += 1 end
	if not old and not name then return nil, "no_person" end
	if not old and n >= Config.keys then return nil, "too_many_keys" end
	local ok, no = with(home, {
		q([[INSERT INTO leonidamp_residence_keys(home, citizenid, name, rights, at, until_at) VALUES(?, ?, ?, ?, ?, ?)
			ON CONFLICT(home, citizenid) DO UPDATE SET rights = excluded.rights, until_at = excluded.until_at]], id, citizenid, name or old.name,
			rights_of(rights), os.time(), if hours then os.time() + hours * 3600 elseif old and not name then old.untilAt else 0),
		logged(p.citizenid, id, "key", name or old.name),
	})
	if ok and homes[id] then
		if not homes[id].keys[citizenid].rights.garage then Homes.freeCars(id, citizenid, home.name) end
		Homes.fire("keys", homes[id])
	end
	return ok, no
end
-- The key is gone: from the tables already, and with it the way to a car that stands there.
local function key_gone(id: number, citizenid: string, name: string)
	tell(citizenid, "keyLost", { home = name }, "warning")
	Homes.freeCars(id, citizenid, name)
	if homes[id] then Homes.fire("keys", homes[id]) end
end
function Homes.takeKey(p, id: number, citizenid: any)
	local home, why = homes[id], nil
	if home and p.citizenid == citizenid and home.keys[citizenid] then -- one's own may be given back
		if holding[id] then return nil, "busy" end
	else
		home, why = theirs(p, id)
		if not home then return nil, why end
	end
	if type(citizenid) ~= "string" or not home.keys[citizenid] then return nil, "no_person" end
	local name = home.name
	local ok, no = with(home, {
		q("DELETE FROM leonidamp_residence_keys WHERE home = ? AND citizenid = ?", id, citizenid),
		logged(p.citizenid, id, "key taken", home.keys[citizenid].name),
	})
	if ok then key_gone(id, citizenid, name) end
	return ok, no
end
-- Waits. A key that was given for some hours.
local function key_over(home, citizenid: string)
	local id, name = home.id, home.name
	if with(home, { q("DELETE FROM leonidamp_residence_keys WHERE home = ? AND citizenid = ?", id, citizenid), logged("server", id, "key over", home.keys[citizenid].name) }) then
		key_gone(id, citizenid, name)
	end
end

-- Waits. What only the occupant sees or uses: {name, places}. It ends with their time there.
local function own_changed(home, own, action: string, detail: string)
	return with(home, { q("UPDATE leonidamp_residence_homes SET own = ? WHERE id = ?", json.encode(own), home.id), logged(home.owner, home.id, action, detail) })
end
function Homes.rename(p, id: number, name: any)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	local clean = if name == "" then "" else Homes.cleaned(name, 2, LIMITS.name)
	if not clean then return nil, "bad_name" end
	local own = table.clone(home.own)
	own.name = if clean ~= "" then clean else nil
	return own_changed(home, own, "renamed", clean)
end
-- `at`: where they stand, by the server. nil: back to what staff set.
function Homes.setSpot(p, id: number, what: any, at: any)
	local home, why = theirs(p, id)
	if not home then return nil, why end
	if what ~= "storage" and what ~= "wardrobe" and what ~= "wake" then return nil, "invalid" end
	if at and not home.inside then return nil, "needs_inside" end
	if at and not Homes.isInside(home.inside, at) then return nil, "not_inside" end
	local own = table.clone(home.own)
	own.places = table.clone(own.places or {})
	own.places[what] = if at then { x = at.x, y = at.y, z = at.z, h = at.h } else nil
	return own_changed(home, own, "moved", what)
end
-- Waits. The state of the doors, so that it is the same after a restart.
function Homes.keepDoors(id: number, list): boolean
	local home = homes[id]
	if not home then return true end
	return write({ q("UPDATE leonidamp_residence_homes SET unlocked = ? WHERE id = ? AND tenure = ?", json.encode(list), id, home.tenure) })
end

---------------------------------------------------------------------------
-- What a home may look like. Nothing in a draft is trusted.
---------------------------------------------------------------------------

local function cleaned(text: any, least: number, most: number): string?
	if type(text) ~= "string" or #text > most * 4 or text:find("%c") then return nil end
	text = LM.sdk.trim(text)
	local n = utf8.len(text)
	return if n and n >= least and n <= most then text else nil
end
Homes.cleaned = cleaned
local function spot(at: any, heading: boolean, first)
	if not Homes.point(at) or (first and LM.sdk.distance(at, first) > LIMITS.span) then return nil end
	local h = tonumber(at.h)
	return { x = at.x, y = at.y, z = at.z, h = if heading then (if h and h == h and math.abs(h) < 1e6 then h % 360 else 0) else nil }
end
local function whole(v: any, most: number): number? return if type(v) == "number" then LM.sdk.int(v, 0, most) else nil end
local checks = {}
function checks.name(v) return cleaned(v, 2, LIMITS.name) end
function checks.area(v) return cleaned(v, 0, LIMITS.area) end
function checks.kind(v) return if table.find(Homes.KINDS, v) then v else nil end
function checks.price(v) return whole(v, LIMITS.price) end
function checks.rent(v) return whole(v, LIMITS.rent) end
function checks.spaces(v) return whole(v, LIMITS.spaces) end
function checks.slots(v) return whole(v, LIMITS.slots) end
function checks.weight(v) return whole(v, LIMITS.weight) end
function checks.closed(v) return if type(v) == "boolean" then v else nil end
function checks.doors(v, _, id)
	if type(v) ~= "table" or #v < 1 or #v > LIMITS.doors then return nil end
	local list, seen = {}, {}
	for i = 1, #v do
		local d = v[i]
		local at = spot(d, false, list[1])
		local key = at and type(d.id) == "string" and #d.id == 16 and d.id:match("^%x+$") and d.id:lower()
		if not key or key == "0000000000000000" or seen[key] then return nil end
		seen[key] = true
		local with_ = nil
		if d.with ~= nil then -- a leaf belongs to a door before it that is no leaf itself
			with_ = if type(d.with) == "number" then LM.sdk.int(d.with, 1, i - 1) else nil
			if not with_ or list[with_].with then return nil end
		end
		list[i] = { id = key, x = at.x, y = at.y, z = at.z, with = with_ }
	end
	for other, home in homes do
		for _, d in if other ~= id then home.doors else {} do
			if seen[d.id] then return nil, "door_taken" end
		end
	end
	return list
end
function checks.inside(v, doors)
	if v == false then return {} end
	if type(v) ~= "table" or type(v.corners) ~= "table" or type(v.bottom) ~= "number" or type(v.top) ~= "number" then return nil end
	if #v.corners < 3 or #v.corners > LIMITS.corners or not (v.top - v.bottom >= 1 and v.top - v.bottom <= 100) then return nil end
	local first, list = doors[1], {}
	if math.abs(v.bottom - first.z) > LIMITS.span then return nil end
	for i = 1, #v.corners do
		local c = v.corners[i]
		if type(c) ~= "table" or not spot({ x = c.x, y = c.y, z = first.z }, false, first) then return nil end
		list[i] = { x = c.x, y = c.y }
	end
	if Homes.isTangled(list) then return nil end
	return { corners = list, bottom = v.bottom, top = v.top }
end
function checks.places(v, doors, _, old)
	if type(v) ~= "table" then return nil end
	local places = table.clone(old)
	for key, at in v do
		if not table.find(Homes.PLACES, key) then return nil end
		if at == false then
			places[key] = nil
			continue
		end
		places[key] = spot(at, key == "garage" or key == "wake", doors[1])
		if not places[key] then return nil end
	end
	return places
end
local ORDER = { "doors", "name", "area", "kind", "price", "rent", "spaces", "slots", "weight", "closed", "inside", "places" }

-- What is still missing, what keeps it from being published first.
function Homes.missing(v)
	local list = {}
	if (v.price or 0) <= 0 and (v.rent or 0) <= 0 then table.insert(list, "price") end
	local places = v.base or v.places or {}
	local outline = v.inside and v.inside.corners
	if v.kind == "garage" and not places.garage then table.insert(list, "garage") end
	if v.kind ~= "garage" and not outline then table.insert(list, "inside") end
	for _, key in Homes.PLACES do
		if not places[key] and not (v.kind == "garage") then table.insert(list, key) end
	end
	return list
end
-- Whether all of it fits together: what stands on its own is checked before. `places`: those of the core, or nil.
local function fits(v, id: number?, places: any)
	local first = v.doors[1]
	for _, at in v.places do
		if not spot(at, false, first) then return "bad_places" end
	end
	if v.inside.corners then
		if not checks.inside(v.inside, v.doors) then return "bad_inside" end
		for _, door in v.doors do
			if Homes.offOutline(v.inside, door) > LIMITS.doorstep then return "door_far" end
		end
		for _, key in { "storage", "wardrobe", "wake" } do
			if v.places[key] and not Homes.isInside(v.inside, v.places[key]) then return "bad_places" end
		end
		for other, home in homes do
			if other ~= id and home.inside and Homes.overlap(v.inside, home.inside) then return "overlaps" end
		end
		-- A shop, a heist, a garage of the city in somebody's living room.
		for _, place in if v.kind == "business" then {} else places or {} do
			if place.type ~= "homeoffice" and Homes.isInside(v.inside, place) then return "place_inside" end
		end
	end
	if not v.closed then
		local stop = Homes.missing(v)[1]
		if stop == "price" or stop == "inside" or (stop == "garage" and v.kind == "garage") then return "needs_" .. stop end
	end
	return nil
end

-- `draft` over what is there (nil: a new home), everything checked: the values of the row, or nil and why.
local function drafted(draft: any, home, places: any)
	if type(draft) ~= "table" then return nil, "invalid" end
	local out = {
		name = home and home.name, area = home and home.area or "", kind = home and home.kind or "house", price = home and home.price or 0,
		rent = home and home.rent or 0, closed = home ~= nil and home.closed, doors = home and home.doors, inside = home and home.inside or {},
		places = home and home.base or {}, spaces = home and home.spaces or 0, slots = home and home.slots or 0, weight = home and home.weight or 0,
	}
	for _, key in ORDER do
		if draft[key] ~= nil then
			local value, why = checks[key](draft[key], out.doors, home and home.id, out.places)
			if value == nil then return nil, why or "bad_" .. key end
			out[key] = value
		end
		if not out.doors then return nil, "bad_doors" end
	end
	if not out.name then return nil, "bad_name" end
	local why = fits(out, home and home.id, if home == nil or draft.inside ~= nil then places else nil)
	if why then return nil, why end
	return out
end
local function values_of(v)
	return v.name, v.area, v.kind, v.price, v.rent, if v.closed then 1 else 0, json.encode(v.doors), json.encode(v.inside), json.encode(v.places),
		v.spaces, v.slots, v.weight
end

---------------------------------------------------------------------------
-- Staff
---------------------------------------------------------------------------

local function staff(p, id: number?)
	if not Homes.staff(p) then return nil, "not_allowed" end
	if not isReady then return nil, "not_ready" end
	if id == nil then return true end
	local home = homes[id]
	if not home then return nil, "not_found" end
	if holding[id] then return nil, "busy" end
	return home
end
local function told(p, id: number, action: string) print(`homes: {p.fullname} {p.citizenid} {action} home {id}`) end

function Homes.create(p, draft: any)
	local ok, why = staff(p)
	if not ok then return nil, why end
	local places = LM.registry.getPlaces(nil)
	ok, why = staff(p) -- that waited
	if not ok then return nil, why end
	local v
	v, why = drafted(draft, nil, places)
	if not v then return nil, why end
	local n = 0
	for _ in homes do n += 1 end
	if n >= LIMITS.homes then return nil, "too_many_homes" end
	lastId += 1
	local id = lastId
	-- Its doors are taken from now on. The first tenure is the time: a number that is free again never finds the storage of
	-- a home before it.
	local home = { id = id, name = v.name, area = v.area, kind = v.kind, price = 0, rent = 0, closed = true, doors = v.doors, places = {}, keys = {},
		inside = if v.inside.corners then v.inside else nil, own = {}, base = {}, unlocked = {}, spaces = 0, slots = 0, weight = 0,
		tenure = os.time(), worth = 0, rented = false, rentDue = 0, paidUntil = 0, lateSince = 0 }
	homes[id] = home
	local a, b, c, d, e, f, g, h, i, spaces, slots, weight = values_of(v)
	local done, no = with(home, {
		q([[INSERT INTO leonidamp_residence_homes(id, name, area, kind, price, rent, closed, doors, inside, places, tenure, owner, owner_name, worth,
			rented, rent_due, paid_until, late_since, created_at, spaces, slots, weight)
			VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '', '', 0, 0, 0, 0, 0, ?, ?, ?, ?)]],
			id, a, b, c, d, e, f, g, h, i, home.tenure, os.time(), spaces, slots, weight),
		logged(p.citizenid, id, "made", v.name),
	})
	if not done then
		homes[id] = nil
		return nil, no
	end
	told(p, id, "made")
	Homes.fire("added", homes[id])
	return id
end

function Homes.edit(p, id: number, changes: any)
	local home, why = staff(p, id)
	if not home then return nil, why end
	local places = nil
	if type(changes) == "table" and changes.inside then
		places = LM.registry.getPlaces(nil)
		home, why = staff(p, id) -- that waited
		if not home then return nil, why end
	end
	local v
	v, why = drafted(changes, home, places)
	if not v then return nil, why end
	local what = {}
	for _, key in ORDER do
		if changes[key] ~= nil then table.insert(what, if type(v[key]) == "table" then key else `{key} {tostring(v[key])}`) end
	end
	local a, b, c, d, e, f, g, h, i, spaces, slots, weight = values_of(v)
	local before, room = home.doors, home.inside
	home.doors = v.doors -- taken from now on, for two who edit at the same time
	home.inside = if v.inside.corners then v.inside else nil
	-- The occupant's own points stay as long as they are inside.
	local own, theirs_ = table.clone(home.own), {}
	for key, at in own.places or {} do theirs_[key] = if home.inside and Homes.isInside(home.inside, at) then at else nil end
	own.places = theirs_
	local ok, no = with(home, {
		q([[UPDATE leonidamp_residence_homes SET name = ?, area = ?, kind = ?, price = ?, rent = ?, closed = ?, doors = ?, inside = ?, places = ?,
			spaces = ?, slots = ?, weight = ?, own = ? WHERE id = ?]], a, b, c, d, e, f, g, h, i, spaces, slots, weight, json.encode(own), id),
		logged(p.citizenid, id, "changed", table.concat(what, ", ")),
	})
	if not ok then
		home.doors, home.inside = before, room
		return nil, no
	end
	told(p, id, "changed")
	if homes[id] then Homes.fire("edited", homes[id]) end
	return true
end

function Homes.remove(p, id: number)
	local home, why = staff(p, id)
	if not home then return nil, why end
	if home.owner then return nil, "occupied" end
	-- Its door is where those who lost it fetch their things.
	for _, h in table.clone(held) do
		if h.home ~= id or h.untilAt <= os.time() then continue end
		local left = LM.sdk.call("inventory.get", Homes.stash(id, h.tenure))
		if not left then return nil, "database" end
		if next(left.items) ~= nil then return nil, "things_wait" end
	end
	home, why = staff(p, id) -- that waited
	if not home then return nil, why end
	if home.owner then return nil, "occupied" end
	local ok, no = with(home, {
		q("DELETE FROM leonidamp_residence_homes WHERE id = ?", id),
		q("DELETE FROM leonidamp_residence_keys WHERE home = ?", id),
		logged(p.citizenid, id, "removed", home.name),
	})
	if ok then
		told(p, id, "removed")
		Homes.fire("removed", id)
	end
	return ok, no
end

-- `tenure`: of the occupant they looked at. Whoever came after isn't meant.
function Homes.evict(p, id: number, reason: any, refund: any, tenure: any)
	local home, why = staff(p, id)
	if not home then return nil, why end
	if not home.owner then return nil, "no_person" end
	if tenure ~= home.tenure then return nil, "changed_hands" end
	told(p, id, "emptied")
	return release(home, "emptied by staff", p.citizenid, if refund == true then Homes.worthBack(home) else 0, `{home.owner} {cleaned(reason, 1, 200) or ""}`)
end

-- No money, and no limit: staff decide. The city doesn't buy back what it was never paid for.
function Homes.assign(p, id: number, citizenid: any)
	local home, why = staff(p, id)
	if not home then return nil, why end
	if home.owner then return nil, "occupied" end
	local who = if type(citizenid) == "string" then LM.players.getCharacter(citizenid) else nil
	if not who then return nil, "no_person" end
	home, why = staff(p, id) -- that waited
	if not home then return nil, why end
	if home.owner then return nil, "occupied" end
	local ok, no = with(home, { s_owner(id, who.citizenid, who.fullname, 0), logged(p.citizenid, id, "given", who.citizenid) })
	if ok then
		told(p, id, "gave " .. who.citizenid)
		tell(who.citizenid, "bought", { home = home.name }, "success")
		emit("leonidamp:residence:bought", source_of(who.citizenid), id)
		if homes[id] then Homes.fire("taken", homes[id]) end
	end
	return ok, no
end

---------------------------------------------------------------------------
-- The clock: rents, deleted characters, what waited long enough
---------------------------------------------------------------------------

local tried = {} -- id of a home -> when its late rent is asked for again
local RETRY = 600

-- Waits. The rent of one home is due.
local function collect(id: number)
	local function due()
		local home = homes[id]
		return if home and home.rented and home.owner and home.paidUntil <= os.time() and not holding[id] and not engaged(home.owner) then home else nil
	end
	local home = due()
	if not home then return end
	local citizenid = home.owner
	local who = LM.sdk.call("character.get", citizenid)
	home = due()
	-- Nobody: the core can't say now, or they were deleted, which the next look sees to.
	if not who or not home or home.owner ~= citizenid then return end
	if (who.money[Config.account] or 0) >= home.rentDue then
		local ok, why = pay_rent(home, citizenid, 1, "renew")
		if ok or why ~= "not_enough_money" then return end
		home = due()
		if not home or home.owner ~= citizenid then return end
	end
	if home.lateSince <= 0 then
		local late = { home = home.name, price = LM.currency(home.rentDue), days = Config.rent.grace }
		if with(home, { q("UPDATE leonidamp_residence_homes SET late_since = ? WHERE id = ?", os.time(), id), logged("server", id, "rent late", citizenid) }) then
			tell(citizenid, "rentLate", late, "warning")
		end
	elseif os.time() - home.lateSince >= Config.rent.grace * DAY then
		release(home, "evicted", "server", 0)
	else
		tried[id] = now() + math.min(RETRY, Config.sweep * 10)
	end
end

-- Waits. Their character is gone for good: the home goes on, or back.
local function bereave(id: number, citizenid: string)
	local home = homes[id]
	local function still() return homes[id] == home and home.owner == citizenid and not holding[id] end
	if not home or not still() then return end
	if Config.deleted == "heir" and not home.rented then
		local heirs = {}
		for key, k in home.keys do
			if k.rights.storage and k.rights.garage and k.rights.decorate then table.insert(heirs, { id = key, at = k.at }) end
		end
		table.sort(heirs, function(a, b) return if a.at ~= b.at then a.at < b.at else a.id < b.id end)
		for _, heir in heirs do
			if not room_for(heir.id, false) then continue end
			local who, why = LM.sdk.call("character.get", heir.id)
			if not still() then return end
			-- No answer is no "no": the next look asks again.
			if not who and why ~= "not_found" then return end
			if who and room_for(heir.id, false) then
				local ok = with(home, {
					s_owner(id, heir.id, who.fullname, home.worth),
					q("DELETE FROM leonidamp_residence_keys WHERE home = ? AND citizenid = ?", id, heir.id),
					logged("server", id, "inherited", `{heir.id} from {citizenid}`),
				})
				if ok then
					tell(heir.id, "inherited", { home = home.name }, "success")
					if homes[id] then Homes.fire("taken", homes[id]) end
				end
				return
			end
		end
	end
	release(home, "deleted", "server", 0)
end

local asked = {} -- citizen id -> when the core last said that they exist
local missed = {} -- citizen id -> true: not found once. Only a second time in a row counts
local LOOKS = 5 -- characters looked up in one sweep
local function mourn()
	local list, seen = {}, {}
	for _, home in homes do
		local who = home.owner
		if who and not seen[who] and now() - (asked[who] or -math.huge) >= Config.sweep * 60 and not LM.players.getPlayerByCitizenId(who) then
			seen[who] = true
			table.insert(list, who)
		end
	end
	table.sort(list, function(a, b) return (asked[a] or 0) < (asked[b] or 0) end)
	for i = 1, math.min(LOOKS, #list) do
		local who, why = LM.sdk.call("character.get", list[i])
		if who then
			asked[list[i]], missed[list[i]] = now(), nil
		elseif why == "not_found" and not missed[list[i]] then
			missed[list[i]] = true
		elseif why == "not_found" then
			for id, home in table.clone(homes) do
				if home.owner == list[i] then bereave(id, list[i]) end
			end
		end
	end
end

function Homes.viewed(_: string): boolean return false end -- server.luau knows who has a storage open

-- What is kept for somebody: {home, tenure, name, untilAt}, the oldest first.
function Homes.heldFor(citizenid: string)
	local list = {}
	for _, h in held do
		if h.citizenid == citizenid and h.untilAt > os.time() then table.insert(list, h) end
	end
	table.sort(list, function(a, b) return a.untilAt < b.untilAt end)
	return list
end
function Homes.heldAt(id: any, tenure: any, citizenid: string)
	local h = held[`{id}:{tenure}`]
	return if h and h.citizenid == citizenid and h.untilAt > os.time() then h else nil
end
-- Whether somebody still has things in this home from when it was theirs.
function Homes.hasHeld(id: number, citizenid: string): boolean
	for _, h in held do
		if h.home == id and h.citizenid == citizenid and h.untilAt > os.time() then return true end
	end
	return false
end
-- Waits. Empties what waited long enough, as long as there was a way to fetch it: the door of that home, or an office.
local function throw_away()
	local office = nil
	for key, h in table.clone(held) do
		local stash = Homes.stash(h.home, h.tenure)
		if h.untilAt > os.time() or Homes.viewed(stash) then continue end
		if not homes[h.home] then
			if office == nil then office = #(LM.registry.getPlaces("homeoffice") or {}) > 0 end
			if not office then continue end
		end
		local inside = LM.sdk.call("inventory.get", stash)
		if not inside then return end
		-- Clearing one that nobody used would only make a row for it.
		if next(inside.items) ~= nil and not LM.sdk.call("inventory.clear", stash) then return end
		-- Any read of the core waits until what was asked before is on its disk.
		if not LM.sdk.call("society.history", "leonidamp_residence", 1) then return end
		if write({ q("DELETE FROM leonidamp_residence_held WHERE home = ? AND tenure = ?", h.home, h.tenure) }) then
			held[key] = nil
			Homes.changed(h.home)
		end
	end
end

-- Waits. A home whose owner hasn't been here for very long: given back for them, and they get the money.
local function abandon()
	if Config.abandoned <= 0 then return end
	local rows_ = Homes.readAll("leonidamp_residence_people", { "citizenid" }, `away_at > 0 AND away_at <= {math.floor(os.time() - Config.abandoned * DAY)}`)
	for _, row in rows_ or {} do
		for id, home in table.clone(homes) do
			if home.owner == row.citizenid and not home.rented and homes[id] == home and not holding[id] and not LM.players.getPlayerByCitizenId(row.citizenid) then
				release(home, "abandoned", "server", Homes.worthBack(home))
			end
		end
	end
end

local pruned = -math.huge
local sweeping = false
function Homes.sweep()
	if not isReady or sweeping or not LM.ready() then return end
	sweeping = true
	LM.events.thread(function()
		local ok, problem = pcall(function()
			for id, home in table.clone(homes) do
				if home.rented and home.paidUntil <= os.time() and now() >= (tried[id] or 0) then collect(id) end
				for citizenid, key in table.clone(home.keys) do
					if key.untilAt > 0 and key.untilAt <= os.time() and homes[id] == home and not holding[id] then key_over(home, citizenid) end
				end
			end
			mourn()
			throw_away()
			Homes.sweepCars()
			if now() - pruned > 3600 and Config.history > 0 then
				pruned = now()
				abandon()
				write({ q("DELETE FROM leonidamp_residence_log WHERE at < ?", os.time() - Config.history * DAY),
					q("DELETE FROM leonidamp_residence_mail WHERE at < ?", os.time() - Config.history * DAY) })
			end
		end)
		sweeping = false
		if not ok then error(problem, 0) end
	end)
end

---------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------

local function load(): boolean
	for _, sql in SCHEMA do
		if not write({ q(sql) }) then return false end
	end
	-- All of it, or nothing is taken over.
	local rows = Homes.readAll("leonidamp_residence_homes", { "id" })
	local keys = rows and Homes.readAll("leonidamp_residence_keys", { "home", "citizenid" })
	local open = keys and Homes.readAll("leonidamp_residence_journal", { "id" })
	local waiting = open and Homes.readAll("leonidamp_residence_held", { "home", "tenure" })
	if not waiting or not Homes.loadCars() then return false end
	for _, row in rows do
		local home = from_row(row)
		lastId = math.max(lastId, tonumber(row.id))
		if home then
			homes[home.id] = home
		else
			print(`home {row.id} can't be read. It stays in the database.`)
		end
	end
	for _, row in keys do
		local home = homes[tonumber(row.home)]
		if home then add_key(home, row) end
	end
	for _, row in waiting do
		local id, tenure = tonumber(row.home), tonumber(row.tenure)
		held[`{id}:{tenure}`] = { home = id, tenure = tenure, citizenid = row.citizenid, name = row.name, untilAt = tonumber(row.until_at) }
	end
	for _, row in open do
		local change, data = decoded(row.change), decoded(row.data)
		if not change or type(change.list) ~= "table" or not data then
			print(`journal: {row.id} can't be read. It stays in the database.`)
			continue
		end
		-- Nobody waits for its answer any more: the receipt says what became of it.
		local step = { id = row.id, kind = row.kind, home = tonumber(row.home), citizenid = row.citizenid, amount = tonumber(row.amount),
			change = change.list, data = data, state = "unsure", at = -math.huge }
		steps[step.id] = step
		if step.kind == "charge" and step.home ~= 0 then holding[step.home] = step end
	end
	return true
end

function Homes.start()
	LM.events.thread(function()
		local told = false
		while not load() do
			-- Until then every change is refused, so nothing is written over what can't be read.
			if not told then print("No homes yet: the database can't be read. Trying again every 5 seconds.") end
			told = true
			LM.events.wait(5000)
		end
		if told then print("the homes are there: the database can be read again") end
		isReady = true
		Homes.fire("ready")
		Homes.settle()
	end)
end
