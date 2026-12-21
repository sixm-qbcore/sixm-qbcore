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

local Db = { healthy = true, lost = 0 }
-- SQL in LeonidaMP is written for both. What differs is here and in schema.luau: the order in
-- which rows were added, which SQLite numbers by itself.
Db.postgres = db.dialect == "postgres"
Db.row = if Db.postgres then "seq" else "rowid"
Core.db = Db

local MOST = 60 -- statements in one transaction (the platform's limit is 64)
local READS = 16 -- reads under way at once

local writes = {} -- {seq, op, key?, sql, values}, oldest first
local first = 1 -- where the list begins: taking from the front stays cheap
local reads = {} -- {after, run}
local last_seq, last_op, depth = 0, 0, 0
local flying = nil -- what the transaction under way holds
local reading = 0
local alone = 0 -- after a failure: operations to try one at a time
local wait_until = 0
local kicked, closed = false, false

local pump

local function kick(ms: number?)
	if kicked or closed then
		return
	end
	set_timeout(ms or 0, function()
		kicked = false
		pump()
	end)
	kicked = true
end

local function push(key: string?, sql: string, values)
	-- Reserve the timer before accepting the first write of a group.
	kick()
	if depth == 0 then
		last_op += 1
	end
	last_seq += 1
	table.insert(writes, { seq = last_seq, op = last_op, key = key, sql = sql, values = values })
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

-- `make()` gives the statement that saves the present state of `key`: sql, {values}.
function Db.touch(key: string, make)
	local ok, sql, values = pcall(make)
	if not ok then
		-- One thing that can't be written must not hold up the others.
		Db.lost += 1
		print(`database: {key} can't be saved as it is: {sql}`)
		return
	end
	push(key, sql, values)
end

-- A line added once, such as one of the money journal.
function Db.append(sql: string, values)
	push(nil, sql, values)
end

local function waiting_writes(): number
	return #writes - first + 1
end

-- The next whole operations that fit in one transaction.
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
		for k = i, j - 1 do
			table.insert(batch, writes[k])
		end
		size += more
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
	local all = table.move(writes, first, #writes, #batch + 1, table.clone(batch))
	writes, first = all, 1
end

local function written(batch, ok: boolean, reason: string?)
	if ok then
		if not Db.healthy then
			print("database: saving works again")
		end
		flying, Db.healthy = nil, true
		alone = math.max(0, alone - 1)
		return kick()
	end
	if batch[1].op ~= batch[#batch].op then
		-- One of them is wrong, or the disk is: find out one operation at a time.
		print(`database: a save failed ({reason}); trying its changes one by one`)
		alone = 0
		local op
		for _, e in batch do
			if e.op ~= op then
				op = e.op
				alone += 1
			end
		end
		put_back(batch)
		flying = nil
		return kick()
	end
	-- Is it this one, or everything?
	db.run("INSERT INTO leonidamp_meta(key, value) VALUES('probe', '1') ON CONFLICT(key) DO UPDATE SET value = '1'", {}, function(_, problem)
		flying = nil
		if problem then
			if Db.healthy then
				print(`database: CAN'T SAVE ({problem}). Nothing is lost yet: trying again every 5 seconds. Check the disk.`)
			end
			Db.healthy = false
			put_back(batch)
			wait_until = now() + 5
			return kick(5000)
		end
		Db.lost += 1
		for _, e in batch do
			local shown, text = pcall(json.encode, e.values)
			print(`database: GAVE UP on one change ({reason}): {e.sql} {shown and text or ""}`)
		end
		alone = math.max(0, alone - 1)
		kick()
	end)
end

pump = function()
	if closed then
		return
	end
	if now() < wait_until then
		return kick(1000)
	end
	if not flying and waiting_writes() > 0 then
		local batch = take(alone > 0)
		flying = batch
		db.transaction(statements(batch), function(ok, reason)
			written(batch, ok == true, reason)
		end)
	end
	-- Reads whose earlier writes are all in.
	local oldest = if flying then flying[1].seq elseif waiting_writes() > 0 then writes[first].seq else math.huge
	while #reads > 0 and reading < READS and reads[1].after < oldest do
		reading += 1
		table.remove(reads, 1).run()
	end
end

local function read(kind: string, sql: string, values)
	if not Db.healthy then
		return nil, "database"
	end
	return LeonidaMP.await(function(resolve)
		table.insert(reads, {
			after = last_seq,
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

-- These wait for their answer: result, or nil and a reason.
function Db.all(sql: string, values)
	return read("all", sql, values)
end
function Db.one(sql: string, values)
	return read("one", sql, values)
end
function Db.scalar(sql: string, values)
	return read("scalar", sql, values)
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
	return waiting_writes() + (flying and #flying or 0)
end

-- The resource is stopping: hand over everything now. The platform finishes
-- jobs it has accepted, but calls nobody back.
function Db.close()
	closed = true
	-- The transaction under way is usually fine; written twice it changes nothing.
	if flying then
		put_back(flying)
		flying = nil
	end
	local jobs = 0
	while waiting_writes() > 0 do
		jobs += 1
		if jobs == 50 then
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
		db.transaction(statements(take(false)), function(ok, reason)
			if not ok and reason then
				print("database: a last save failed: " .. tostring(reason))
			end
		end)
	end
end
