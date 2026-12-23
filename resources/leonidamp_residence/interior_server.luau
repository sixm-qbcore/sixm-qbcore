-- Server. Furniture, lamps and the game's own things cleared away. Of "homes interior".
--
-- The truth is here and in our tables: a player's game only says what somebody wants and where they point. Every place is
-- checked against the home's area, every price comes from catalogue.luau, and money moves in deeds.luau only, together
-- with the row it is for (Homes.pay). What costs nothing (moving, lamps, clearing) changes at once and is written within a
-- moment, in order. Each player's game draws the furniture for itself (interior_client.luau): the server places no props.
--
-- A home's furniture is read when the first game near it asks, and forgotten again when nobody is there.

local SET = Config.interior
local CHANNEL = Homes.CHANNEL .. "deco:"
local FURNITURE, PARTS, RATINGS = "leonidamp_residence_furniture", "leonidamp_residence_furniture_parts", "leonidamp_residence_furniture_ratings"
local SCHEMA = {
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_furniture(id BIGINT PRIMARY KEY, home BIGINT NOT NULL, tenure BIGINT NOT NULL,
		item TEXT NOT NULL, placed BIGINT NOT NULL, x DOUBLE PRECISION NOT NULL, y DOUBLE PRECISION NOT NULL, z DOUBLE PRECISION NOT NULL,
		h DOUBLE PRECISION NOT NULL, light BIGINT NOT NULL, paid BIGINT NOT NULL, buyer TEXT NOT NULL)]],
	"CREATE INDEX IF NOT EXISTS leonidamp_residence_furniture_home ON leonidamp_residence_furniture(home)",
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_furniture_parts(home BIGINT NOT NULL, tenure BIGINT NOT NULL, spot TEXT NOT NULL,
		model TEXT NOT NULL, x DOUBLE PRECISION NOT NULL, y DOUBLE PRECISION NOT NULL, z DOUBLE PRECISION NOT NULL, radius DOUBLE PRECISION NOT NULL,
		PRIMARY KEY(home, tenure, spot))]],
	[[CREATE TABLE IF NOT EXISTS leonidamp_residence_furniture_ratings(item TEXT PRIMARY KEY, state TEXT NOT NULL, rate BIGINT NOT NULL,
		lift DOUBLE PRECISION NOT NULL, editor TEXT NOT NULL, at BIGINT NOT NULL)]],
}
local STATES = { on = true, unsold = true, gone = true }
local LIGHT = 122 -- a new lamp: on, neutral, the middle level

local started = false
local kept = {} -- home id -> {tenure, rows = {[id] = piece}, parts = {[spot] = part}, watchers = {[source] = true}, open, reserved, lock}
local loading = {} -- home id -> true
local counts = {} -- home id -> {tenure, n}: pieces standing there, of every home, read or not
local rates = {} -- item id -> {state, rate, lift}
local waiting = {} -- key of a deal -> function(done)
local steps = {} -- player number -> {home, tenure, citizenid, list of functions that take a step back}
local working = {} -- player number -> true: one thing at a time, so a second click is no second sofa
local lastId, lastRev, firstId = 0, 0, math.huge -- firstId: numbers from here on are of this start

---------------------------------------------------------------------------
-- The tables
---------------------------------------------------------------------------

-- Waits.
local function read(sql: string, values: any?)
	local rows, problem = LM.events.await(function(done) db.all(sql, values or {}, done) end)
	if not rows then print("furniture: " .. tostring(problem)) end
	return rows
end
-- Waits. The platform answers at most 1000 rows, and none at all when there are more: a table is read in parts.
-- sql has {after} where the condition of the next part goes; keys: the columns it is ordered by.
local PAGE = 400
local function readAll(sql: string, keys: { string }, values: any?)
	local all, last = {}, nil
	while true do
		local after, bound = "", table.clone(values or {})
		if last then
			-- (a > ?) or (a = ? and b > ?)
			local parts = {}
			for i, column in keys do
				local same = {}
				for n = 1, i - 1 do
					table.insert(same, `{keys[n]} = ?`)
					table.insert(bound, last[keys[n]])
				end
				table.insert(same, `{column} > ?`)
				table.insert(bound, last[column])
				table.insert(parts, `({table.concat(same, " AND ")})`)
			end
			after = `({table.concat(parts, " OR ")})`
		else
			after = "1 = 1"
		end
		local rows = read(`{(sql:gsub("{after}", after))} ORDER BY {table.concat(keys, ", ")} LIMIT {PAGE}`, bound)
		if not rows then return nil end
		table.move(rows, 1, #rows, #all + 1, all)
		if #rows < PAGE then return all end
		last = rows[#rows]
	end
end
local function write(list): boolean
	local ok, problem = LM.events.await(function(done) db.transaction(list, done) end)
	if ok ~= true then print("furniture: " .. tostring(problem)) end
	return ok == true
end

-- What costs nothing is written here, in order. A later change of the same thing takes the place of one that still waits.
local line, placeOf, saving = {}, {}, false
local function renumber()
	placeOf = {}
	for i, s in line do placeOf[s.key] = i end
end
local function save(key: string, query: string, values)
	local at = placeOf[key] or #line + 1
	line[at] = { key = key, query = query, values = values }
	placeOf[key] = at
end
local function nextPart()
	local list = table.move(line, 1, math.min(#line, 50), 1, {})
	line = table.move(line, #list + 1, #line, 1, {})
	renumber()
	return list
end
local function bare(list)
	local out = {}
	for i, s in list do out[i] = { query = s.query, values = s.values } end
	return out
end
-- Waits, until all that was there when it was called is written or has failed.
local function flush()
	while saving do LM.events.wait(20) end
	saving = true
	while #line > 0 do
		local part = nextPart()
		if not write(bare(part)) then
			-- Again later, before what came in meanwhile, but never over a newer value.
			local all = {}
			for _, s in part do if not placeOf[s.key] then table.insert(all, s) end end
			line = table.move(line, 1, #line, #all + 1, all)
			renumber()
			break
		end
	end
	saving = false
end
LM.lifecycle.every(400, function() if #line > 0 and not saving then LM.events.thread(flush) end end)
LM.lifecycle.listen("resource_stopping", function()
	while #line > 0 do db.transaction(bare(nextPart()), function() end) end
end)

local function insert(piece, home: number, tenure: number)
	return { query = `INSERT INTO {FURNITURE}(id, home, tenure, item, placed, x, y, z, h, light, paid, buyer) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		values = { piece.id, home, tenure, piece.item, if piece.placed then 1 else 0, piece.x, piece.y, piece.z, piece.h, piece.light, piece.paid, piece.buyer } }
end
local function keep(piece)
	save("piece" .. piece.id, `UPDATE {FURNITURE} SET placed = ?, x = ?, y = ?, z = ?, h = ?, light = ? WHERE id = ?`,
		{ if piece.placed then 1 else 0, piece.x, piece.y, piece.z, piece.h, piece.light, piece.id })
end

---------------------------------------------------------------------------
-- A home's furniture in memory, and who is told
---------------------------------------------------------------------------

local function newRev(): number
	lastRev += 1
	return lastRev
end

local function standing(home): number
	local c = counts[home.id]
	return if c and c.tenure == home.tenure then c.n else 0
end
local function count(id: number, tenure: number, by: number)
	local c = counts[id]
	if not c or c.tenure ~= tenure then
		c = { tenure = tenure, n = 0 }
		counts[id] = c
	end
	c.n += by
end

-- Waits the first time. nil: no such home, or the tables can't be read.
local function load(id: number)
	while loading[id] do LM.events.wait(20) end
	local home = Homes.get(id)
	if not started or not home then return nil end
	local box, tenure = kept[id], home.tenure
	if box and box.tenure == tenure then return box end
	loading[id] = true
	local ok, result = pcall(function()
		flush()
		local rows = readAll("SELECT * FROM " .. FURNITURE .. " WHERE home = ? AND tenure = ? AND {after}", { "id" }, { id, tenure })
		local parts = readAll("SELECT * FROM " .. PARTS .. " WHERE home = ? AND tenure = ? AND {after}", { "spot" }, { id, tenure })
		if not rows or not parts then return nil end
		local new = { tenure = tenure, rows = {}, parts = {}, watchers = box and box.watchers or {}, open = 0, reserved = 0 }
		local n = 0
		for _, row in rows do
			local piece = { id = tonumber(row.id), item = row.item, placed = tonumber(row.placed) == 1, x = row.x, y = row.y, z = row.z, h = row.h,
				light = tonumber(row.light), paid = tonumber(row.paid), buyer = row.buyer, rev = newRev() }
			new.rows[piece.id] = piece
			if piece.placed then n += 1 end
		end
		for _, row in parts do
			new.parts[row.spot] = { spot = row.spot, model = row.model, x = row.x, y = row.y, z = row.z, radius = row.radius }
		end
		counts[id] = { tenure = tenure, n = n }
		return new
	end)
	loading[id] = nil
	if not ok then error(result, 0) end
	if result then kept[id] = result end
	return result
end

local function packed(piece)
	return { piece.id, piece.item, piece.x, piece.y, piece.z, piece.h, piece.light }
end
local function packedPart(part)
	return { part.spot, part.model, part.x, part.y, part.z, part.radius }
end
local function tell(id: number, box, what: string, ...)
	for source in box.watchers do LM.network.send(source, CHANNEL .. what, id, ...) end
end

local PART = 60 -- rows in one message
local function sendAll(source: number, id: number, box)
	local rows, parts = {}, {}
	for _, piece in box.rows do if piece.placed then table.insert(rows, packed(piece)) end end
	for _, part in box.parts do table.insert(parts, packedPart(part)) end
	for i = 1, math.max(1, #rows, #parts), PART do
		LM.network.send(source, CHANNEL .. "home", id, box.tenure, i == 1,
			table.move(rows, i, math.min(#rows, i + PART - 1), 1, {}), table.move(parts, i, math.min(#parts, i + PART - 1), 1, {}))
	end
end

local function where(source: number)
	local at = player(source)
	return at and at.zone == 0 and at.pos or nil
end
-- With room for a game that looks a moment earlier or later than the server.
local function hears(source: number, home): boolean
	local pos = where(source)
	return pos ~= nil and home.inside ~= nil and Catalogue.away(home.inside, pos) <= SET.show + 40
end

LM.network.limit(CHANNEL .. "want", 40, 5000)
LM.network.limit(CHANNEL .. "drop", 60, 5000)
LM.network.limit(CHANNEL .. "hello", 4, 10000)
LM.network.listen(CHANNEL .. "want", function(source, id)
	local home = type(id) == "number" and Homes.get(id)
	if not started or not home or not hears(source, home) then return end
	LM.events.thread(function()
		local box = load(id)
		if not box or not player(source) then return end
		box.watchers[source] = true
		sendAll(source, id, box)
	end)
end)
LM.network.listen(CHANNEL .. "drop", function(source, id)
	local box = type(id) == "number" and kept[id]
	if box then box.watchers[source] = nil end
end)

local function allRates()
	local list = {}
	for id, r in rates do table.insert(list, { id, r.state, r.rate, r.lift }) end
	return list
end
LM.network.listen(CHANNEL .. "hello", function(source)
	LM.network.send(source, CHANNEL .. "setup", { show = SET.show, most = SET.most, lights = if SET.lamps then SET.lights else 0,
		biggest = SET.biggest, around = SET.around, reach = SET.reach }, allRates())
end)

local function forget(source: number)
	steps[source], working[source] = nil, nil
	for _, box in kept do box.watchers[source] = nil end
end
LM.lifecycle.listen("player_left", function(p) forget(p.id) end)
LM.lifecycle.listen("player_joined", function(p) forget(p.id) end)

-- Nobody there and nothing on its way: out of memory. Whoever walked on without saying so is no watcher any more.
LM.lifecycle.every(30000, function()
	if saving or #line > 0 then return end
	for id, box in table.clone(kept) do
		local home = Homes.get(id)
		for source in table.clone(box.watchers) do
			if not home or not hears(source, home) then box.watchers[source] = nil end
		end
		if next(box.watchers) == nil and box.open == 0 and not loading[id] then kept[id] = nil end
	end
end)

---------------------------------------------------------------------------
-- Checks
---------------------------------------------------------------------------

local function number(n: any): boolean return type(n) == "number" and n == n and math.abs(n) <= 100000 end
local function round(n: number, parts: number): number return math.floor(n * parts + 0.5) / parts end
local function near(a, b, metres: number): boolean return LeonidaMP.distance(a, b) <= metres end

-- The home, when `p` stands in it and may use `right` there now. Asked again after every wait.
local function allowed(p, id: any, right: string)
	if not started or not Homes.ready() then return nil, "not_ready" end
	if not p.source then return nil, "deco_unable" end
	local home = type(id) == "number" and Homes.get(id)
	if not home then return nil, "deco_home" end
	if not home.inside then return nil, "deco_area" end
	if not Homes.able(p) then return nil, "deco_unable" end
	if not Homes.can(p, home, right) then return nil, "deco_right" end
	local here = Homes.current(p.source)
	if not here or here.id ~= id then return nil, "deco_inside" end
	return home
end

-- Where a piece of `item` may stand. `self`: the piece that moves.
local function spotOf(p, home, box, item: string, raw: any, self)
	if not Homes.point(raw) or not number(raw.h) then return nil, "deco_spot" end
	local at = { x = round(raw.x, 1000), y = round(raw.y, 1000), z = round(raw.z, 1000), h = round(raw.h % 360, 10) % 360 }
	if not Homes.isInside(home.inside, at) then return nil, "deco_outside" end
	local me = where(p.source)
	if not me or not near(me, at, SET.reach) then return nil, "deco_far" end
	for _, door in home.doors do
		if item ~= "light_point" and math.abs(door.z - at.z) < 2 and math.sqrt((door.x - at.x) ^ 2 + (door.y - at.y) ^ 2) < SET.doorway then
			return nil, "deco_door"
		end
	end
	for _, other in box.rows do
		if other ~= self and other.placed and other.item == item and near(other, at, SET.gap) then return nil, "deco_close" end
	end
	return at
end

local function room(home, box): (boolean?, string?)
	if standing(home) + box.reserved >= SET.placed then return nil, "deco_full" end
	local street, door = 0, home.doors[1]
	for _, other in Homes.all() do
		if other.id == home.id or (door and other.doors[1] and near(other.doors[1], door, SET.street.radius)) then street += standing(other) end
	end
	if street + box.reserved >= SET.street.limit then return nil, "deco_street" end
	return true
end
local function storeRoom(box, more: number?): (boolean?, string?)
	local n = 0
	for _, piece in box.rows do if not piece.placed then n += 1 end end
	if n + box.reserved + (more or 1) > SET.stored then return nil, "deco_store_full" end
	return true
end
-- May it stand (or be stored) there, as it did before a step that is taken back?
local function fits(home, box, piece): (boolean?, string?)
	if not piece.placed then return storeRoom(box) end
	if not Homes.isInside(home.inside, piece) then return nil, "deco_outside" end
	if piece.item == "light_point" then
		local n = 0
		for _, other in box.rows do if other.placed and other.item == piece.item then n += 1 end end
		if n >= SET.points then return nil, "deco_points_full" end
	end
	return room(home, box)
end

local function maySell(p, home, piece): boolean
	return piece.buyer == p.citizenid or Homes.can(p, home, "own")
end
local function worth(home, piece): number
	-- A model that staff took out of the game brings back all that was paid.
	if rates[piece.item] and rates[piece.item].state == "gone" then return piece.paid end
	return math.floor(piece.paid * SET.sellShare * (if Homes.dust then Homes.dust(home) else 1))
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------

-- Who works at a bench that moves or goes stops: nothing was taken from them yet.
local function benchId(id: number, piece): string return `home:{id}:{piece.id}` end
local function shut(id: number, piece, source: number?)
	local item = Catalogue.items[piece.item]
	if item and item.bench then pcall(call, "leonidamp_craftbench", "shut", benchId(id, piece), source) end
end

-- Everything that isn't money goes through here: `to` = any of {placed, x, y, z, h, light}. Gives back what was before.
local function change(id: number, box, piece, to, rev: number?)
	local before = { item = piece.item, placed = piece.placed, x = piece.x, y = piece.y, z = piece.z, h = piece.h, light = piece.light }
	for k, v in to do piece[k] = v end
	piece.rev = rev or newRev()
	if before.placed ~= piece.placed then count(id, box.tenure, if piece.placed then 1 else -1) end
	keep(piece)
	if before.placed and to.light == nil then shut(id, piece) end
	if piece.placed then tell(id, box, "put", packed(piece)) elseif before.placed then tell(id, box, "gone", piece.id) end
	return before
end

local function add(id: number, box, piece)
	box.rows[piece.id] = piece
	if piece.placed then
		count(id, box.tenure, 1)
		tell(id, box, "put", packed(piece))
	end
end
local function take(id: number, box, piece)
	box.rows[piece.id] = nil
	if piece.placed then
		shut(id, piece)
		count(id, box.tenure, -1)
		tell(id, box, "gone", piece.id)
	end
end

-- back(p, home, box) -> true, or nil and why. It may wait.
local function remember(p, home, back)
	if not p.source then return end
	local mine = steps[p.source]
	if not mine or mine.home ~= home.id or mine.tenure ~= home.tenure or mine.citizenid ~= p.citizenid then
		mine = { home = home.id, tenure = home.tenure, citizenid = p.citizenid, list = {} }
		steps[p.source] = mine
	end
	table.insert(mine.list, back)
	if #mine.list > SET.undo then table.remove(mine.list, 1) end
end
-- A step on one piece. Going back gives it its old number of the change too, so the step before it can follow.
local function rememberChange(p, home, piece, before, old: number)
	local rev = piece.rev
	remember(p, home, function(_, home2, box)
		if box.rows[piece.id] ~= piece or piece.rev ~= rev then return nil, "deco_changed" end
		if before.placed ~= piece.placed then
			local ok, why = fits(home2, box, before)
			if not ok then return nil, why end
		elseif before.placed and not Homes.isInside(home2.inside, before) then
			return nil, "deco_outside"
		end
		change(home2.id, box, piece, before, old)
		return true
	end)
end

-- Waits. Money and rows, both or neither. done(true or false) runs once it is certain, which may be after this returned
-- nil, "unsure". items = {take = {{name, count}}} or {give = ...}: things made, in the same deal.
local function deal(p, home, box, amount: number, changes, done, items: any?)
	if items and not Homes.itemDeals then
		done(false)
		return nil, "deco_not_now"
	end
	lastId += 1
	local key = `deco:{home.id}:{lastId}`
	box.open += 1
	waiting[key] = function(ok: boolean)
		waiting[key] = nil
		box.open -= 1
		done(ok)
	end
	local called, ok, why = pcall(Homes.pay, p, home.id, amount, key, changes, items)
	if not called then
		print("furniture: " .. tostring(ok))
		ok, why = nil, "unsure" -- it may have got through: Homes says so later
	end
	if ok then
		if waiting[key] then waiting[key](true) end
		return true
	end
	if why ~= "unsure" and waiting[key] then waiting[key](false) end
	return nil, why or "failed"
end
Homes.hook("settled", function(key, ok)
	if type(key) ~= "string" then return end
	if waiting[key] then return waiting[key](ok == true) end
	-- A deal of before a restart: read again what became of it. A sale of now comes here too, but is done already.
	local home, deal_ = key:match("^deco:(%d+):(%d+)$")
	local id = tonumber(home)
	local box = id and tonumber(deal_) < firstId and kept[id]
	if not box or box.open > 0 then return end
	box.tenure = -1
	local new = load(id)
	for source in new and new.watchers or {} do sendAll(source, id, new) end
end)

-- The thing from the pockets that a piece is, for a deal.
local function thing(piece)
	local item = Catalogue.items[piece.item]
	return item and item.fromItem and { { name = item.fromItem, count = 1 } } or nil
end
-- Waits. The buyer pays, the home has them: at most 20.
local function buy(p, home, box, list, price: number, after: (() -> ())?)
	local rows = {}
	for i, piece in list do rows[i] = insert(piece, home.id, box.tenure) end
	box.reserved += #list
	return deal(p, home, box, price, rows, function(ok)
		box.reserved -= #list
		if not ok or kept[home.id] ~= box then return end
		for _, piece in list do add(home.id, box, piece) end
		if after then after() end
	end, thing(list[1]) and { take = thing(list[1]) })
end
-- Waits.
local function sell(p, home, box, list, price: number, after: (() -> ())?)
	local gone = {}
	for i, piece in list do
		piece.lock = true
		gone[i] = { query = `DELETE FROM {FURNITURE} WHERE id = ?`, values = { piece.id } }
	end
	local function done(ok)
		for _, piece in list do
			piece.lock = nil
			if ok and box.rows[piece.id] == piece then take(home.id, box, piece) end
		end
		if not ok then return end
		if after then after() end
	end
	local back = thing(list[1])
	if price > 0 or back then return deal(p, home, box, -price, gone, done, back and { give = back }) end
	local ok = write(gone)
	done(ok)
	return ok or nil, "failed"
end

---------------------------------------------------------------------------
-- What a player's game may ask
---------------------------------------------------------------------------

-- What the panel shows: the answer to everything that somebody with the right to decorate does.
local function view(p, home, box)
	local pieces, placed, stored, parts = {}, 0, 0, {}
	for _, piece in box.rows do
		if piece.placed then placed += 1 else stored += 1 end
		table.insert(pieces, { piece.id, piece.item, if piece.placed then 1 else 0, piece.light, if maySell(p, home, piece) then worth(home, piece) else -1 })
	end
	table.sort(pieces, function(a, b) return a[1] < b[1] end)
	for spot in box.parts do table.insert(parts, spot) end
	local mine, made = steps[p.source], {}
	for i, one in Catalogue.made do made[i] = { one.id, LM.inventory.itemCount(p, one.fromItem) or 0 } end
	return {
		made = made, home = home.id, name = if (home.label or "") ~= "" then home.label else home.name, pieces = pieces, placed = placed, stored = stored, parts = parts,
		most = { SET.placed, SET.stored, SET.parts, SET.points }, money = p:getMoney(Config.account), account = Config.account, own = Homes.can(p, home, "own"),
		undo = if mine and mine.home == home.id and mine.tenure == home.tenure and mine.citizenid == p.citizenid then #mine.list else 0,
	}
end

-- fn(p, home, box, ...) -> true, or nil and why. It may wait; what it uses after that it looks up again.
local function answer(name: string, right: string, fn)
	LM.events.registerCallback("deco_" .. name, function(p, id, ...)
		local source = p.source
		if not source or working[source] then return nil, "busy" end
		local first, no = allowed(p, id, right)
		if not first then return nil, no end
		working[source] = true
		local ok, done, problem = pcall(function(...)
			local box = load(id)
			local home, why = allowed(p, id, right) -- it may have waited
			if not home then return nil, why end
			if not box or box.tenure ~= home.tenure then return nil, "failed" end
			if box.lock then return nil, "busy" end
			return fn(p, home, box, ...)
		end, ...)
		working[source] = nil
		if not ok then error(done, 0) end
		if not done then return nil, problem or "failed" end
		local home, box = Homes.get(id), kept[id]
		return if p.source and home and box and Homes.can(p, home, "decorate") then view(p, home, box) else true
	end)
end

local function pieceOf(box, pid: any)
	local piece = type(pid) == "number" and box.rows[pid]
	if not piece then return nil, "deco_piece" end
	if piece.lock then return nil, "busy" end
	return piece
end

answer("open", "decorate", function() return true end)

-- spot nil: into the store, `n` of them. expected: the price of one that the player was shown.
answer("buy", "decorate", function(p, home, box, name, spot, expected, n)
	local item = type(name) == "string" and Catalogue.items[name]
	if not item or (rates[name] and rates[name].state ~= "on") then return nil, "deco_unsold" end
	if expected ~= item.price then return nil, "price_changed" end
	if n == nil then n = 1 end
	if type(n) ~= "number" or n % 1 ~= 0 or n < 1 or n > 10 or (n > 1 and (spot ~= nil or item.fromItem ~= nil)) then return nil, "deco_spot" end
	local at, why = { x = 0, y = 0, z = 0, h = 0 }, nil
	if spot ~= nil then
		at, why = spotOf(p, home, box, name, spot)
		if not at then return nil, why end
	end
	local list = {}
	for i = 1, n do
		lastId += 1
		list[i] = { id = lastId, item = name, placed = spot ~= nil, x = at.x, y = at.y, z = at.z, h = at.h,
			light = if item.lamp then LIGHT else 0, paid = item.price, buyer = p.citizenid, rev = newRev() }
	end
	local ok, no
	if spot ~= nil then ok, no = fits(home, box, list[1]) else ok, no = storeRoom(box, n) end
	if not ok then return nil, no end
	return buy(p, home, box, list, item.price * n, function()
		local revs = {}
		for i, piece in list do revs[i] = piece.rev end
		remember(p, home, function(p2, home2, box2)
			for i, piece in list do
				if box2.rows[piece.id] ~= piece or piece.rev ~= revs[i] then return nil, "deco_changed" end
				if piece.lock then return nil, "busy" end
			end
			return sell(p2, home2, box2, list, item.price * n) -- taken back at once: all of the money
		end)
	end)
end)

-- To another place, or out of the store.
answer("move", "decorate", function(p, home, box, pid, spot)
	local piece, why = pieceOf(box, pid)
	if not piece then return nil, why end
	local at, no = spotOf(p, home, box, piece.item, spot, piece)
	if not at then return nil, no end
	at.placed = true
	if not piece.placed then
		at.item = piece.item
		local ok, full = fits(home, box, at)
		if not ok then return nil, full end
		at.item = nil
	end
	local old = piece.rev
	rememberChange(p, home, piece, change(home.id, box, piece, at), old)
	return true
end)

answer("store", "decorate", function(p, home, box, pid)
	local piece, why = pieceOf(box, pid)
	if not piece then return nil, why end
	if not piece.placed then return true end
	local ok, full = storeRoom(box)
	if not ok then return nil, full end
	local old = piece.rev
	rememberChange(p, home, piece, change(home.id, box, piece, { placed = false }), old)
	return true
end)

answer("sell", "decorate", function(p, home, box, pid, expected)
	local piece, why = pieceOf(box, pid)
	if not piece then return nil, why end
	if not maySell(p, home, piece) then return nil, "deco_not_yours" end
	local price = worth(home, piece)
	if expected ~= price then return nil, "price_changed" end
	return sell(p, home, box, { piece }, price, function()
		remember(p, home, function(p2, home2, box2)
			if box2.rows[pid] then return nil, "deco_changed" end
			local ok, no = fits(home2, box2, piece)
			if not ok then return nil, no end
			-- Back for what it brought. It stays what it was, with its number.
			if price > 0 or thing(piece) then return buy(p2, home2, box2, { piece }, price) end
			if not write({ insert(piece, home2.id, box2.tenure) }) then return nil, "failed" end
			add(home2.id, box2, piece)
			return true
		end)
	end)
end)

-- Everything at once, for who moves out. There is no way back from this one.
answer("sell_all", "own", function(p, home, box, expected)
	local sum, n = 0, 0
	for _, piece in box.rows do
		if piece.lock then return nil, "busy" end
		if thing(piece) then continue end -- made by hand: it isn't sold, one takes it down
		sum += worth(home, piece)
		n += 1
	end
	if box.reserved > 0 then return nil, "busy" end
	if n == 0 then return nil, "deco_piece" end
	if expected ~= sum then return nil, "price_changed" end
	box.lock = true
	local gone = { { query = `DELETE FROM {FURNITURE} WHERE home = ? AND tenure = ?`, values = { home.id, box.tenure } } }
	for _, made in Catalogue.made do
		gone[1].query ..= " AND item <> ?"
		table.insert(gone[1].values, made.id)
	end
	local function done(ok)
		box.lock = nil
		if not ok then return end
		for _, piece in table.clone(box.rows) do if not thing(piece) then take(home.id, box, piece) end end
		for source, mine in table.clone(steps) do if mine.home == home.id then steps[source] = nil end end
	end
	if sum > 0 then return deal(p, home, box, -sum, gone, done) end
	local ok = write(gone)
	done(ok)
	return ok or nil, "failed"
end)

-- Who may come in may switch a lamp. Its colour and level are decorating.
answer("light", "enter", function(p, home, box, pid, code)
	local piece, why = pieceOf(box, pid)
	if not piece then return nil, why end
	local item = Catalogue.items[piece.item]
	if not SET.lamps or not item or not item.lamp or Catalogue.light(code) == nil then return nil, "deco_lamp" end
	if not piece.placed then return nil, "deco_piece" end
	local at = where(p.source)
	if not at or not near(at, piece, SET.reach) then return nil, "deco_far" end
	local decorates = Homes.can(p, home, "decorate")
	if not decorates and code % 100 ~= piece.light % 100 then return nil, "deco_right" end
	if code == piece.light then return true end
	local old = piece.rev
	local before = change(home.id, box, piece, { light = code })
	if decorates then rememberChange(p, home, piece, before, old) end
	return true
end)

-- Work at a bench that stands at home. The right is looked at here, the rest (near, hands, down) by leonidamp_craftbench.
answer("work", "enter", function(p, home, box, pid)
	local piece, why = pieceOf(box, pid)
	if not piece then return nil, why end
	local item = Catalogue.items[piece.item]
	if not item or not item.bench then return nil, "deco_piece" end
	if not piece.placed then return nil, "deco_piece" end
	local ok, no = call("leonidamp_craftbench", "open", p.source, { kind = item.bench, x = piece.x, y = piece.y, z = piece.z, id = benchId(home.id, piece),
		title = Homes.say("deco_item_" .. piece.item) })
	if ok then return true end
	return nil, if no == "too_far" then "deco_far" elseif no == "unable" then "deco_unable" else "deco_not_now"
end)
-- Whoever lost the key stops working there.
Homes.hook("keys", function(home)
	-- By the server's own list of who is near, not by whose game asked for the furniture.
	local box = kept[home.id]
	for _, source in box and Homes.near(home) or {} do
		local p = LM.player(source)
		if p and Homes.can(p, home, "enter") then continue end
		for _, piece in box.rows do if piece.placed then shut(home.id, piece, source) end end
	end
end)

-- Every lamp of the home at once.
answer("lights", "enter", function(p, home, box, on)
	if type(on) ~= "boolean" or not SET.lamps then return nil, "deco_lamp" end
	for _, piece in box.rows do
		local item = Catalogue.items[piece.item]
		if piece.placed and not piece.lock and item and item.lamp and (piece.light >= 100) ~= on then
			change(home.id, box, piece, { light = piece.light % 100 + (if on then 100 else 0) })
		end
	end
	return true
end)

local function hidePart(home, box, part)
	box.parts[part.spot] = part
	save(`part{home.id}|{box.tenure}|{part.spot}`,
		`INSERT INTO {PARTS}(home, tenure, spot, model, x, y, z, radius) VALUES(?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(home, tenure, spot) DO NOTHING`,
		{ home.id, box.tenure, part.spot, part.model, part.x, part.y, part.z, part.radius })
end
local function showPart(home, box, spot: string)
	box.parts[spot] = nil
	save(`part{home.id}|{box.tenure}|{spot}`, `DELETE FROM {PARTS} WHERE home = ? AND tenure = ? AND spot = ?`, { home.id, box.tenure, spot })
end
local function tellParts(home, box, hidden, shown)
	local list = {}
	for i, part in hidden do list[i] = packedPart(part) end
	tell(home.id, box, "parts", list, shown)
end
local function hiddenParts(box): number
	local n = 0
	for _ in box.parts do n += 1 end
	return n
end

-- Things of the game itself, {{model, x, y, z}, ...}: gone for everyone near. The server can't see the game's map, so what
-- it checks is the place; each player's game besides leaves alone what is as big as a wall (Config.interior.biggest).
answer("hide", "decorate", function(p, home, box, list)
	if type(list) ~= "table" or #list == 0 or #list > 60 then return nil, "deco_nothing" end
	local at, n, new, why = where(p.source), hiddenParts(box), {}, "deco_nothing"
	for _, raw in list do
		local model = type(raw) == "table" and type(raw.model) == "string" and raw.model:lower()
		if not model or not Homes.point(raw) or #model ~= 18 or not model:match("^0x%x+$") or not model:match("[1-9a-f]", 3) then continue end
		local part = { model = model, x = round(raw.x, 100), y = round(raw.y, 100), z = round(raw.z, 100), radius = 0.25 }
		if not Homes.isInside(home.inside, part) then
			why = "deco_outside"
			continue
		elseif not at or not near(at, part, SET.reach) then
			why = "deco_far"
			continue
		end
		part.spot = string.format("%s|%.2f|%.2f|%.2f", model:sub(3), part.x, part.y, part.z)
		if box.parts[part.spot] then continue end
		if n >= SET.parts then
			why = "deco_parts_full"
			break
		end
		n += 1
		hidePart(home, box, part)
		table.insert(new, part)
	end
	if #new == 0 then return nil, why end
	tellParts(home, box, new, {})
	remember(p, home, function(_, home2, box2)
		local back = {}
		for _, part in new do
			if box2.parts[part.spot] then
				showPart(home2, box2, part.spot)
				table.insert(back, part.spot)
			end
		end
		tellParts(home2, box2, {}, back)
		return true
	end)
	return true
end)

-- One of them back by its spot, all of a kind by {kind = model}, or all of them.
answer("show", "decorate", function(p, home, box, spot)
	local back, gone = {}, {}
	local kind = type(spot) == "table" and type(spot.kind) == "string" and spot.kind
	for key, part in table.clone(box.parts) do
		if spot == nil or spot == key or (kind and part.model == "0x" .. kind) then
			showPart(home, box, key)
			table.insert(back, part)
			table.insert(gone, key)
		end
	end
	if #back == 0 then return nil, "deco_nothing" end
	tellParts(home, box, {}, gone)
	remember(p, home, function(_, home2, box2)
		if hiddenParts(box2) + #back > SET.parts then return nil, "deco_parts_full" end
		for _, part in back do hidePart(home2, box2, part) end
		tellParts(home2, box2, back, {})
		return true
	end)
	return true
end)

answer("undo", "decorate", function(p, home, box)
	local mine = steps[p.source]
	if not mine or mine.home ~= home.id or mine.tenure ~= home.tenure or mine.citizenid ~= p.citizenid or #mine.list == 0 then
		return nil, "deco_no_undo"
	end
	local back = table.remove(mine.list)
	local ok, why = back(p, home, box)
	-- What can't work any more goes; what only lacked room, money or a moment can be tried again.
	if not ok and why ~= "deco_changed" and why ~= "unsure" and steps[p.source] == mine then table.insert(mine.list, back) end
	return ok, why
end)

---------------------------------------------------------------------------
-- When a home changes hands
---------------------------------------------------------------------------

local function empty(id: number, tenure: number)
	local box = kept[id]
	if box and box.tenure <= tenure then
		for _, piece in box.rows do if piece.placed then shut(id, piece) end end
		kept[id] = nil
		tell(id, box, "off")
	end
	if counts[id] and counts[id].tenure <= tenure then counts[id] = nil end
	for source, mine in table.clone(steps) do
		if mine.home == id and mine.tenure <= tenure then steps[source] = nil end
	end
	save(`end{id}|{tenure}`, `DELETE FROM {FURNITURE} WHERE home = ? AND tenure <= ?`, { id, tenure })
	save(`endparts{id}|{tenure}`, `DELETE FROM {PARTS} WHERE home = ? AND tenure <= ?`, { id, tenure })
end
Homes.hook("released", empty)
Homes.hook("removed", function(id) empty(id, 2 ^ 52) end)
Homes.hook("left", function(p) if p and p.source then steps[p.source] = nil end end)

-- Up to eight places on the floor beside its furniture, {x, y, z, h} looking at the piece: where the cleaner works. Only of a
-- home that is in memory, as those with somebody near are.
function Homes.floorSpots(home)
	local box, list = kept[home.id], {}
	if not box or box.tenure ~= home.tenure or not home.inside then return list end
	local rows = {}
	for _, piece in box.rows do
		local item = Catalogue.items[piece.item]
		if piece.placed and item and item.model and not item.on then table.insert(rows, piece) end
	end
	table.sort(rows, function(a, b) return a.id < b.id end)
	for _, piece in rows do
		-- In front of it, or behind when that is outside.
		for _, ahead in { 1, -1 } do
			local h = math.rad(piece.h)
			local at = { x = piece.x - math.sin(h) * ahead, y = piece.y + math.cos(h) * ahead, z = piece.z, h = if ahead == 1 then (piece.h + 180) % 360 else piece.h }
			local free = Homes.isInside(home.inside, at)
			for _, other in list do free = free and not near(other, at, 1.5) end
			if free then
				table.insert(list, at)
				break
			end
		end
		if #list >= 8 then break end
	end
	return list
end

-- Waits. What selling everything in it would bring now; 0 while it can't be read.
function Homes.furnitureWorth(home): number
	local box, sum = load(home.id), 0
	for _, piece in box and box.rows or {} do sum += worth(home, piece) end
	return sum
end
-- Waits. For the page of the home: {pieces (that stand there), worth (of all), clean}. What can't be read is missing.
function Homes.summaryOf(home)
	local box = load(home.id)
	return { pieces = box and standing(home), worth = box and Homes.furnitureWorth(home), clean = if Homes.clean then Homes.clean(home) else nil }
end

---------------------------------------------------------------------------
-- Staff try the models in the game
---------------------------------------------------------------------------

-- rate: 0 not looked at, 1 good, 2 bad. lift: metres added to the height at which it is put down.
LM.events.registerCallback("deco_rate", function(p, name, raw)
	if not Homes.staff(p) then return nil, "deco_right" end
	if not started then return nil, "not_ready" end
	if type(name) ~= "string" or not Catalogue.items[name] or type(raw) ~= "table" or not STATES[raw.state]
		or (raw.rate ~= 0 and raw.rate ~= 1 and raw.rate ~= 2) or not number(raw.lift) or math.abs(raw.lift) > 3 then return nil, "deco_spot" end
	local r = { state = raw.state, rate = raw.rate, lift = round(raw.lift, 100) }
	rates[name] = r
	save("rate" .. name, `INSERT INTO {RATINGS}(item, state, rate, lift, editor, at) VALUES(?, ?, ?, ?, ?, ?) `
		.. "ON CONFLICT(item) DO UPDATE SET state = excluded.state, rate = excluded.rate, lift = excluded.lift, editor = excluded.editor, at = excluded.at",
		{ name, r.state, r.rate, r.lift, p.citizenid, os.time() })
	LM.network.send(-1, CHANNEL .. "rates", { { name, r.state, r.rate, r.lift } })
	return true
end)
LM.events.registerCommand("furniture", { playersOnly = true, permission = Config.staff or "admin.homes", help = function() return Homes.say("deco_try_help") end }, function(ctx)
	LM.network.send(ctx.player.source, CHANNEL .. "try")
end)

LM.events.registerCommand("decorate", { playersOnly = true, help = function() return Homes.say("deco_help") end }, function(ctx)
	local home = Homes.current(ctx.player.source)
	if not home then return ctx.reply(Homes.why("deco_inside")) end
	LM.network.send(ctx.player.source, CHANNEL .. "start", home.id)
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

Homes.hook("ready", function()
	if started then return end
	for _, sql in SCHEMA do
		if not write({ sql }) then return print("No furniture until a restart: the tables can't be made.") end
	end
	local groups = readAll("SELECT home, tenure, SUM(placed) AS standing, MAX(id) AS newest FROM " .. FURNITURE .. " WHERE {after} GROUP BY home, tenure", { "home", "tenure" })
	local parts = readAll("SELECT DISTINCT home, tenure FROM " .. PARTS .. " WHERE {after}", { "home", "tenure" })
	local rated = readAll("SELECT * FROM " .. RATINGS .. " WHERE {after}", { "item" })
	if not groups or not parts or not rated then return print("No furniture until a restart: the tables can't be read.") end
	-- Numbers begin at the clock: a purchase that a crash left open may still bring in a row with an older one.
	lastId = math.max(lastId, (os.time() - 1767225600) * 10)
	local function leftover(home: number, tenure: number): boolean
		local h = Homes.get(home)
		return h == nil or h.tenure ~= tenure
	end
	for _, g in groups do
		local home, tenure = tonumber(g.home), tonumber(g.tenure)
		lastId = math.max(lastId, tonumber(g.newest))
		if leftover(home, tenure) then
			save(`end{home}|{tenure}`, `DELETE FROM {FURNITURE} WHERE home = ? AND tenure = ?`, { home, tenure })
		else
			counts[home] = { tenure = tenure, n = tonumber(g.standing) }
		end
	end
	for _, g in parts do
		local home, tenure = tonumber(g.home), tonumber(g.tenure)
		if leftover(home, tenure) then save(`endparts{home}|{tenure}`, `DELETE FROM {PARTS} WHERE home = ? AND tenure = ?`, { home, tenure }) end
	end
	for _, row in rated do
		if STATES[row.state] then rates[row.item] = { state = row.state, rate = tonumber(row.rate), lift = row.lift } end
	end
	firstId = lastId + 1
	started = true
	LM.network.send(-1, CHANNEL .. "rates", allRates())
end)
