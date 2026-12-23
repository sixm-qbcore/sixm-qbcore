-- Vehicles people own. The platform knows shared cars by a number that lasts as
-- long as the car does; this keeps the papers: who owns it, its plate, where it is.
-- The game shows no plate text of ours, so plates live in menus and scripts.
--
-- One vehicle at a time for each person: the platform takes a player's empty car
-- away when a script gives them another, so the papers say the same.
--
-- The game never takes a car from under somebody: one that is removed with people in
-- it stays, for them alone, until they get out. So a car is put away once it is empty.

local Vehicles = {}
Core.vehicles = Vehicles

local out = {} -- shared car number -> vehicle
local known = {} -- vehicle id -> vehicle, for those that are out
-- Every vehicle some script holds right now: two of them working on the same one
-- work on the same table, so neither saves over the other.
local alive = setmetatable({}, { __mode = "v" })
local seats = {} -- player number -> shared car number they were last seen in
local last_id = 0
local taking = {} -- plates being given out right now

local COLUMNS = "id, plate, citizenid, model, label, garage, state, fee, note, looks, odometer"

local function public(v)
	return {
		id = v.id,
		plate = v.plate,
		citizenid = v.citizenid,
		model = v.model,
		label = v.label,
		garage = v.garage,
		state = v.state,
		fee = v.fee,
		note = v.note,
		object = v.object,
		odometer = math.floor(v.odometer or 0), -- metres
		position = v.position and table.clone(v.position) or nil, -- where somebody last sat in it
	}
end

local function save(v)
	Core.db.touch("vehicle:" .. v.id, function()
		if v.deleted then
			return "DELETE FROM leonidamp_vehicles WHERE id = ?", { v.id }
		end
		return "UPDATE leonidamp_vehicles SET citizenid = ?, label = ?, garage = ?, state = ?, fee = ?, note = ?, looks = ?, odometer = ? WHERE id = ?",
			{ v.citizenid, v.label, v.garage, v.state, v.fee, Core.db.maybe(v.note), Core.db.maybe(v.looks), v.odometer, v.id }
	end, { v.citizenid, "plate:" .. v.plate })
end

-- Waits. At start nothing is out: cars don't outlive the server.
function Vehicles.load(): boolean
	local highest, why = Core.db.scalar("SELECT coalesce(max(id), 0) FROM leonidamp_vehicles")
	if why then
		return false
	end
	last_id = highest
	local state = Config.vehicles.onLeave == "impound" and "impound" or "stored"
	Core.db.append("UPDATE leonidamp_vehicles SET state = ?, fee = ? WHERE state = 'out'", {
		state,
		state == "impound" and Config.vehicles.impoundFee or 0,
	}, { "*" })
	return true
end

-- The one table of a row just read.
local function keep(row)
	local v = alive[row.id]
	if not v then
		v = Core.db.plain(row)
		alive[v.id] = v
	end
	return v
end

-- Waits. A vehicle by id.
local function find(id: any)
	local n = type(id) == "number" and LeonidaMP.int(id, 1)
	if not n then
		return nil, "not_found"
	end
	local v = alive[n]
	if not v then
		local row, why = Core.db.one(`SELECT {COLUMNS} FROM leonidamp_vehicles WHERE id = ?`, { n }, { "vehicle:" .. n })
		if not row then
			return nil, why or "not_found"
		end
		v = keep(row)
	end
	if v.deleted then
		return nil, "not_found"
	end
	return v
end

function Vehicles.get(id)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	return public(v)
end

function Vehicles.byPlate(plate: any)
	if type(plate) ~= "string" or #plate > 20 then
		return nil, "not_found"
	end
	local row, why = Core.db.one(`SELECT {COLUMNS} FROM leonidamp_vehicles WHERE plate = ?`, { plate:upper() }, { "plate:" .. plate:upper() })
	if not row then
		return nil, why or "not_found"
	end
	local v = keep(row)
	if v.deleted then
		return nil, "not_found"
	end
	return public(v)
end

function Vehicles.list(citizenid: string)
	local rows, why = Core.db.all(`SELECT {COLUMNS} FROM leonidamp_vehicles WHERE citizenid = ? ORDER BY label, id LIMIT 200`, { citizenid }, { citizenid })
	if not rows then
		return nil, why
	end
	local list = {}
	for _, row in rows do
		local v = alive[row.id] or Core.db.plain(row)
		if v.citizenid == citizenid and not v.deleted then
			table.insert(list, public(v))
		end
	end
	return list
end

-- "Coquette 4", "coquette_4" and "coquette4" are one name.
local function plain(name: string): string
	return (name:lower():gsub("[^%w]", ""))
end

local named = {} -- plain name -> {model, label}
for name, entry in Config.vehicleModels or {} do
	if type(entry) == "table" and type(entry.model) == "string" then
		named[plain(name)] = entry
	else
		print(`config/vehicles.luau: "{name}" needs a model and a label`)
	end
end

-- A model by its name in config/vehicles.luau or by its hash: the hash, and the name's
-- label. Nil when it is neither.
local function good_model(model: any): (string?, string?)
	if type(model) ~= "string" or #model > 40 then
		return nil
	end
	local entry = named[plain(model)]
	local label = entry and entry.label
	local hex = (entry and entry.model or model):lower():gsub("^0x", "")
	if #hex < 1 or #hex > 16 or not hex:match("^%x+$") or hex:match("^0+$") then
		return nil
	end
	return hex, label
end

-- Shared by the spawn and ownership menus. Only build the index when used.
local catalogue
function Vehicles.catalogue()
	if not catalogue then
		catalogue = {}
		for name, v in named do
			if good_model(name) then
				table.insert(catalogue, { label = v.label or name, right = name, value = name })
			end
		end
		table.sort(catalogue, function(a, b)
			return if a.label == b.label then a.value < b.value else a.label < b.label
		end)
	end
	return catalogue
end

-- Up to five names like this one: those that begin so, then those that have it inside.
function Vehicles.like(text: string)
	local wanted = plain(text:sub(1, 40))
	local first, second = {}, {}
	for name in named do
		local at = wanted ~= "" and name:find(wanted, 1, true)
		if at then
			table.insert(at == 1 and first or second, name)
		end
	end
	table.sort(first)
	table.sort(second)
	table.move(second, 1, #second, #first + 1, first)
	return table.move(first, 1, math.min(5, #first), 1, {})
end

-- Waits. A plate nobody has, held until it is written; nil and why.
local function free_plate(wanted: string?)
	for _ = 1, wanted and 1 or 8 do
		local plate = wanted or Core.randomPlate()
		if not taking[plate] then
			taking[plate] = true
			local found, why = Core.db.scalar("SELECT count(*) FROM leonidamp_vehicles WHERE plate = ?", { plate }, { "plate:" .. plate })
			if found == 0 then
				return plate
			end
			taking[plate] = nil
			if why then
				return nil, why
			end
		end
	end
	return nil, "plate_taken"
end

-- Waits. A new vehicle in a character's name, parked in a garage. With a price it
-- is a purchase: the money and the papers are saved together, or neither is.
function Vehicles.create(c, model: any, options: any, price: number?, account: any, source: string?)
	options = type(options) == "table" and options or {}
	local hex, name = good_model(model)
	if not hex then
		return nil, "unknown_model"
	end
	local wanted = options.plate and Core.cleanText(options.plate, 2, 8)
	if options.plate and not (wanted and wanted:match("^[%w ]+$")) then
		return nil, "invalid_plate"
	end
	local label = Core.cleanText(options.label, 1, 40) or name or "Vehicle"
	local plate, why = free_plate(wanted and wanted:upper())
	if not plate then
		return nil, why
	end
	-- From here to the end nothing waits.
	local v = {
		id = last_id + 1,
		plate = plate,
		citizenid = c.citizenid,
		model = hex,
		label = label,
		garage = Core.cleanText(options.garage, 1, 40) or "central",
		state = "stored",
		fee = 0,
		odometer = 0,
	}
	local ok
	ok, why = Core.db.atomic(function()
		if price and price > 0 then
			local paid, reason = Core.money.remove(c, account, price, "vehicle: " .. label, source or "leonidamp_core")
			if not paid then
				return nil, reason
			end
		end
		Core.db.append(
			"INSERT INTO leonidamp_vehicles(id, plate, citizenid, model, label, garage, state, fee, created_at) VALUES(?, ?, ?, ?, ?, ?, 'stored', 0, ?) ON CONFLICT DO NOTHING",
			{ v.id, v.plate, v.citizenid, v.model, v.label, v.garage, os.time() },
			{ v.citizenid, "vehicle:" .. v.id, "plate:" .. v.plate }
		)
		return true
	end)
	-- Reads wait for writes asked before them, so the plate is safe from now on.
	taking[plate] = nil
	if not ok then
		return nil, why
	end
	last_id = v.id
	alive[v.id] = v
	return public(v)
end

-- The game paints each car it makes as it likes. What it looks like is read off the first
-- time (LeonidaMP build 193), and put back on every time it comes out.
local function remember_looks(v): boolean
	if not v.object or v.held or type(car_looks) ~= "function" then
		return false
	end
	local looks = car_looks(v.object)
	local ok, text = pcall(json.encode, looks)
	if type(looks) ~= "table" or not looks.kit or not ok or #text > 12000 then
		return false -- not read by the owner's game yet
	end
	v.looks = text
	return true
end

-- While a script tries colours and parts on a vehicle that is out, what it looks like isn't
-- kept: put away in the middle of it, it comes back as it was before. Let go of, it is kept
-- as it is then. False for a vehicle without papers.
function Vehicles.holdLooks(object: any, on: boolean): boolean
	local v = out[object]
	if not v then
		return false
	end
	if not on then
		v.held = nil
	end
	if remember_looks(v) then
		save(v)
	end
	if on then
		v.held = true
	end
	return true
end

local function put_looks(v)
	if type(set_car_looks) ~= "function" then
		return
	end
	local object = v.object
	if v.looks then
		local ok, looks = pcall(json.decode, v.looks)
		if ok and type(looks) == "table" then
			local done, why = set_car_looks(object, looks)
			if not done then
				Core.debug(`looks of vehicle {v.id}: {why}`)
			end
		end
		return
	end
	-- New: their game needs a moment to read it.
	local tries = 0
	local function try()
		tries += 1
		if v.object ~= object or v.looks then
			return
		end
		if remember_looks(v) then
			save(v)
		elseif tries < 6 then
			set_timeout(5000, try)
		end
	end
	set_timeout(4000, try)
end

local function bring_in(v, state: string, fee: number)
	if v.object then
		remember_looks(v)
		remove_object(v.object)
		out[v.object] = nil
	end
	known[v.id] = nil
	v.object, v.holder, v.position, v.held, v.last = nil, nil, nil, nil, nil
	v.state, v.fee = state, fee
	save(v)
end

local function occupied(v): boolean
	for _, p in players() do
		if type(p.car) == "table" and p.car.object == v.object then
			return true
		end
	end
	return false
end

-- The platform only takes a car away once it is empty: whoever sits in it is put
-- down beside it.
local function empty(object): boolean
	local any = false
	for _, p in players() do
		if type(p.car) == "table" and p.car.object == object then
			any = true
			net.emit(p.id, "leonidamp:body:getOut")
		end
	end
	return any
end

-- Waits. Brings a stored vehicle out near a player.
function Vehicles.takeOut(source: number, id: any, options: any)
	local s = Core.sessions[source]
	local v, why = find(id)
	if not v then
		return nil, why
	end
	if not s or not s.character or Core.sessions[source] ~= s then
		return nil, "offline"
	end
	if v.state == "impound" then
		return nil, "impounded"
	end
	if v.state == "out" then
		return nil, "already_out"
	end
	local holder = s.character.citizenid
	-- Optional guard for ownership-sensitive handovers. Other SDK callers may lend vehicles.
	if type(options) == "table" and options.expectedOwner ~= nil
		and (options.expectedOwner ~= holder or v.citizenid ~= holder) then
		return nil, "vehicle_changed"
	end
	local before
	for _, other in known do
		if other.holder == holder then
			if occupied(other) then
				return nil, "too_many_out"
			end
			before = other
		end
	end
	options = type(options) == "table" and options or {}
	local at = options.at and Core.point(options.at)
	if before then
		remember_looks(before) -- the platform takes it away with the next line
	end
	local object
	if at then
		object = spawn_car(source, v.model, {
			handoff = true,
			at = { at.x, at.y, at.z },
			heading = tonumber(options.heading) or 0,
		})
	else
		object = spawn_car(source, v.model, { handoff = true })
	end
	if not object then
		return nil, "no_space"
	end
	if before then
		-- Left somewhere with nobody in it: the platform has just taken it away.
		bring_in(before, "stored", 0)
	end
	v.object, v.holder, v.takenAt, v.state, v.fee = object, holder, now(), "out", 0
	local p = player(source)
	v.position = at or (p and Core.point(p.pos)) or nil
	out[object], known[v.id] = v, v
	put_looks(v)
	save(v)
	return public(v)
end

-- The vehicle a player is in, if it has papers.
function Vehicles.of(source: number)
	local p = player(source)
	return p and type(p.car) == "table" and out[p.car.object] or nil
end

-- Cars without papers that staff asked for (/car): object -> {source, position}.
local loose = {}

-- Waits. Any vehicle of the game, for someone of the staff: no papers, gone when they
-- leave or ask for another.
function Vehicles.spawn(source: number, model: any)
	local s = Core.sessions[source]
	local hash, label = good_model(model)
	if not hash then
		return nil, "unknown_model"
	end
	if not s or not s.character then
		return nil, "offline"
	end
	-- The platform keeps one such car for each player, and takes the empty one before it.
	local before
	for _, v in known do
		if v.holder == s.character.citizenid then
			if occupied(v) then
				return nil, "too_many_out"
			end
			before = v
		end
	end
	if before then
		remember_looks(before)
	end
	local object = spawn_car(source, hash, { handoff = true })
	if not object then
		return nil, "no_space"
	end
	if before then
		bring_in(before, "stored", 0)
	end
	for other, l in loose do
		if l.source == source then
			loose[other] = nil
		end
	end
	local p = player(source)
	loose[object] = { source = source, position = p and Core.point(p.pos) }
	return { label = label or hash, model = hash }
end

-- For the staff: takes cars away, with or without someone in them. Without a radius,
-- the one they sit in or the nearest within 10 metres; with one, all of them. Those with
-- papers go back to their garage. How many went, and the last one's {label, garage}.
-- The game's own traffic isn't the server's to take.
function Vehicles.takeAway(source: number, radius: number?)
	local me = player(source)
	if not me or not me.pos then
		return nil, "offline"
	end
	local found = {} -- object -> distance
	for object, v in out do
		found[object] = LeonidaMP.distance(v.position, me.pos)
	end
	for object, l in loose do
		found[object] = LeonidaMP.distance(l.position, me.pos)
	end
	for _, p in players() do
		if type(p.car) == "table" and p.car.object and p.pos and p.zone == me.zone then
			found[p.car.object] = LeonidaMP.distance(p.pos, me.pos)
		end
	end
	local gone = {}
	if radius then
		for object, d in found do
			if d <= radius then
				table.insert(gone, object)
			end
		end
	elseif type(me.car) == "table" then
		gone[1] = me.car.object
	else
		local least = 10
		for object, d in found do
			if d <= least then
				gone[1], least = object, d
			end
		end
	end
	local count, last = 0, nil
	for _, object in gone do
		local v = out[object]
		empty(object)
		if v then
			bring_in(v, "stored", 0)
			last = { label = v.label, garage = v.garage }
			count += 1
		elseif remove_object(object) then
			count += 1
		end
		loose[object] = nil
	end
	if count == 0 then
		return nil, "no_car"
	end
	return count, last
end

-- Puts away the vehicle a player drives, with everyone in it put down beside it. Or, for
-- someone on foot, the empty one `id` standing near them. With an id, never another one.
function Vehicles.store(source: number, garage: any, id: any)
	local p = player(source)
	if not p then
		return nil, "offline"
	end
	if type(p.car) ~= "table" then
		local v = type(id) == "number" and known[id]
		if not v then
			return nil, "not_in_vehicle"
		end
		if occupied(v) then
			return nil, "occupied"
		end
		if LeonidaMP.distance(v.position, p.pos) > 30 then
			return nil, "too_far"
		end
		v.garage = Core.cleanText(garage, 1, 40) or v.garage
		bring_in(v, "stored", 0)
		return public(v)
	end
	local v = out[p.car.object]
	if not v or (id ~= nil and v.id ~= id) then
		return nil, "not_owned"
	end
	if not p.car.driver then
		return nil, "not_driver"
	end
	v.garage = Core.cleanText(garage, 1, 40) or v.garage
	empty(v.object)
	bring_in(v, "stored", 0)
	emit("leonidamp:vehicleStored", source, public(v))
	return public(v)
end

function Vehicles.impound(id, fee, note)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	v.note = Core.cleanText(note, 1, 100)
	bring_in(v, "impound", LeonidaMP.int(fee or Config.vehicles.impoundFee, 0, Config.money.max) or Config.vehicles.impoundFee)
	emit("leonidamp:vehicleImpounded", v.citizenid, public(v)) -- their phone tells them
	return public(v)
end

function Vehicles.release(id, garage)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	if v.state ~= "impound" then
		return nil, "not_impounded"
	end
	v.garage, v.note = Core.cleanText(garage, 1, 40) or v.garage, nil
	bring_in(v, "stored", 0)
	return public(v)
end

-- One that is put away stands in another garage from now on. `owner`: whose it has to be still.
function Vehicles.move(id, garage, owner)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	local name = Core.cleanText(garage, 1, 40)
	if v.state ~= "stored" or v.citizenid ~= owner or not name then
		return nil, "vehicle_changed"
	end
	v.garage = name
	save(v)
	return public(v)
end

-- Brings in one that is out, wherever it is.
function Vehicles.recall(id, garage)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	if v.state ~= "out" then
		return nil, "not_out"
	end
	v.garage = Core.cleanText(garage, 1, 40) or v.garage
	bring_in(v, "stored", 0)
	return public(v)
end

-- `to`: a character that exists (the caller has looked).
function Vehicles.transfer(id, to: string)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	v.citizenid = to
	save(v)
	return public(v)
end

function Vehicles.delete(id, expected)
	local v, why = find(id)
	if not v then
		return nil, why
	end
	if expected and (v.plate ~= expected.plate or v.citizenid ~= expected.citizenid or v.model ~= expected.model) then
		return nil, "vehicle_changed"
	end
	v.deleted = true
	bring_in(v, "stored", 0)
	return true
end

-- How far it has gone, the way the server sees its driver go. Nothing their game says about it is asked for.
local FASTEST = 150 -- metres a second: someone further away than that was moved, and didn't drive
local function drive(v, p)
	local last, pos = v.last, Core.point(p.pos)
	v.last = pos and { source = p.id, zone = p.zone, pos = pos, at = now() } or nil
	if not pos or not last or last.source ~= p.id or last.zone ~= p.zone then
		return
	end
	local way = LeonidaMP.distance(last.pos, pos)
	if way < 0.3 or way > FASTEST * (now() - last.at) + 5 then
		return
	end
	v.odometer += way
	v.unsaved = (v.unsaved or 0) + way
	if v.unsaved > 1000 then
		v.unsaved = 0
		save(v)
	end
end

-- Those in it see it on their screen, to a tenth of a kilometre.
local shown = {} -- player number -> the last they were told
local function show_way(source: number, v)
	local way = v and math.floor(v.odometer / 100) / 10 or false
	if shown[source] ~= way and (way or shown[source] ~= nil) then
		shown[source] = way or nil
		net.emit(source, "leonidamp:client:vehicle", { odometer = way })
	end
end

-- Who sits in what: once a second.
function Vehicles.watch()
	local here = {}
	for _, p in players() do
		if type(p.car) == "table" then
			local v = out[p.car.object]
			if v and p.pos then
				v.position = Core.point(p.pos) or v.position
				if p.car.driver then
					drive(v, p)
				end
			elseif loose[p.car.object] and p.pos then
				loose[p.car.object].position = Core.point(p.pos) or loose[p.car.object].position
			end
		end
		local s = Core.sessions[p.id]
		if s and s.character then
			local object = type(p.car) == "table" and p.car.object or nil
			here[p.id] = object
			show_way(p.id, object and out[object])
			local before = seats[p.id]
			if object ~= before then
				if before and out[before] then
					if out[before].unsaved then
						out[before].unsaved = nil
						save(out[before])
					end
					emit("leonidamp:vehicleLeft", p.id, public(out[before]))
				end
				if object and out[object] then
					emit("leonidamp:vehicleEntered", p.id, public(out[object]), p.car.driver == true)
				end
			end
		end
	end
	seats = here
	for source in shown do
		if not here[source] then
			shown[source] = nil -- they left
		end
	end
end

-- Whoever took it out has gone. The platform leaves a car to those still in it and
-- takes an empty one away; the papers follow once nobody is in it.
function Vehicles.holderLeft(citizenid: string, source: number?)
	for object, l in loose do
		if l.source == source then
			loose[object] = nil
			remove_object(object)
		end
	end
	local left = now()
	local function settle()
		local waiting = false
		for _, v in table.clone(known) do
			-- Not one they took out since, having come straight back.
			if v.holder == citizenid and v.takenAt <= left then
				if occupied(v) then
					waiting = true
				elseif Config.vehicles.onLeave == "impound" then
					bring_in(v, "impound", Config.vehicles.impoundFee)
				else
					bring_in(v, "stored", 0)
				end
			end
		end
		if waiting then
			set_timeout(10000, settle)
		end
	end
	set_timeout(3000, settle)
end
