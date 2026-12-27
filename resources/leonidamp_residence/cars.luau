-- Server. Cars at home. Of "homes".
--
-- The core has the one record of a car: out, impounded, or stored under the name of a garage. A home's garage is such a name,
-- "Home 12.<tenure>". Our own table only says which cars belong into which home, to count the spaces, and which are on the way
-- for a fee. When a home or the right to its garage is lost nothing has to be moved: garageOf() no longer knows the name for
-- that person, and leonidamp_garage gives a car whose garage it doesn't know out everywhere.
--
-- A fee is taken with the line that says what it is for (Homes.carFee). Then the core moves the car in one step. If it can't,
-- that line goes and the fee is owed to them, together. After a crash the line is still there and it is tried again.

local q = Homes.q
local byHome = {} -- id of a home -> {[id of a car] = true}: the lines of `rows` that are about it
local rows = {} -- id of a car -> {vehicle, home, tenure, citizenid (its owner), target, fee, moving}
local keys = {} -- id of a car -> {owner, ownerName, holders = {[citizen id] = name}}
local moving = {} -- id of a car -> true: being brought right now
local locked = {} -- "home 12", "car 7" -> true: something is done with it
local BAY = 3.5 -- metres round the exit spot that have to be clear
local BESIDE = 25 -- metres from the exit spot to a car that is parked from outside
local record = player

local function set_row(vehicle: number, row: any)
	local before = rows[vehicle]
	if before and byHome[before.home] then byHome[before.home][vehicle] = nil end
	rows[vehicle] = row
	if row then
		byHome[row.home] = byHome[row.home] or {}
		byHome[row.home][vehicle] = true
	end
end
local function name_of(home): string return `Home {home.id}.{home.tenure}` end
local function home_of(name: any)
	local id, tenure = string.match(if type(name) == "string" then name else "", "^Home (%d+)%.(%d+)$")
	local home = id and Homes.get(tonumber(id))
	return if home and home.owner and home.tenure == tonumber(tenure) then home else nil
end
local function label_of(home): string return home.label or home.name end
function Homes.spaces(home): number
	return if not home.places.garage then 0 elseif home.spaces > 0 then home.spaces else Config.cars.spaces
end

local function owner_or_key(home, citizenid: string): boolean
	if home.owner == citizenid then return true end
	local key = home.keys[citizenid]
	return key ~= nil and (key.untilAt == 0 or key.untilAt > os.time()) and key.rights.garage == true
end
local function has_key(vehicle: number, citizenid: string, owner: string?): boolean
	local k = keys[vehicle]
	return k ~= nil and k.holders[citizenid] ~= nil and (owner == nil or k.owner == owner)
end
-- Whether they may use the garage of this home: by right, or for a car in it that they have a key to.
function Homes.mayGarage(p, home): boolean
	if not home.owner or not home.places.garage then return false end
	if owner_or_key(home, p.citizenid) then return true end
	for vehicle in byHome[home.id] or {} do
		local row = rows[vehicle]
		if row.tenure == home.tenure and has_key(vehicle, p.citizenid, row.citizenid) then return true end
	end
	return false
end

-- call("leonidamp_residence", "garageOf", name, citizen id) -> the label of a home's garage they may use, else nil
provide("garageOf", function(name, citizenid)
	local home = home_of(name)
	return if home and home.places.garage and type(citizenid) == "string" and owner_or_key(home, citizenid) then label_of(home) else nil
end)
-- call("leonidamp_residence", "carKey", citizen id, id of a car, citizen id of its owner now) -> bool
provide("carKey", function(citizenid, vehicle, owner)
	return type(citizenid) == "string" and type(vehicle) == "number" and type(owner) == "string" and has_key(vehicle, citizenid, owner)
end)

---------------------------------------------------------------------------
-- What stands where
---------------------------------------------------------------------------

local function forget_row(vehicle: number) return q("DELETE FROM leonidamp_residence_cars WHERE vehicle = ?", vehicle) end
-- The same for a car that stands: a line about one that was paid for is never touched by it.
local function forget_still(vehicle: number) return q("DELETE FROM leonidamp_residence_cars WHERE vehicle = ? AND moving = 0", vehicle) end
local function save_row(row, still: boolean?)
	return q([[INSERT INTO leonidamp_residence_cars(vehicle, home, tenure, citizenid, target, fee, moving) VALUES(?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(vehicle) DO UPDATE SET home = excluded.home, tenure = excluded.tenure, citizenid = excluded.citizenid, target = excluded.target,
		fee = excluded.fee, moving = excluded.moving]] .. (if still then " WHERE leonidamp_residence_cars.moving = 0" else ""), row.vehicle, row.home, row.tenure, row.citizenid, row.target, row.fee, if row.moving then 1 else 0)
end

-- Waits. The cars that stand in a home, or are on the way to it: {vehicle -> as the core has it}, and how many spaces they take.
-- and which those are. What the core says otherwise is put right. Nil when it can't say.
local function inside_of(home)
	local list, used, gone, counted = {}, 0, {}, {}
	for vehicle in table.clone(byHome[home.id] or {}) do
		local row = rows[vehicle]
		if not row or row.home ~= home.id or row.tenure ~= home.tenure then continue end
		if row.moving then
			used += 1
			counted[vehicle] = true
			continue
		end
		local v, why = LM.vehicles.get(vehicle)
		if not v and why ~= "not_found" then return nil end
		if rows[vehicle] ~= row then continue end
		if not v or v.garage ~= name_of(home) or v.state == "impound" or not owner_or_key(home, v.citizenid) then
			set_row(vehicle, nil)
			table.insert(gone, forget_still(vehicle))
		else
			-- One that is out keeps its space: the core puts it back here by itself, at a restart or when another is taken out.
			row.citizenid = v.citizenid
			counted[vehicle] = true
			used += 1
			if v.state == "stored" then list[vehicle] = v end
		end
	end
	for i = 1, #gone, 50 do Homes.write(table.move(gone, i, math.min(#gone, i + 49), 1, {})) end
	return list, used, counted
end

-- A home was lost, or the garage right of one person: their cars there are at every public garage now.
function Homes.freeCars(id: number, citizenid: string?, name: string)
	local told, list = {}, {}
	for vehicle, row in table.clone(rows) do
		if row.home ~= id or row.moving or (citizenid and row.citizenid ~= citizenid) then continue end
		set_row(vehicle, nil)
		table.insert(list, forget_still(vehicle))
		if not told[row.citizenid] then
			told[row.citizenid] = true
			Homes.tell(row.citizenid, "carsMoved", { home = name }, "warning")
		end
	end
	if #list > 0 and #list <= 50 then LM.events.thread(Homes.write, list) end
end

local function sat_in(object_: any): boolean
	for _, who in players() do
		if type(who.car) == "table" and who.car.object == object_ then return true end
	end
	return false
end
-- Nobody and nothing on the exit spot, whoever asks included: a car that appears on somebody pushes them through the ground.
local function clear(place): boolean
	for _, who in players() do
		if who.pos and who.zone == 0 and LM.sdk.distance(who.pos, place) < BAY then return false end
	end
	for _, o in objects() do
		if o.kind == "vehicle" and o.zone == 0 and o.pos and LM.sdk.distance(o.pos, place) < BAY then return false end
	end
	return true
end
local WHY = { too_many_out = "car_too_many_out", occupied = "car_in_use", too_far = "car_not_near", no_space = "bay_taken", not_owned = "car_not_owned",
	not_driver = "car_not_owned", timeout = "unsure", database = "database" }
local function why_of(why: any): string return WHY[why] or "car_moved" end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function public_garages()
	local list = {}
	for _, place in LM.registry.getPlaces("garage") or {} do list[place.name] = place end
	return list
end
local function nearest(list, at)
	local best, least = nil, math.huge
	for _, place in list do
		local far = if at then LM.sdk.distance(at, place) else 0
		if not place.data.job and not place.data.gang and not place.data.requires and far < least then best, least = place, far end
	end
	return best
end

-- Waits. Everything the garage page and the phone show. `id`: at the garage of that home.
function Homes.carList(p, id: any)
	id = id or nil -- a page without a home may say false
	local home = Homes.get(id)
	if id ~= nil and not home then return nil, "not_found" end
	if home and not Homes.mayGarage(p, home) then return nil, "not_allowed" end
	local own = p:getVehicles()
	local public = public_garages()
	local here, used = {}, 0
	if home then
		here, used = inside_of(home)
	end
	if not own or not here then return nil, "database" end
	local list, seen = {}, {}
	local function add(v, mine: boolean)
		if seen[v.id] then return end
		seen[v.id] = true
		local at = home_of(v.garage)
		local known = at and (owner_or_key(at, p.citizenid) or (not mine and has_key(v.id, p.citizenid, v.citizenid)))
		local car = { id = v.id, label = v.label, plate = v.plate, mine = mine }
		if v.state == "out" then
			car.where = "out"
			if v.position then car.x, car.y = v.position.x, v.position.y end
		elseif v.state == "impound" then
			car.where, car.place, car.fee = "impound", Homes.say("carsImpound"), v.fee
		elseif known then
			car.where, car.place, car.home = if home and at.id == home.id then "here" else "home", label_of(at), at.id
			car.x, car.y = at.places.garage and at.places.garage.x, at.places.garage and at.places.garage.y
			car.takes = car.where == "here"
		else
			local place = public[v.garage]
			car.where, car.place = "garage", if place then place.label else Homes.say("carsAny")
			if place then car.x, car.y = place.x, place.y end
		end
		if mine then
			car.keys = {}
			local k = keys[v.id]
			for citizenid, name in if k and k.owner == p.citizenid then k.holders else {} do table.insert(car.keys, { citizenid = citizenid, name = name }) end
			table.sort(car.keys, function(a, b) return a.name < b.name end)
		else
			car.owner = keys[v.id].ownerName
		end
		table.insert(list, car)
	end
	for _, v in own do
		-- One that stands here without our line, such as after it was sold away and back: it takes a space again.
		if home and v.state == "stored" and v.garage == name_of(home) and not rows[v.id] then
			local row = { vehicle = v.id, home = home.id, tenure = home.tenure, citizenid = v.citizenid, target = v.garage, fee = 0, moving = false }
			set_row(v.id, row)
			used += 1
			LM.events.thread(Homes.write, { save_row(row, true) })
		end
		add(v, true)
	end
	-- Those they have a key to, while the owner is still the one who gave it.
	for vehicle, k in table.clone(keys) do
		if not k.holders[p.citizenid] or seen[vehicle] then continue end
		local v = here[vehicle] or LM.vehicles.get(vehicle)
		if v and v.citizenid == k.owner then add(v, false) end
	end
	local order = { here = 1, home = 2, garage = 3, out = 4, impound = 5 }
	table.sort(list, function(a, b)
		if order[a.where] ~= order[b.where] then return order[a.where] < order[b.where] end
		return if a.label ~= b.label then a.label < b.label else a.id < b.id
	end)
	return { list = list, home = home and home.id or nil, spaces = home and Homes.spaces(home) or nil, used = home and used or nil,
		fees = { bring = Config.cars.bring, back = Config.cars.back }, mostKeys = Config.cars.keys }
end

-- Waits. The cars of theirs that are out, and those out that they have a key to.
function Homes.carsOut(p)
	local list = {}
	local own = p:getVehicles()
	if not own then return nil, "database" end
	for _, v in own do
		if v.state == "out" then table.insert(list, v) end
	end
	for vehicle, k in table.clone(keys) do
		local v = k.holders[p.citizenid] and LM.vehicles.get(vehicle)
		if v and v.state == "out" and v.citizenid == k.owner then table.insert(list, v) end
	end
	return list
end

---------------------------------------------------------------------------
-- In, out, and brought
---------------------------------------------------------------------------

-- What has to hold at the garage of a home, asked again after every wait.
local function at_garage(p, id: any)
	local home = Homes.get(id)
	if not home or not home.owner then return nil, "not_found" end
	if not home.places.garage then return nil, "no_place" end
	if not Homes.mayGarage(p, home) then return nil, "not_allowed" end
	if not Homes.able(p) then return nil, "unable" end
	if not p:isNear(home.places.garage, Config.garage + 1.5) then return nil, "too_far" end
	return home
end
local function theirs(p, v): boolean return v.citizenid == p.citizenid or has_key(v.id, p.citizenid, v.citizenid) end

local ways = {}
function ways.take(p, vehicle: number, a)
	local home, why = at_garage(p, a.home)
	if not home then return nil, why end
	local v = LM.vehicles.get(vehicle)
	home, why = at_garage(p, a.home)
	if not home then return nil, why end
	if not v or v.state ~= "stored" or v.garage ~= name_of(home) then return nil, "car_moved" end
	if not theirs(p, v) then return nil, "car_not_owned" end
	local place = home.places.garage
	if not clear(place) then return nil, "bay_taken" end
	local ok, no = LM.vehicles.takeOut(p, vehicle, { at = { x = place.x, y = place.y, z = place.z }, heading = place.h,
		expectedOwner = if v.citizenid == p.citizenid then p.citizenid else nil })
	if not ok then return nil, why_of(no) end
	LM.ui.notify(p, Homes.say("carOut", { label = v.label }), "success")
	return true
end

function ways.park(p, vehicle: number, a)
	local home, why = at_garage(p, a.home)
	if not home then return nil, why end
	local v = LM.vehicles.get(vehicle)
	local _, used, counted = inside_of(home)
	home, why = at_garage(p, a.home)
	if not home then return nil, why end
	if not v or not used then return nil, "car_moved" end
	if v.state ~= "out" then return nil, "car_moved" end
	-- A borrowed one goes back to where its owner may fetch it.
	if not theirs(p, v) or not owner_or_key(home, v.citizenid) then return nil, "car_not_owned" end
	local seat = record(p.source).car
	if type(seat) == "table" then
		if seat.object ~= v.object or not seat.driver then return nil, "car_not_owned" end
	elseif sat_in(v.object) then
		return nil, "car_in_use"
	elseif not v.position or LM.sdk.distance(v.position, home.places.garage) > BESIDE then
		return nil, "car_not_near"
	end
	local before = rows[vehicle]
	if before and before.moving then return nil, "busy" end
	if used - (if counted[vehicle] then 1 else 0) >= Homes.spaces(home) then return nil, "garage_full" end
	-- Our line first: one too many is found out at the next look, a car without one would take no space.
	local row = { vehicle = vehicle, home = home.id, tenure = home.tenure, citizenid = v.citizenid, target = name_of(home), fee = 0, moving = false }
	if not Homes.write({ save_row(row, true) }) then return nil, "database" end
	if rows[vehicle] and rows[vehicle].moving then return nil, "busy" end -- paid for meanwhile
	set_row(vehicle, row)
	local ok, no = LM.vehicles.store(p, row.target, vehicle)
	if not ok then return nil, why_of(no) end
	Homes.changed(home.id)
	LM.ui.notify(p, Homes.say("carStored", { label = v.label }), "success")
	return true
end

-- Waits. A car that was paid for goes where it should, or the fee goes back. Tried again until one of the two is done.
local function deliver(vehicle: number)
	local row = rows[vehicle]
	if not row or not row.moving or moving[vehicle] then return end
	moving[vehicle] = true
	local ok, problem = pcall(function()
		local v, why = LM.vehicles.get(vehicle)
		if not v and why ~= "not_found" then return end
		local home = if row.home ~= 0 then Homes.get(row.home) else nil
		local fine = v ~= nil and v.citizenid == row.citizenid
			and (row.home == 0 or (home ~= nil and home.owner ~= nil and home.tenure == row.tenure and owner_or_key(home, row.citizenid)))
		if fine and not (v.state == "stored" and v.garage == row.target) then
			local moved, no = nil, nil
			if v.state == "stored" then
				moved, no = LM.sdk.call("vehicle.move", vehicle, row.target, row.citizenid)
			elseif v.state == "out" and not sat_in(v.object) then
				moved, no = LM.vehicles.recall(vehicle, row.target)
			end
			if no == "timeout" then return end -- it may have: looked at again
			fine = moved ~= nil and moved ~= false
		end
		local label = v and v.label or "?"
		if not fine then
			local stays = v and home_of(v.garage) -- it stood in another home, and does still
			local as_before = if stays then { vehicle = vehicle, home = stays.id, tenure = stays.tenure, citizenid = v.citizenid, target = v.garage, fee = 0, moving = false } else nil
			if Homes.carRefund(row.citizenid, row.home, row.fee, label, { if as_before then save_row(as_before) else forget_row(vehicle) }) then set_row(vehicle, as_before) end
			return
		end
		-- The core has it on its disk before our line changes.
		if not LM.sdk.call("society.history", "leonidamp_residence", 1) then return end
		local fee = row.fee
		if row.home == 0 then
			if not Homes.write({ forget_row(vehicle) }) then return end
			set_row(vehicle, nil)
		else
			row.moving, row.fee = false, 0
			if not Homes.write({ save_row(row) }) then
				row.moving, row.fee = true, fee
				return
			end
			Homes.changed(row.home)
		end
		local place = if home then label_of(home) else (public_garages()[row.target] or { label = row.target }).label
		Homes.tell(row.citizenid, "carBrought", { label = label, place = place }, "success")
	end)
	moving[vehicle] = nil
	if not ok then error(problem, 0) end
end
-- The fee is taken, and the line about it is in our table: deeds.luau says so.
function Homes.carPaid(vehicle: number)
	local found = Homes.read("SELECT * FROM leonidamp_residence_cars WHERE vehicle = ?", vehicle)
	if found and found[1] then Homes.takeRow(found[1]) end
	deliver(vehicle)
end
function Homes.bringCars()
	for vehicle, row in rows do
		if row.moving and not moving[vehicle] then LM.events.thread(deliver, vehicle) end
	end
end

function ways.bring(p, vehicle: number, a)
	if not Homes.able(p) then return nil, "unable" end
	local home = nil
	if a.home ~= nil then
		home = Homes.get(a.home)
		if not home or not home.owner then return nil, "not_found" end
		if not home.places.garage then return nil, "no_place" end
		if not owner_or_key(home, p.citizenid) then return nil, "not_allowed" end
	end
	local fee = if home then Config.cars.bring else Config.cars.back
	if a.expected ~= fee then return nil, "price_changed" end
	local v = LM.vehicles.get(vehicle)
	if not v or v.state == "impound" then return nil, "car_moved" end
	if v.citizenid ~= p.citizenid then return nil, "car_not_owned" end
	if v.state == "out" and sat_in(v.object) then return nil, "car_in_use" end
	if not home and v.state ~= "out" then return nil, "car_moved" end
	if rows[vehicle] and rows[vehicle].moving then return nil, "busy" end
	local target, tenure = nil, 0
	if home then
		if v.state == "stored" and v.garage == name_of(home) then return nil, "car_moved" end
		local _, used, counted = inside_of(home)
		if not used then return nil, "database" end
		if Homes.get(a.home) ~= home and (Homes.get(a.home) == nil or Homes.get(a.home).tenure ~= home.tenure) then return nil, "not_found" end
		if used - (if counted[vehicle] then 1 else 0) >= Homes.spaces(home) then return nil, "garage_full" end
		target, tenure = name_of(home), home.tenure
	else
		local place = nearest(public_garages(), v.position or p:position())
		if not place then return nil, "no_garages" end
		target = place.name
	end
	local row = { vehicle = vehicle, home = if home then home.id else 0, tenure = tenure, citizenid = p.citizenid, target = target, fee = fee, moving = true }
	if fee > 0 then return Homes.carFee(p.citizenid, row.home, fee, vehicle, v.label, { save_row(row) }) end
	if not Homes.write({ save_row(row) }) then return nil, "database" end
	set_row(vehicle, row)
	deliver(vehicle)
	return true
end

---------------------------------------------------------------------------
-- A key to one car
---------------------------------------------------------------------------

local function still_theirs(p, vehicle: number)
	local v = LM.vehicles.get(vehicle)
	if not v then return nil, "car_moved" end
	if v.citizenid ~= p.citizenid then return nil, "car_not_owned" end
	local k = keys[vehicle]
	if k and k.owner ~= p.citizenid then -- keys of whoever had it before
		if not Homes.write({ q("DELETE FROM leonidamp_residence_carkeys WHERE vehicle = ?", vehicle) }) then return nil, "database" end
		keys[vehicle] = nil
	end
	return v
end
local function room(vehicle: number): boolean
	local n = 0
	for _ in keys[vehicle] and keys[vehicle].holders or {} do n += 1 end
	return n < Config.cars.keys
end
local asking = {} -- citizen id -> true: they are being asked
-- Waits, for up to a minute.
local function offer(p, them, vehicle: number, label: string)
	local yes = them:confirm(label, Homes.say("carAsk", { name = p.fullname, label = label }))
	if not p.source then return end
	if not yes then return LM.ui.notify(p, Homes.say("refused", { name = them.fullname }), "warning") end
	local v, why = still_theirs(p, vehicle)
	if v and not Homes.beside(p, them.source) then v, why = nil, "too_far" end
	if v and not room(vehicle) then v, why = nil, "too_many_car_keys" end
	if v and not Homes.write({ q([[INSERT INTO leonidamp_residence_carkeys(vehicle, citizenid, owner, name, owner_name) VALUES(?, ?, ?, ?, ?)
		ON CONFLICT(vehicle, citizenid) DO UPDATE SET owner = excluded.owner, name = excluded.name, owner_name = excluded.owner_name]],
		vehicle, them.citizenid, p.citizenid, them.fullname, p.fullname) }) then
		v, why = nil, "database"
	end
	if not v then return LM.ui.notify(p, Homes.why(why), "error") end
	keys[vehicle] = keys[vehicle] or { owner = p.citizenid, holders = {} }
	keys[vehicle].holders[them.citizenid], keys[vehicle].ownerName = them.fullname, p.fullname
	Homes.tell(p.citizenid, "carKeyGave", { name = them.fullname, label = label }, "success")
	Homes.tell(them.citizenid, "carKeyGot", { name = p.fullname, label = label }, "success")
	if rows[vehicle] and rows[vehicle].home ~= 0 then Homes.changed(rows[vehicle].home) end
	return
end
function ways.key(p, vehicle: number, a)
	local them, why = Homes.beside(p, a.to)
	if not them then return nil, why end
	local v
	v, why = still_theirs(p, vehicle)
	if not v then return nil, why end
	if not room(vehicle) and not has_key(vehicle, them.citizenid) then return nil, "too_many_car_keys" end
	if asking[them.citizenid] then return nil, "busy" end
	asking[them.citizenid] = true
	LM.events.thread(function()
		local ok, problem = pcall(offer, p, them, vehicle, v.label)
		asking[them.citizenid] = nil
		if not ok then error(problem, 0) end
	end)
	return true
end
function ways.unkey(p, vehicle: number, a)
	local k = keys[vehicle]
	if type(a.citizenid) ~= "string" or not k or not k.holders[a.citizenid] then return nil, "no_person" end
	if a.citizenid ~= p.citizenid and k.owner ~= p.citizenid then return nil, "not_allowed" end
	if not Homes.write({ q("DELETE FROM leonidamp_residence_carkeys WHERE vehicle = ? AND citizenid = ?", vehicle, a.citizenid) }) then return nil, "database" end
	k.holders[a.citizenid] = nil
	if next(k.holders) == nil and keys[vehicle] == k then keys[vehicle] = nil end
	local v = LM.vehicles.get(vehicle)
	Homes.tell(a.citizenid, "carKeyLost", { label = v and v.label or "?" }, "warning")
	if rows[vehicle] and rows[vehicle].home ~= 0 then Homes.changed(rows[vehicle].home) end
	return true
end

-- Waits. One thing at a time at each garage, so that the last space is given once, and with each car, whichever garage it is
-- about: one that is paid for isn't parked elsewhere meanwhile.
function Homes.carAct(p, action: any, vehicle: any, args: any)
	local fn = type(action) == "string" and ways[action]
	if not fn or type(vehicle) ~= "number" or not LM.sdk.int(vehicle, 1) or type(args) ~= "table" then return nil, "invalid" end
	local car, place = `car {vehicle}`, `home {tostring(args.home)}`
	if locked[car] or (args.home ~= nil and locked[place]) then return nil, "busy" end
	locked[car] = true
	if args.home ~= nil then locked[place] = true end
	local ok, done, why = pcall(fn, p, vehicle, args)
	locked[car] = nil
	if args.home ~= nil then locked[place] = nil end
	if not ok then error(done, 0) end
	return done, why
end

---------------------------------------------------------------------------
-- The clock, and loading
---------------------------------------------------------------------------

local cursor = nil
-- Waits. Keys to a car that was sold or is gone, a few at a time: they were worth nothing since, carKey() asks for the owner.
function Homes.sweepCars()
	for _ = 1, 5 do
		if cursor ~= nil and keys[cursor] == nil then cursor = nil end
		local vehicle = next(keys, cursor)
		cursor = vehicle
		if not vehicle then return end
		local k = keys[vehicle]
		local v, why = LM.vehicles.get(vehicle)
		if (v and v.citizenid ~= k.owner) or (not v and why == "not_found") then
			if Homes.write({ q("DELETE FROM leonidamp_residence_carkeys WHERE vehicle = ? AND owner = ?", vehicle, k.owner) }) and keys[vehicle] == k then
				cursor = nil
				keys[vehicle] = nil
			end
		end
	end
end

function Homes.takeRow(row)
	local vehicle = tonumber(row.vehicle)
	set_row(vehicle, { vehicle = vehicle, home = tonumber(row.home), tenure = tonumber(row.tenure), citizenid = row.citizenid, target = row.target,
		fee = tonumber(row.fee), moving = tonumber(row.moving) == 1 })
end
-- Waits. False when it can't be read.
function Homes.loadCars(): boolean
	local cars = Homes.readAll("leonidamp_residence_cars", { "vehicle" })
	local list = cars and Homes.readAll("leonidamp_residence_carkeys", { "vehicle", "citizenid" })
	if not list then return false end
	for _, row in cars do Homes.takeRow(row) end
	for _, row in list do
		local vehicle = tonumber(row.vehicle)
		keys[vehicle] = keys[vehicle] or { owner = row.owner, ownerName = row.owner_name, holders = {} }
		keys[vehicle].holders[row.citizenid] = row.name
	end
	return true
end
