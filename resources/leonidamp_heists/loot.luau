-- What is taken reaches the pockets once, whatever stops in between.
--
-- The core keeps pockets and money, we keep who is owed what. A row goes into our database first. Then the core gives
-- it all in one operation, which also writes the row's number on the character (`heistsPaid`). Numbers only go up and
-- one character's rows are given in order: a row is given exactly when the character's number has reached it. So after
-- a crash anywhere, the character itself says what is still owed.
Loot = { ready = false }

local MARK = "heistsPaid"
-- Seconds a given row stays. The core may be unable to save for a long time, and lose the payment in a crash: then
-- this row is all that is left. Given again it never is, as long as the character carries its number.
local KEEP = 30 * 86400
local owed = {} -- citizenid -> {row}, oldest first
local busy = {} -- citizenid -> true while the core is asked
local again = {} -- citizenid -> a new try is on its way
local unsure = {} -- citizenid -> the core never answered: only a fresh character can tell
local last = 0

local function run(sql, values)
	local _, problem = LM.events.await(function(done) db.run(sql, values, done) end)
	if problem then print("database: " .. tostring(problem)) end
	return problem == nil
end
Loot.run = run

local function paid(row)
	if row.paid then return end
	row.paid = true
	local function told(_, problem)
		if problem then print("database: " .. tostring(problem)) end
	end
	db.run("UPDATE leonidamp_heists_owed SET paid_at = ? WHERE id = ?", { os.time(), row.id }, told)
	db.run("DELETE FROM leonidamp_heists_owed WHERE paid_at < ?", { os.time() - KEEP }, told)
end

local function marked(p) return tonumber(p.metadata[MARK]) or 0 end

-- In words: "$400, 2 Jewels".
function Loot.words(row)
	local parts = {}
	if row.money > 0 then table.insert(parts, LM.currency(row.money)) end
	for _, item in row.items do
		local def = LM.sdk.shared.items[item.name]
		table.insert(parts, `{item.count} {def and def.label or item.name}`)
	end
	return table.concat(parts, ", ")
end

-- What this character is still owed first, or nil.
function Loot.waiting(p)
	local rows = owed[p.citizenid]
	return rows and rows[1] or nil
end

-- Waits. Gives a character what it is owed, as far as it fits.
function Loot.settle(p)
	local id = p.citizenid
	if not Loot.ready or busy[id] or not owed[id] then return end
	if unsure[id] and marked(p) < owed[id][1].id then return end
	unsure[id] = nil
	busy[id] = true
	local ok, problem = pcall(function()
		while owed[id] and p.source and LM.players.getPlayer(p.source) == p do
			local row = owed[id][1]
			if marked(p) < row.id then
				local given, why = LM.inventory.exchange(p, {
					give = row.items, money = row.money, account = "dirty", meta = { [MARK] = row.id },
				}, Heist.say("reason", { place = row.place }))
				if not given then
					if why == "timeout" then unsure[id] = true end
					if not row.told then
						row.told = true
						p:notify(Heist.say("held", { what = Loot.words(row) }), "warning", 8000)
					end
					return
				end
				row.paid = nil
				p:notify(Heist.say("taken", { what = Loot.words(row) }), "success")
			end
			table.remove(owed[id], 1)
			if #owed[id] == 0 then owed[id] = nil end
			paid(row)
		end
	end)
	busy[id] = nil
	if not ok then error(problem, 0) end
end

-- Waits. True once it is written down that they get it, or nil when it can't be.
function Loot.give(p, loot, place)
	last = math.max(last + 1, os.time() * 1000, marked(p) + 1)
	local row = { id = last, money = loot.money, items = loot.items, place = place }
	if not run("INSERT INTO leonidamp_heists_owed(id, citizenid, money, items, place) VALUES(?, ?, ?, ?, ?)",
		{ row.id, p.citizenid, row.money, json.encode(row.items), place }) then
		return nil
	end
	owed[p.citizenid] = owed[p.citizenid] or {}
	table.insert(owed[p.citizenid], row)
	Loot.settle(p)
	return true
end

function Loot.load()
	if not run([[CREATE TABLE IF NOT EXISTS leonidamp_heists_owed(id BIGINT PRIMARY KEY, citizenid TEXT NOT NULL,
		money BIGINT NOT NULL, items TEXT NOT NULL, place TEXT NOT NULL, paid_at BIGINT)]], {})
		or not run("DELETE FROM leonidamp_heists_owed WHERE paid_at < ?", { os.time() - KEEP }) then return false end
	local rows = LM.events.await(function(done)
		db.all("SELECT id, citizenid, money, items, place, paid_at FROM leonidamp_heists_owed ORDER BY id", {}, done)
	end)
	if not rows then return false end
	for _, row in rows do
		local ok, items = pcall(json.decode, row.items)
		local id = tonumber(row.id)
		last = math.max(last, id)
		if not ok or type(items) ~= "table" then
			print(`loot {id} can't be read: left as it is`)
			continue
		end
		owed[row.citizenid] = owed[row.citizenid] or {}
		table.insert(owed[row.citizenid], { id = id, money = tonumber(row.money), items = items, place = row.place,
			paid = row.paid_at ~= nil })
	end
	Loot.ready = true
	for _, p in LM.players.getPlayers() do LM.events.thread(Loot.settle, p) end
	return true
end

LM.events.on("playerLoaded", function(p)
	unsure[p.citizenid] = nil
	LM.events.thread(Loot.settle, p)
end)
-- They made room, or spent some: what didn't fit is tried again a moment after the last change.
LM.events.on("playerUpdated", function(p, key)
	local id = p.citizenid
	if (key ~= "items" and key ~= "money") or not owed[id] or again[id] then return end
	again[id] = true
	LM.lifecycle.after(400, function()
		again[id] = nil
		LM.events.thread(Loot.settle, p)
	end)
end)
