-- What stands in the world, and how items get in and out of it.
--
-- Pockets are the core's and objects are ours, in two databases. So a step that changes both is written down first
-- (leonidamp_greenhouse_journal), then the core moves the items and leaves the step's number with the character in the same
-- write (the receipt), and only once the core has that on disk is our object changed and the line taken out, together.
-- A line that is still there after a crash is settled by the receipt: with it the step is finished, without it nothing
-- had happened and the object is as before.
--
-- One step at a time for each character and each object, so one receipt for each character is enough.

Store = { things = {}, idle = {}, loaded = false }
local things = Store.things -- id -> object: {id, kind, type, owner, x, y, z, h, born, tended, batch}; in memory only: pending, lock, step
local idle = Store.idle -- citizen id of an owner -> seconds this server has run without them
local steps = {} -- number of the step -> {id, citizenid, thing, after, state, at}
local stepOf = {} -- citizen id -> their open step
local lastId = 0

local KEY = "leonidamp_greenhouse" -- of the receipt in the character's metadata
local SCHEMA = {
	[[CREATE TABLE IF NOT EXISTS leonidamp_greenhouse_objects(id INTEGER PRIMARY KEY, kind TEXT NOT NULL, type TEXT NOT NULL,
		owner TEXT NOT NULL, x DOUBLE PRECISION NOT NULL, y DOUBLE PRECISION NOT NULL, z DOUBLE PRECISION NOT NULL,
		h DOUBLE PRECISION NOT NULL, born BIGINT NOT NULL, tended BIGINT NOT NULL, batch TEXT)]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_greenhouse_journal(id TEXT PRIMARY KEY, object BIGINT NOT NULL, citizenid TEXT NOT NULL,
		at BIGINT NOT NULL, change TEXT NOT NULL)]],
	"CREATE TABLE IF NOT EXISTS leonidamp_greenhouse_owners(citizenid TEXT PRIMARY KEY, idle BIGINT NOT NULL)",
}
local SAVE = [[INSERT INTO leonidamp_greenhouse_objects(id, kind, type, owner, x, y, z, h, born, tended, batch)
	VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET tended = excluded.tended, batch = excluded.batch]]

-- Waits. Several statements, all or none.
local function write(list): boolean
	local ok, problem = LM.events.await(function(done) db.transaction(list, done) end)
	if ok ~= true then print("database: " .. tostring(problem)) end
	return ok == true
end

local function read(sql: string)
	local rows, problem = LM.events.await(function(done) db.all(sql, {}, done) end)
	if not rows then print("database: " .. tostring(problem)) end
	return rows
end

local function saving(t)
	return { query = SAVE, values = { t.id, t.kind, t.type, t.owner, t.x, t.y, t.z, t.h, t.born, t.tended,
		if t.batch then json.encode(t.batch) else db.NULL } }
end
local function deleting(id: number)
	return { query = "DELETE FROM leonidamp_greenhouse_objects WHERE id = ?", values = { id } }
end

local function known(t): boolean
	return (t.kind == "plant" and Config.species[t.type] ~= nil) or (t.kind == "station" and Config.benches[t.type] ~= nil)
end

local function forget(t)
	if things[t.id] == t then things[t.id] = nil end
	Store.changed()
end

function Store.changed() end -- server.luau looks at the world again

-- An object that isn't there yet: its place is taken while its items are on the way.
function Store.reserve(t)
	lastId += 1
	t.id, t.pending = lastId, true
	things[t.id] = t
	return t
end

function Store.free(t)
	if t.pending then forget(t) end
end

-- Waits. A change without items.
function Store.save(t): boolean
	return write({ saving(t) })
end

-- Waits. Takes objects away without items: {t, ...}, 50 at most.
function Store.remove(list): boolean
	local statements = {}
	for i, t in list do statements[i] = deleting(t.id) end
	if #statements == 0 or not write(statements) then return false end
	for _, t in list do forget(t) end
	return true
end

function Store.busy(citizenid: string): boolean
	return stepOf[citizenid] ~= nil
end

---------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------

-- change = {kind = "create", object = ...}, {kind = "delete"} or {kind = "batch", batch = ... or nil}
local function apply(step)
	local t, change = step.thing, step.change
	if t then
		if change.kind == "create" then
			t.pending = nil
		elseif change.kind == "delete" then
			forget(t)
		else
			t.batch = change.batch
		end
	end
	Store.changed()
end

local function close(step)
	steps[step.id] = nil
	if stepOf[step.citizenid] == step then stepOf[step.citizenid] = nil end
	if step.thing then step.thing.step = nil end
end

local function line(step)
	return { query = "DELETE FROM leonidamp_greenhouse_journal WHERE id = ?", values = { step.id } }
end

-- Waits. The items have moved: ours follows once the core has saved it.
local function finish(step): boolean
	step.state = "done"
	-- The core answers a read only after what it had to write before it is on disk.
	-- So does "not_found": it has looked for the character, who was deleted meanwhile.
	local rows, why = LM.sdk.call("money.history", step.citizenid, "cash", 1)
	if not rows and why ~= "not_found" then return false end
	local list = { line(step) }
	if step.thing then
		table.insert(list, 1, if step.change.kind == "delete" then deleting(step.thing.id) else saving(step.thing))
	end
	if not write(list) then return false end
	close(step)
	return true
end

-- Waits. The items haven't moved.
local function undo(step): boolean
	step.state = "undone"
	if step.thing then Store.free(step.thing) end
	if not write({ line(step) }) then return false end
	close(step)
	return true
end

-- Waits. The items of `deal` for this player and `change` for the object, both or neither. True, or nil and the core's
-- reason, or nil and "unsure": then it is settled later.
function Store.commit(actor, t, deal, change)
	local step = {
		id = `{t.id}-{os.time()}-{math.random(100000, 999999)}`, citizenid = actor.citizenid, thing = t, change = change, state = "open", at = now(),
		settling = true, -- in hand here: Store.settle leaves it alone
	}
	if stepOf[step.citizenid] or t.step then return nil, "busy" end
	steps[step.id], stepOf[step.citizenid], t.step = step, step, step.id
	if change.kind == "create" then
		change.object = { id = t.id, kind = t.kind, type = t.type, owner = t.owner, x = t.x, y = t.y, z = t.z, h = t.h, born = t.born }
	end
	local function done(...)
		step.settling = nil
		return ...
	end
	if not write({ { query = "INSERT INTO leonidamp_greenhouse_journal(id, object, citizenid, at, change) VALUES(?, ?, ?, ?, ?)",
		values = { step.id, t.id, step.citizenid, os.time(), json.encode(change) } } }) then
		undo(step)
		return done(nil, "database")
	end
	deal.meta = { [KEY] = { step = step.id } }
	local ok, why = LM.inventory.exchange(actor, deal, Text.say("journal"))
	if ok then
		apply(step)
		finish(step) -- else Store.settle tries it again
		return done(true)
	elseif why == "timeout" or why == "failed" then
		step.state, step.at = "unsure", now()
		return done(nil, "unsure")
	end
	undo(step)
	return done(nil, why)
end

-- Waits. One step that was left open.
local function settle(step)
	if step.state == "done" then return finish(step) end
	if step.state == "undone" then return undo(step) end
	if step.state ~= "unsure" or now() - step.at < Config.settle then return false end
	local who, why = LM.sdk.call("character.get", step.citizenid)
	if not who and why ~= "not_found" then return false end -- the core can't say yet
	local receipt = who and type(who.metadata) == "table" and who.metadata[KEY]
	if type(receipt) == "table" and receipt.step == step.id then
		apply(step)
		return finish(step)
	end
	return undo(step)
end

function Store.settle()
	for _, step in table.clone(steps) do
		if not step.settling and steps[step.id] == step then
			step.settling = true
			LM.events.thread(function()
				local ok, problem = pcall(settle, step)
				step.settling = nil
				if not ok then error(problem, 0) end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Owners who are away
---------------------------------------------------------------------------

local kept = {} -- citizen id -> what is saved
local visited = {} -- citizen id -> true: they came while the counts were still being read
local KEEP = "INSERT INTO leonidamp_greenhouse_owners(citizenid, idle) VALUES(?, ?) ON CONFLICT(citizenid) DO UPDATE SET idle = excluded.idle"

-- Waits. `passed` more seconds, and who plays now: {[citizen id] = true}. Someone who is back is saved at once, the
-- others when `due`, so a crash only ever counts too little.
function Store.away(passed: number, here, due: boolean)
	local owners, list = {}, {}
	for _, t in things do owners[t.owner] = true end
	for id in owners do
		idle[id] = if here[id] then 0 else (idle[id] or 0) + passed
		local seconds = math.floor(idle[id])
		if kept[id] ~= seconds and (due or (here[id] and (kept[id] or 0) > 0)) then
			table.insert(list, { id = id, seconds = seconds, query = KEEP })
		end
	end
	for id in table.clone(idle) do
		if not owners[id] and due then
			idle[id] = nil
			if kept[id] then
				table.insert(list, { id = id, query = "DELETE FROM leonidamp_greenhouse_owners WHERE citizenid = ?", values = { id } })
			end
		end
	end
	for i = 1, #list, 50 do
		local part, statements = table.move(list, i, math.min(#list, i + 49), 1, {}), {}
		for n, one in part do
			-- As it is now: they may have come back while an earlier part was being written.
			if one.seconds then one.seconds = math.floor(idle[one.id] or 0) end
			statements[n] = { query = one.query, values = one.values or { one.id, one.seconds } }
		end
		if not write(statements) then return end
		for _, one in part do kept[one.id] = one.seconds end
	end
end

-- Waits. They are here, however short: the count starts again, on disk too.
function Store.back(id: string)
	if not Store.loaded then visited[id] = true end
	if (idle[id] or 0) <= 0 then return end
	idle[id] = 0
	if write({ { query = KEEP, values = { id, 0 } } }) then kept[id] = 0 end
end

---------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------

local function decoded(text)
	if type(text) ~= "string" then return nil end
	local ok, value = pcall(json.decode, text)
	return if ok and type(value) == "table" then value else nil
end

local function load()
	for _, sql in SCHEMA do
		if not write({ sql }) then return false end
	end
	local rows, open = read("SELECT * FROM leonidamp_greenhouse_objects"), read("SELECT * FROM leonidamp_greenhouse_journal")
	local owners = read("SELECT * FROM leonidamp_greenhouse_owners")
	if not rows or not open or not owners then return false end
	for _, row in owners do
		kept[row.citizenid] = tonumber(row.idle)
		idle[row.citizenid] = if visited[row.citizenid] then 0 else kept[row.citizenid]
	end
	-- Every row, also of a kind that has left the config: the journal is settled for those too. Players only meet the rest.
	local all = {}
	for _, row in rows do
		local t = { id = tonumber(row.id), kind = row.kind, type = row.type, owner = row.owner, x = row.x, y = row.y, z = row.z, h = row.h,
			born = tonumber(row.born), tended = tonumber(row.tended), batch = decoded(row.batch) }
		lastId = math.max(lastId, t.id)
		all[t.id] = t
		if known(t) then
			things[t.id] = t
		else
			print(`object {t.id}: {t.kind} "{t.type}" isn't in config.luau. It stays in the database.`)
		end
	end
	for _, row in open do
		local change = decoded(row.change)
		local id = tonumber(row.object)
		lastId = math.max(lastId, id)
		if not change then
			print(`journal: {row.id} can't be read. It stays in the database.`)
			continue
		end
		local t = all[id]
		if not t and change.kind == "create" and type(change.object) == "table" then
			t = change.object
			t.tended, t.pending = 0, true
			all[id] = t
			if known(t) then things[id] = t end
		end
		-- Nobody waits for its answer any more: the receipt says what became of it.
		local step = { id = row.id, citizenid = row.citizenid, thing = t, change = change, state = "unsure", at = -math.huge }
		steps[step.id], stepOf[step.citizenid] = step, step
		if t then t.step = step.id end
	end
	return true
end

function Store.start(ready)
	LM.events.thread(function()
		if not load() then return print("Nothing grows until a restart: the database can't be read.") end
		Store.loaded = true
		Store.settle()
		ready()
	end)
end

function Store.open(): number
	local n = 0
	for _ in steps do n += 1 end
	return n
end
