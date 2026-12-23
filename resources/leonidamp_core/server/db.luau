-- Saving and loading. The platform gives each resource one SQLite file, or a schema on
-- the owner's PostgreSQL server ([database] url in server.toml), a queue of 64 jobs and
-- transactions of 64 statements. A busy server makes more changes than that, so changes
-- are written in groups:
--
-- - A change is noted the moment it happens, with its value at that moment, in one
--   list kept in order.
-- - What belongs together (`Db.atomic`: a payment's two sides and its journal line)
--   is one operation. The list is cut into transactions between operations, never
--   inside one. So at any instant the disk holds the state of some past moment:
--   killed there, the server loses the last fraction of a second, never half a payment.
-- - Within one transaction only the last value of each thing is written.
-- - A transaction that fails goes back to the front, in order.
-- - A read waits for the writes asked for before it. A player who leaves and comes
--   straight back reads what was just saved.
--
-- When something goes wrong:
--
-- - A change is given up only when the database says that the change itself is wrong
--   (`WRONG`). After anything else it is tried again until it is in: too slow, locked,
--   no connection, a full disk, and every reason we don't know.
-- - The whole database fails: everything waits, in order.
-- - One change fails and the rest works (somebody's tool holds that row): it steps
--   aside, and with it all that comes later about the same people, in order. The others
--   go on. Of somebody who waits like that nothing is read either: the database
--   doesn't know the latest yet.
-- - The platform has shut the database off until the server is started again (a commit
--   without an answer, a damaged file): nothing is tried any more, staff are told.
-- - Meanwhile what isn't saved is kept in files (server/unsaved.luau), and the next
--   start saves it before anything else.
--
-- So every statement given to `touch` and `append` may be run twice: it writes values,
-- never sums, and a new row has its id already (ON CONFLICT DO NOTHING).

local Db = { healthy = true, broken = nil :: string?, lost = 0 }
-- SQL in LeonidaMP is written for both. What differs is here and in schema.luau: the order in
-- which rows were added, which SQLite numbers by itself.
Db.postgres = db.dialect == "postgres"
Db.row = if Db.postgres then "seq" else "rowid"
Core.db = Db

local Unsaved = Core.unsaved

local MOST = 60 -- statements in one transaction (the platform's limit is 64)
local READS = 16 -- reads under way at once
local PATIENCE = 4 -- seconds a read waits for a change that isn't saved; who asks waits 10
-- More than this unsaved, and money and things are no longer changed (Db.room).
Db.most = 20000 -- changes
Db.mostBytes = 16000000

-- What the database, or the platform before it, says of a change that can never be saved. Only these. PostgreSQL
-- says it in its own language when its owner chose one (lc_messages): such a change steps aside instead.
local WRONG = {
	-- constraints
	"^[%u ]+ constraint failed", " violates [%l%- ]+ constraint",
	-- types
	"^datatype mismatch", "^invalid input syntax for type ", "^value too long for type ", " out of range$", " is out of range for type ",
	"^column .+ is of type .+ but expression is of type ", "^invalid byte sequence for encoding", "^unsupported Unicode escape sequence",
	"^unsupported parameter", "^expected UTF%-8", "^cannot store ",
	-- syntax
	"syntax error", "^incomplete input", "^unrecognized token", " values for %d+ columns", "^all VALUES must have", "^INSERT has more ",
	"^database parameter count", "^missing database parameter", "^bad parameter", "^ambiguous parameter", "^unfinished ",
	-- size
	"^string or blob too big", "^SQL too long", "^too many parameters", "^too many SQL variables", "^parameters too large", "^transaction too large",
	"^invalid or oversized transaction", "^row is too big", "^index row ",
}
function Db.wrong(reason: any): boolean
	-- "why [the beginning of the statement]"
	local text = tostring(reason):gsub(" %[[%u][^\n]*%]$", "")
	for _, pattern in WRONG do
		if text:find(pattern) then
			return true
		end
	end
	return false
end

local writes = {} -- {seq, op, key?, about?, sql, values, size, at}, oldest first
local first = 1 -- where the list begins: taking from the front stays cheap
local reads = {} -- {after, about?, till, run, resolve}
local last_seq, last_op, depth = 0, 0, 0
local flying = nil -- what the transaction under way holds
local trying = nil -- and which of those aside it is, if it is one
local reading = 0
local alone = 0 -- after a failure: operations to try one at a time
local wait_until = 0
local kick_at, closed = nil, false -- when the next look is due
local bytes = 0 -- of all that isn't saved

local aside = {} -- operations that stepped aside: {entries, groups, tried?}, oldest first
local stuck = {} -- whom they are about
local aside_at, aside_turn = 0, 0 -- when the next of them is tried, and which one was last
local delay = 0.5 -- grows while nothing works
local files_at = 0 -- when the files are looked after next
local since = nil -- when the trouble began
local lone, latest = {}, {} -- in trouble: the last change of a thing by itself, and the last operation about somebody

local pump

local function kick(ms: number?)
	local due = now() + (ms or 0) / 1000
	if closed or (kick_at and kick_at <= due) then
		return
	end
	set_timeout(ms or 0, function()
		if kick_at == due then
			kick_at = nil
		end
		pump()
	end)
	kick_at = due
end

-- Everything about one character is in one line, whichever table it is in.
local function group(key: string): string
	return key:match("^money:([^:]+):") or key:match("^character:(.+)$") or key:match("^inventory:player:(.+)$") or key
end

local function add_groups(e, into)
	if not e.groups then
		e.groups = {}
		if e.key then
			e.groups[group(e.key)] = true
		end
		for _, who in e.about or {} do
			e.groups[group(who)] = true
		end
	end
	for g in e.groups do
		into[g] = true
	end
	return into
end

local function groups_of(list)
	local out = {}
	for _, e in list do
		add_groups(e, out)
	end
	return out
end

local function meets(groups, others): boolean
	if next(groups) == nil or next(others) == nil then
		return false
	end
	if groups["*"] or others["*"] then
		return true
	end
	for g in groups do
		if others[g] then
			return true
		end
	end
	return false
end

local function in_trouble()
	since = since or now()
end

local function push(key: string?, sql: string, values, about)
	-- Reserve the timer before accepting the first write of a group.
	kick()
	if depth == 0 then
		last_op += 1
	end
	last_seq += 1
	local size = 100
	for _, v in values or {} do
		if type(v) == "string" then
			size += #v
		end
	end
	local e = { seq = last_seq, op = last_op, key = key, about = about, sql = sql, values = values, size = size, at = now() }
	if since then
		-- Where someone stands is saved every minute, however long the trouble lasts: the newer place replaces the
		-- older one that is still waiting, unless something else about them came between.
		add_groups(e, {})
		if key and depth == 0 then
			local before = lone[key]
			if before and not before.sent and latest[group(key)] == before.op then
				bytes += size - before.size
				before.sql, before.values, before.size, before.kept = sql, values, size, nil
				return
			end
			lone[key] = e
		end
		for g in e.groups do
			latest[g] = e.op
		end
	end
	bytes += size
	table.insert(writes, e)
end

-- Everything noted inside `fn` is saved together or not at all. `fn` never waits.
function Db.atomic(fn, ...)
	if depth == 0 then
		last_op += 1
	end
	depth += 1
	local result = table.pack(pcall(fn, ...))
	depth -= 1
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

local gone = {} -- whoever lost a change since the start

local function lose(groups)
	Db.lost += 1
	for g in groups do
		gone[g] = true
	end
end

-- `make()` gives the statement that saves the present state of `key`: sql, {values}. `about`: whom
-- it concerns besides, a list of keys.
function Db.touch(key: string, make, about)
	local ok, sql, values = pcall(make)
	if not ok then
		-- One thing that can't be written must not hold up the others.
		lose(add_groups({ key = key, about = about }, {}))
		print(`database: {key} can't be saved as it is: {sql}`)
		return
	end
	push(key, sql, values, about)
end

-- A line added once, such as one of the money journal. `about`: whom it concerns, a list of keys; {"*"} for everybody.
function Db.append(sql: string, values, about)
	push(nil, sql, values, about)
end

local function waiting_writes(): number
	return #writes - first + 1
end

local function step_aside(entries, groups, tried: boolean?)
	in_trouble()
	-- In the order they were made, not the order they failed in: a later one may be aside already.
	local at = #aside + 1
	while at > 1 and aside[at - 1].entries[1].seq > entries[1].seq do
		at -= 1
	end
	table.insert(aside, at, { entries = entries, groups = groups, tried = tried })
	for g in groups do
		stuck[g] = true
	end
end

-- The next whole operations that fit in one transaction. Those about somebody who waits step aside.
local function take(one_only: boolean)
	local batch, size, seen = {}, 0, {}
	local i = first
	while i <= #writes do
		-- One operation at a time.
		local op, j, more = writes[i].op, i, 0
		while j <= #writes and writes[j].op == op do
			local key = writes[j].key
			if not key or not seen[key] then
				more += 1
			end
			if key then
				seen[key] = true
			end
			j += 1
		end
		if #batch > 0 and (one_only or size + more > MOST or j - first > 2000) then
			break
		end
		local waits = false
		if #aside > 0 then
			local entries = table.move(writes, i, j - 1, 1, {})
			local groups = groups_of(entries)
			waits = meets(groups, stuck)
			if waits then
				step_aside(entries, groups)
			end
		end
		if not waits then
			for k = i, j - 1 do
				table.insert(batch, writes[k])
			end
			size += more
		end
		i = j
	end
	if i > #writes then
		writes, first = {}, 1
	else
		for k = first, i - 1 do
			writes[k] = false
		end
		first = i
		if first > 1000 then
			writes = table.move(writes, first, #writes, 1, {})
			first = 1
		end
	end
	return batch
end

local function statements(batch)
	local last = {}
	for i, e in batch do
		if e.key then
			last[e.key] = i
		end
	end
	local list = {}
	for i, e in batch do
		if not e.key or last[e.key] == i then
			table.insert(list, { query = e.sql, values = e.values })
		end
	end
	return list
end

local function put_back(batch)
	for _, e in batch do
		e.sent = nil
	end
	local mixed = writes[first] and writes[first].seq < batch[#batch].seq
	local all = table.move(writes, first, #writes, #batch + 1, table.clone(batch))
	if mixed then
		table.sort(all, function(a, b)
			return a.seq < b.seq
		end)
	end
	writes, first = all, 1
end

-- All that isn't saved, in an order that holds for everybody: whatever waits in the list about somebody who
-- stepped aside came later than that.
local function unsaved()
	local list = {}
	for _, one in aside do
		table.move(one.entries, 1, #one.entries, #list + 1, list)
	end
	if flying and not trying then
		table.move(flying, 1, #flying, #list + 1, list)
	end
	return table.move(writes, first, #writes, #list + 1, list)
end

-- Keeps these in files, and with them whatever was made earlier about the same people and isn't saved: a later balance
-- without the earlier payment's line would be half the truth.
local function keep(list): boolean
	local wanted, new = {}, false
	for _, e in list do
		wanted[e.op] = true
		new = new or not e.kept
	end
	if not new then
		return true
	end
	local all = unsaved()
	table.move(list, 1, #list, #all + 1, all)
	table.sort(all, function(a, b)
		return a.seq < b.seq
	end)
	local picked, people = {}, {}
	local i = #all
	while i >= 1 do
		local op, from, groups = all[i].op, i, {}
		while from >= 1 and all[from].op == op do
			add_groups(all[from], groups)
			from -= 1
		end
		if wanted[op] or meets(groups, people) then
			for g in groups do
				people[g] = true
			end
			for n = i, from + 1, -1 do
				if all[n] ~= picked[#picked] then -- those of `list` may stand twice
					table.insert(picked, all[n])
				end
			end
		end
		i = from
	end
	for n = 1, #picked // 2 do
		picked[n], picked[#picked + 1 - n] = picked[#picked + 1 - n], picked[n]
	end
	return Unsaved.add(picked)
end

local function count_ops(list): number
	local n, op = 0, nil
	for _, e in list do
		if e.op ~= op then
			n, op = n + 1, e.op
		end
	end
	return n
end
-- Changes that aren't in the database, and whether a restart of the server would lose them.
function Db.unsaved(): (number, boolean)
	return count_ops(unsaved()), Unsaved.any and Unsaved.works
end

local function saved(list)
	for _, e in list do
		bytes -= e.size
	end
	delay = 0.5
	if not Db.healthy then
		print("database: saving works again")
	end
	Db.healthy = true
end

-- One of those aside is in, or given up: what waited only for it goes back to the front.
local function step_back(one)
	table.remove(aside, table.find(aside, one))
	local free, rest, waits, back = table.clone(one.groups), {}, {}, {}
	for _, other in aside do
		if meets(other.groups, free) and not meets(other.groups, waits) then
			table.move(other.entries, 1, #other.entries, #back + 1, back)
			for g in other.groups do
				free[g] = true
			end
		else
			table.insert(rest, other)
			for g in other.groups do
				waits[g] = true
			end
		end
	end
	aside, stuck = rest, waits
	if #back > 0 then
		put_back(back)
	end
end

local function give_up(batch, reason)
	lose(groups_of(batch))
	for _, e in batch do
		bytes -= e.size
		local shown, text = pcall(json.encode, e.values)
		print(`database: GAVE UP on one change ({reason}): {e.sql} {shown and text or ""}`)
	end
end

local function shut_off(reason)
	Db.broken, Db.healthy = tostring(reason), false
	in_trouble()
	keep(unsaved())
	local n, kept = Db.unsaved()
	print(`database: CAN'T SAVE any more ({reason}). The SERVER has to be stopped and started again; restarting a resource is not enough.`)
	if kept then
		print(`database: {n} changes are not in the database, or it didn't say so. They are kept in leonidamp_core/data/unsaved: the next start saves them.`)
	else
		print(`database: {n} changes are not in the database, or it didn't say so. They are ONLY IN MEMORY: the restart loses them.`)
	end
	if Db.told then
		Db.told("broken")
	end
end

local function written(batch, ok: boolean, reason: string?)
	local one = trying
	for _, e in batch do
		e.sent = nil
	end
	if closed then
		return
	end
	files_at = 0
	if ok then
		flying, trying = nil, nil
		saved(batch)
		if one then
			if one.tried then
				print("database: a change that had to wait is saved now")
			end
			step_back(one)
			aside_at = 0
		else
			alone = math.max(0, alone - 1)
		end
		return kick()
	end
	local text = tostring(reason)
	if text:find("^database quarantined") or text:find("^database commit") or text:find("^database corrupt") then
		if not one then
			put_back(batch)
		end
		flying, trying = nil, nil
		shut_off(reason)
		return kick()
	end
	in_trouble()
	if not Db.wrong(reason) or batch[1].op ~= batch[#batch].op then
		-- It may be in all the same, and only the answer was lost. Tried again one by one, an older balance then
		-- stands in the place of a newer one for a moment: a server killed just then finds the rest in the file.
		keep(batch)
	end
	if not one and batch[1].op ~= batch[#batch].op then
		-- One of them is wrong, or the disk is: find out one operation at a time.
		print(`database: a save failed ({reason}); trying its changes one by one`)
		alone = count_ops(batch)
		put_back(batch)
		flying, trying = nil, nil
		return kick()
	end
	if Db.wrong(reason) then
		flying, trying = nil, nil
		give_up(batch, reason)
		if one then
			step_back(one)
			aside_at = 0
		else
			alone = math.max(0, alone - 1)
		end
		return kick()
	end
	-- Is it this one, or everything?
	db.run("INSERT INTO leonidamp_meta(key, value) VALUES('probe', '1') ON CONFLICT(key) DO UPDATE SET value = '1'", {}, function(_, problem)
		if closed then
			return
		end
		flying, trying = nil, nil
		if problem then
			if one then
				aside_at = now() + delay
			else
				put_back(batch)
			end
			if Db.healthy then
				local kept = keep(unsaved())
				print(`database: CAN'T SAVE ({problem}). Nothing is lost{if kept then "" else " yet"}: trying again every few seconds. Check the {if Db.postgres then "database server" else "disk"}.`)
			end
			Db.healthy = false
			wait_until = now() + delay
			delay = math.min(5, delay * 2)
			return kick(500)
		end
		if one then
			one.tried = true
		else
			alone = math.max(0, alone - 1)
			step_aside(table.move(batch, 1, #batch, 1, {}), groups_of(batch), true)
			print(`database: one change has to wait ({reason}). It is tried again, what follows about the same people waits behind it, and the others are saved.`)
		end
		aside_at = now() + delay
		delay = math.min(10, delay * 2)
		kick()
	end)
end

-- The next one to try of those aside: none that waits for an earlier one. Each has its turn.
local function next_aside()
	local before, open = {}, {}
	for _, one in aside do
		if not meets(one.groups, before) then
			table.insert(open, one)
		end
		for g in one.groups do
			before[g] = true
		end
	end
	aside_turn = aside_turn % #open + 1
	return open[aside_turn]
end

local function send(batch, one)
	flying, trying = batch, one
	for _, e in batch do
		e.sent = true
	end
	db.transaction(statements(batch), function(ok, reason)
		written(batch, ok == true, reason)
	end)
end

-- Leaves only what may be sent now: see the rule in server/unsaved.luau.
local function sure(batch)
	local late = {}
	for _, e in batch do
		if not e.kept and Unsaved.concerns(add_groups(e, {})) then
			table.insert(late, e)
		end
	end
	if #late == 0 or keep(batch) then
		return batch
	end
	-- It can't be kept, so it can't be sent either: aside, until the files are gone or work again.
	local out, i = {}, 1
	while i <= #batch do
		local entries, op = {}, batch[i].op
		while batch[i] and batch[i].op == op do
			table.insert(entries, batch[i])
			i += 1
		end
		local groups, all = groups_of(entries), true
		for _, e in entries do
			all = all and e.kept == true
		end
		if meets(groups, stuck) or (not all and Unsaved.concerns(groups)) then
			step_aside(entries, groups)
			aside_at = math.max(aside_at, now() + 1)
		else
			table.move(entries, 1, #entries, #out + 1, out)
		end
	end
	return out
end

local function kept_and_unsaved()
	local list = {}
	for _, e in unsaved() do
		if e.kept then
			table.insert(list, e)
		end
	end
	return list
end

-- What is in files goes from them once the database has it.
local function look_after_files()
	local oldest = if flying then flying[1] else writes[first]
	if Db.broken or not Db.healthy or (oldest and now() - oldest.at > 1) then
		keep(unsaved())
	elseif #aside > 0 then
		for _, one in aside do
			if not keep(one.entries) then
				break
			end
		end
	end
	if Unsaved.any and not flying then
		local list = kept_and_unsaved()
		if #list == 0 then
			Unsaved.clear()
		else
			Unsaved.tidy(list)
		end
	end
	if waiting_writes() == 0 and not flying then
		alone = 0
	end
	if since and not flying and Db.healthy and #aside == 0 and alone == 0 and not Unsaved.any then
		since, delay, lone, latest = nil, 0.5, {}, {}
	end
end

local function answer_reads()
	-- Reads whose earlier writes are all in.
	local oldest = if flying and not trying then flying[1].seq elseif waiting_writes() > 0 then writes[first].seq else math.huge
	if not since then
		while #reads > 0 and reading < READS and reads[1].after < oldest do
			reading += 1
			table.remove(reads, 1).run()
		end
		return
	end
	local i = 1
	while i <= #reads do
		local r = reads[i]
		local waits = Db.broken ~= nil or (#aside > 0 and (r.about == nil or meets(r.about, stuck)))
		if not waits and r.after < oldest then
			if reading >= READS then
				return
			end
			reading += 1
			table.remove(reads, i).run()
		elseif Db.broken or now() >= r.till then
			-- Not "there is none": we can't say.
			table.remove(reads, i).resolve(nil, "database")
		else
			i += 1
		end
	end
end

pump = function()
	if closed then
		return
	end
	if since and now() >= files_at then
		files_at = now() + 0.25
		look_after_files()
	end
	if Db.broken then
		answer_reads()
		return kick(250)
	end
	if not flying and now() >= wait_until then
		if #aside > 0 and now() >= aside_at then
			local one = next_aside()
			if not Unsaved.concerns(one.groups) or keep(one.entries) then
				aside_at = math.huge -- until it is answered
				send(one.entries, one)
			else
				aside_at = now() + 1
			end
		elseif waiting_writes() > 0 then
			local batch = take(alone > 0)
			if Unsaved.any and #batch > 0 then
				batch = sure(batch)
			end
			if #batch > 0 then
				send(batch)
			end
		end
	end
	answer_reads()
	if since then
		kick(if #reads > 0 or not flying then 100 else 250)
	end
end

local function read(kind: string, sql: string, values, about)
	if not Db.healthy then
		return nil, "database"
	end
	return LeonidaMP.await(function(resolve)
		table.insert(reads, {
			after = last_seq,
			about = about and add_groups({ about = about }, {}),
			till = now() + PATIENCE,
			resolve = resolve,
			run = function()
				db[kind](sql, values or {}, function(result, reason)
					reading -= 1
					if reason then
						print(`database: {reason} in {sql}`)
					end
					kick()
					resolve(result, reason)
				end)
			end,
		})
		kick()
	end)
end

-- These wait for their answer: result, or nil and a reason. `about`: whom it asks about, as with `append`: while
-- a change of theirs can't be saved the answer is nil, "database". Without it that holds for anybody's change.
function Db.all(sql: string, values, about)
	return read("all", sql, values, about)
end
function Db.one(sql: string, values, about)
	if not about and sql:find("FROM leonidamp_inventories WHERE id = ?", 1, true) then
		about = { "inventory:" .. values[1] } -- server/inventory.luau doesn't say it itself
	end
	return read("one", sql, values, about)
end
function Db.scalar(sql: string, values, about)
	return read("scalar", sql, values, about)
end

-- Whether a change of theirs was given up since the start: the database knows less than we do, so
-- nothing it says proves that something was saved. Without `who`: anybody's.
function Db.forgot(who: string?): boolean
	if not who then
		return Db.lost > 0
	end
	return gone[group(who)] == true or gone["*"] == true
end

-- Whether money and things may change: true, or nil and "database". They may as long as a change can still be
-- kept, in the database or in a file; what is only in memory for long would be lost with the server.
function Db.room()
	if waiting_writes() >= Db.most or bytes >= Db.mostBytes then
		return nil, "database"
	end
	if since then
		if not Unsaved.works and (Db.broken or now() - since > 30) then
			return nil, "database"
		end
		if Db.waiting() >= Db.most then
			return nil, "database"
		end
	end
	return true
end

-- What to tell staff: nil, "slow", "broken" or "full", and since when.
function Db.state(): (string?, number?)
	if not Db.room() then
		return "full", since or now()
	end
	return if Db.broken then "broken" elseif since then "slow" else nil, since
end

-- For a value that may be missing: a hole in a list of values would shift the rest.
function Db.maybe(value)
	if value == nil then
		return db.NULL
	end
	return value
end

-- A NULL read back is db.NULL, which is true in an `if`.
function Db.plain(row)
	for k, v in row do
		if v == db.NULL then
			row[k] = nil
		end
	end
	return row
end

function Db.waiting(): number
	local n = waiting_writes() + (flying and not trying and #flying or 0)
	for _, one in aside do
		n += #one.entries
	end
	return n
end

local RUN = "INSERT INTO leonidamp_meta(key, value) VALUES('run', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value"

-- Waits. At start, before anything is read: what the last run couldn't save goes first. False: not now.
function Db.recover(): boolean
	local left, why = Unsaved.read()
	local word, reason = db.scalar.await("SELECT value FROM leonidamp_meta WHERE key = 'run'")
	if reason then
		print("database: " .. tostring(reason))
		return false
	end
	if left and left.closing then
		-- Usually all of it went in while the server was stopping.
		local n
		n, reason = db.scalar.await("SELECT count(*) FROM leonidamp_meta WHERE key LIKE ?", { `kept:{left.closing}:%` })
		if reason then
			print("database: " .. tostring(reason))
			return false
		end
		if n == left.total and Unsaved.clear() then
			left = nil
		end
	end
	local older = left ~= nil and left.run ~= word
	if left and not older then
		-- A version of the core that doesn't know these files may have run since. Each stop leaves its time.
		local text
		text, reason = db.scalar.await("SELECT value FROM leonidamp_meta WHERE key = 'set:resume'")
		if reason then
			print("database: " .. tostring(reason))
			return false
		end
		local ok, resume = pcall(json.decode, text)
		local at = ok and type(resume) == "table" and type(resume.value) == "table" and tonumber(resume.value.at)
		older = at and at > left.at + 5 or false
	end
	if why or older then
		local to = Unsaved.aside()
		print(`database: leonidamp_core/data/unsaved holds changes {if why then `that can't be read ({why})` else "older than what the database has, or of another database"}. NOT saved{if to then `, moved to leonidamp_core/data/{to}` else ""}.`)
		if not to then
			return false
		end
		left = nil
	end
	if left and #left.list == 0 and Unsaved.clear() then
		left = nil
	end
	if not left then
		-- A new word for each start: files that lie about from an earlier one are never taken for ours.
		word = string.format("%x-%s", os.time(), Core.randomCode(10))
		local ok
		ok, reason = db.transaction.await({
			{ query = RUN, values = { word } },
			"DELETE FROM leonidamp_meta WHERE key LIKE 'kept:%'",
		})
		if not ok then
			print("database: " .. tostring(reason))
			return false
		end
		Unsaved.begin(word)
		return true
	end
	Unsaved.begin(word)
	for _, e in left.list do
		depth += 1 -- the numbers it had
		last_seq, last_op = e.seq - 1, e.op
		push(e.key, e.sql, e.values, e.about)
		depth -= 1
	end
	for _, e in writes do
		add_groups(e, {})
	end
	Unsaved.adopt(writes)
	in_trouble()
	return true
end

-- Waits until all of the last run is in: ids go on from what the database says.
function Db.recovered()
	if not Unsaved.any then
		return
	end
	local n, told = count_ops(unsaved()), now()
	print(`database: saving {n} changes the last run couldn't save`)
	while Unsaved.any do
		if now() - told > 30 then
			print("database: nobody can play until those changes are saved. To start without them, stop the server and move leonidamp_core/data/unsaved to another place.")
			told = now()
		end
		LeonidaMP.wait(100)
	end
	print("database: they are saved")
end

-- The resource is stopping: hand over everything now. The platform finishes
-- jobs it has accepted, but calls nobody back. So all of it is kept in a file as well, and each
-- transaction leaves a mark: the next start sees whether one is missing.
function Db.close()
	closed = true
	-- The transaction under way is usually fine; written twice it changes nothing.
	if flying and not trying then
		put_back(flying)
	end
	flying, trying = nil, nil
	local list = unsaved()
	if #list == 0 then
		if Unsaved.any then
			Unsaved.clear()
		end
		return
	end
	local jobs = {}
	if not Db.broken then
		while waiting_writes() > 0 do
			if #jobs == 50 then
				-- More than the platform's queue takes: only last values, then.
				local rest = table.move(writes, first, #writes, 1, {})
				local last = {}
				for i, e in rest do
					last[e.key or i] = i
				end
				writes, first = {}, 1
				for i, e in rest do
					if last[e.key or i] == i then
						table.insert(writes, e)
					end
				end
			end
			local batch = take(false)
			if #batch > 0 then
				table.insert(jobs, batch)
			end
		end
		-- Those aside last: each may take the platform's two seconds, of the ten a server has to stop.
		for _, one in aside do
			table.insert(jobs, one.entries)
		end
	end
	local closing = Core.randomCode(16)
	for _, e in list do
		add_groups(e, {})
	end
	local kept = Unsaved.finish(list, if #jobs > 0 then closing else nil, #jobs)
	if Db.broken or since then
		local n = count_ops(list)
		print(if kept then `database: {n} changes are kept in leonidamp_core/data/unsaved. Those the database doesn't take now, the next start saves.`
			else `database: {n} changes could not be kept in a file. What the database doesn't take now IS LOST.`)
	end
	for i, batch in jobs do
		if kept and i > 60 then
			break -- the platform's queue is full; the next start finds the rest in the file
		end
		local sql = statements(batch)
		if not kept and Unsaved.any then
			-- The files there are end before this: with a new word the next start leaves them alone.
			table.insert(sql, { query = RUN, values = { closing } })
		elseif kept and #sql < 64 then
			table.insert(sql, { query = "INSERT INTO leonidamp_meta(key, value) VALUES(?, '1') ON CONFLICT(key) DO NOTHING", values = { `kept:{closing}:{i}` } })
		end
		db.transaction(sql, function(ok, reason)
			if not ok and reason then
				print("database: a last save failed: " .. tostring(reason))
			end
		end)
	end
end
