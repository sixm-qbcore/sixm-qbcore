-- Homes, Cars, Maps and Health. server/estate.luau asks leonidamp_residence; here is what the pages of the phone may ask,
-- and what works without it. Nothing is decided here about a home or a car: whoever owns it looks at right, place and price.

local estate = PhoneEstate(Phone.can)

local function text_of(value: any, most: number): string? return if type(value) == "string" and #value <= most then value else nil end
local function round(n: number): number return math.floor(n + 0.5) end
local function on_map(n: any): boolean return type(n) == "number" and n == n and math.abs(n) <= 99999 end

---------------------------------------------------------------------------
-- Homes
---------------------------------------------------------------------------

-- Its own page opens in the player's game: the phone goes away first.
local PAGES = { open = true, cars = true }
local function go(p, d)
	if type(d.what) == "string" and PAGES[d.what] and estate.ready() then Phone.close(p) end
	return estate.go(p, d.what, d.id, d.more)
end

Phone.app("homes", {
	needs = "leonidamp_residence",
	limit = { act = 0.5, people = 0.6, go = 0.5 },
	ask = {
		list = function(p) return estate.list(p) end,
		card = function(p, d) return estate.card(p, d.id) end,
		act = function(p, d) return estate.act(p, d.action, d.id, d.args) end,
		people = function(p) return estate.people(p) end,
		go = go,
	},
	-- For the widget: their homes, short. The badge: rents that are late.
	state = function(p)
		if not estate.ready() then return nil end
		local all, mine, late = estate.list(p), {}, 0
		for _, one in if all then all.mine else {} do
			local is_late = one.paidUntil ~= nil and one.paidUntil < os.time()
			if is_late then late += 1 end
			if #mine < 6 then table.insert(mine, { id = one.id, name = one.name, kind = one.kind, locked = one.locked, mine = one.mine, late = is_late or nil }) end
		end
		return { mine = mine, late = late }, late
	end,
})

---------------------------------------------------------------------------
-- Places of the server
---------------------------------------------------------------------------

-- What people look for in a map, by kind. A kind that isn't here isn't shown: some are only points for scripts, and some
-- are nobody's business (who buys stolen things).
local CATS = {
	bank = "money", atm = "money", garage = "garage", impound = "impound", fuel = "fuel", repair_shop = "repair", shop = "shop", clothing = "shop", fish_market = "shop",
	dealership = "dealer", jobcenter = "work", delivery = "work", farm = "work", duty = "work", armoury = "work", fleet = "work", office = "work",
	driving_school = "city", homeoffice = "city", casino_cage = "fun", fishing = "fun",
}
local known, known_at = nil, 0
-- Waits. All of them, read again after a few seconds: everybody's map asks for the same.
local function all_places()
	if known and os.clock() - known_at < 8 then return known end
	local list = LM.registry.getPlaces()
	if type(list) ~= "table" then return known end
	known, known_at = list, os.clock()
	return list
end
-- Theirs to see: not another job's or gang's, unless its icon is for everybody, and nothing the server keeps off the map.
local function may_see(p, spot): boolean
	local rules = spot.data or {}
	if rules.seen == "staff" or rules.blip == false or rules.blip == "none" then return false end
	if rules.seen == "everyone" then return true end
	return not (rules.gang and rules.gang ~= p.gang.name or rules.job and rules.job ~= p.job.name)
end
-- Waits. {id, label, kind, cat, x, y, z, far}, the nearest first. `wanted(kind, cat, label)`.
local function places_for(p, wanted)
	local all = all_places()
	if not all then return nil end
	local at, list = p:position(), {}
	for _, spot in all do
		local cat = CATS[spot.type]
		local label = tostring(spot.label or spot.name)
		if cat and may_see(p, spot) and wanted(spot.type, cat, label) then
			table.insert(list, { id = spot.id, label = label, kind = spot.type, cat = cat, x = spot.x, y = spot.y, z = spot.z, far = if at then LM.lib.distance(at, spot) else nil })
		end
	end
	table.sort(list, function(a, b)
		local x, y = a.far or 0, b.far or 0
		return if x ~= y then x < y else a.id < b.id
	end)
	return list
end
local function small(spot)
	return { id = spot.id, label = spot.label:sub(1, utf8.offset(spot.label, 61) and utf8.offset(spot.label, 61) - 1 or -1), kind = spot.kind, cat = spot.cat,
		x = round(spot.x * 10) / 10, y = round(spot.y * 10) / 10, z = round(spot.z * 10) / 10, far = spot.far and round(spot.far) }
end
local function first(list, most: number)
	local out = {}
	for i = 1, math.min(#list, most) do out[i] = small(list[i]) end
	return out
end

---------------------------------------------------------------------------
-- Cars
---------------------------------------------------------------------------

-- What a car looks like in a drawing, by its name in the core's config/vehicles.luau. One that isn't here is just a car.
local CLASSES = {
	sport = "coquettewrapped emerus furia tempesta tempestablack tempestawrapped thrax vitello zorrusso banshee carbonizzare comet7 cometretro coquette coquette4 elegy growler italirsx jugular neon policecoquette valianttempestapolice cypher futo fr36 penumbra penumbraff",
	classic = "cheetah2 coquette2 devanity impaler6 infernus2 lasso mambagt manana parkland sentinelclassic2 stanier55 sungrazer woodland wymankitcar hustler hermes willard",
	muscle = "buccaneer chino deviant dominator dominator7 dominator9 dominatorclassic gauntlet4 gauntlet5 phoenix ruiner stallion transgressor tulip tulip2 vamos vigero3 impaler5 slamvan policegauntlet",
	suv = "aleutian allander astron baller2 baller8 cavalcade3 crawler dorado dubsta granger granger3600lx gresleyxt hellion landstalker2 rancher toros walton xls mesa blazer4 patriot3 montagne coastguardgranger3600lx militarypatriot policegranger policelandstalker policemontagne",
	pickup = "bison bison1800 bison3800 bison900 bobcatxl caracara4x4 contender declasse500 ganado kamacho montagnepu montagnexl picador rebel reblagts reclaimer reclaimerclassic riata riataclassic sandking4dr sandkingxt yosemite yosemite1500 bison4 marshall wastelander policebison1800 towtruck",
	buggy = "bandito bfinjection4 dominatorbuggy outlaw swamp verus blast policeblast caddy caddy2 golfcarthotrod",
	bike = "alvinov1 aphid avarus carbonrs cliffhanger crusher double enduro erode esskey fcr lectro manchez nightblade2 nimbe pulsebike ragno sanchez sfb1000 sovereign107 zombieb lombike cruiser bmx scorcher tribike eboost",
	truck = "ambulance ambulance2 firetruk2 stockade gruppesechsstockade baletrailer benson biff digger dump hauler mule packer phantom3 rubble tiptruck boxville brigade policebrigade riot policeriot",
	van = "airbus burrito bus2 bus2dmg bus2frag coach journey minivan moocher rentalbus rumpo shifter shuttle speedo spritz taco trotter vivanite voyager youga2 yougaxl taximinivan",
	heli = "polmav buzzard maverick seasparrow supervolito swift volatus cargobob valkyrie policebuzzard",
	plane = "216cstreamer dodo duster duster2 dzy200 dzy80 jet jet2 mallard mammatus nimbus shamal lazer",
	boat = "airgator azure blade500 bombora calder clarion cretacean dibnah dinghy flatdeck fortune hemming kayak lurepredator marquis nepa pontoon rhode seacab seaenchantress seashark sedna shasa skivvy speeder700gt squalo tao torlan yakuruna coastguard policelurepredatorboat",
}
local class_of = nil -- hash of a model -> class
local function class(model: any): string?
	if not class_of then
		local ok, models = pcall(call, "leonidamp_core", "vehicleModels")
		if not ok or type(models) ~= "table" then return nil end
		class_of = {}
		for name, names in CLASSES do
			for one in names:gmatch("%S+") do
				local entry = models[one]
				if entry and type(entry.model) == "string" then class_of[entry.model:lower()] = name end
			end
		end
	end
	return class_of[(tostring(model):lower():gsub("^0x", ""))]
end

-- Waits. As the core has them, when nobody else can say more: only their own, no keys, nothing is brought.
local function plain_cars(p)
	local own = p:getVehicles()
	if not own then return nil, "storage" end
	local garages, list = {}, {}
	for _, spot in all_places() or {} do
		if spot.type == "garage" then garages[spot.name] = spot end
	end
	for _, v in own do
		local car = { id = v.id, label = v.label, plate = v.plate, mine = true }
		if v.state == "out" then
			car.where = "out"
			if v.position then car.x, car.y = v.position.x, v.position.y end
		elseif v.state == "impound" then
			car.where, car.fee = "impound", v.fee
		else
			local spot = garages[v.garage]
			car.where, car.place = "garage", if spot then spot.label else v.garage and estate.garage(v.garage, p.citizenid)
			if spot then car.x, car.y = spot.x, spot.y end
		end
		table.insert(list, car)
	end
	return { list = list, plain = true }, nil, own
end
-- Waits.
local function cars(p)
	local data, why, words = estate.cars(p)
	local own
	if not data then
		if why ~= "missing" then return nil, why, words end
		data, why, own = plain_cars(p)
		if not data then return nil, why end
	end
	-- What the core knows besides: what kind of car, how far it went, why it is impounded.
	local more = {}
	for _, v in own or p:getVehicles() or {} do more[v.id] = v end
	for _, car in data.list do
		local v = more[car.id]
		if v then car.class, car.km, car.note = class(v.model), math.floor((v.odometer or 0) / 1000), text_of(v.note, 200) end
	end
	-- Homes a car may be brought to: with a garage, and theirs or with the right to it on the key.
	data.homes, data.page = {}, estate.ready()
	if not data.plain then
		for _, one in (estate.list(p) or { mine = {} }).mine do
			if one.garage and one.rights.garage then table.insert(data.homes, { id = one.id, name = one.name, kind = one.kind }) end
		end
	end
	return data
end

Phone.app("cars", {
	limit = { list = 0.4, act = 0.5, people = 0.6, go = 0.5, near = 0.3 },
	ask = {
		list = cars,
		act = function(p, d) return estate.car(p, d.action, d.id, d.args) end,
		people = function(p) return estate.people(p) end,
		go = go,
		-- The nearest garages and impound lots.
		near = function(p)
			local garages = places_for(p, function(kind) return kind == "garage" end)
			local lots = places_for(p, function(kind) return kind == "impound" end)
			if not garages or not lots then return nil, "timeout" end
			return { garages = first(garages, 12), lots = first(lots, 12) }
		end,
	},
})

---------------------------------------------------------------------------
-- Maps
---------------------------------------------------------------------------

Phone.table("CREATE TABLE IF NOT EXISTS phone_places(id TEXT PRIMARY KEY, owner TEXT NOT NULL, name TEXT NOT NULL, icon TEXT NOT NULL, x DOUBLE PRECISION NOT NULL, y DOUBLE PRECISION NOT NULL, z DOUBLE PRECISION NOT NULL, made_at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_places_owner ON phone_places(owner, made_at)")

local ONCE = 60 -- places in one answer
local SAVED = 40 -- of one character
local ICONS = { pin = true, star = true, heart = true, home = true, briefcase = true, car = true, food = true, boat = true, moon = true, flag = true, leaf = true, eye = true }

Phone.app("maps", {
	limit = { places = 0.25, saved = 0.3, save = 0.6, edit = 0.4, remove = 0.4 },
	ask = {
		-- {cat, text}: the nearest of them, how many there are, and how many of each kind.
		places = function(p, d)
			local cat, find = text_of(d.cat, 20), text_of(d.text, 80)
			find = find and find ~= "" and find:lower() or nil
			local counts, total = {}, 0
			local list = places_for(p, function(_, its, label)
				if find and not label:lower():find(find, 1, true) then return false end
				counts[its] = (counts[its] or 0) + 1
				total += 1
				return cat == nil or cat == its
			end)
			if not list then return nil, "timeout" end
			local at = p:position()
			return { list = first(list, ONCE), n = #list, total = total, counts = counts, here = at and { x = at.x, y = at.y, z = at.z } or nil }
		end,
		-- Their own places, and their cars that stand somewhere in the city.
		saved = function(p)
			local rows = Phone.all("SELECT id,name,icon,x,y,z FROM phone_places WHERE owner=? ORDER BY made_at,id LIMIT ?", { p.citizenid, SAVED })
			if not rows then return nil, "storage" end
			local parked = {}
			for _, v in p:getVehicles() or {} do
				if v.state == "out" and v.position and #parked < 6 then
					table.insert(parked, { id = v.id, name = v.label, plate = v.plate, class = class(v.model), x = v.position.x, y = v.position.y, z = v.position.z })
				end
			end
			return { list = rows, parked = parked, most = SAVED }
		end,
		-- {name, icon, x, y, z}; without x: where they stand, by the server's word.
		save = function(p, d)
			local name = Phone.clean(d.name, 40)
			if not name then return nil, "name" end
			local at = d
			if d.x == nil then at = p:position() end
			if not at then return nil, "nowhere" end
			local z = if at.z == nil then 0 else at.z
			if not on_map(at.x) or not on_map(at.y) or not on_map(z) then return nil, "invalid" end
			local count = Phone.one("SELECT COUNT(*) AS n FROM phone_places WHERE owner=?", { p.citizenid })
			if not count then return nil, "storage" end
			if tonumber(count.n) >= SAVED then return nil, "full" end
			local id = Phone.id()
			if not Phone.run("INSERT INTO phone_places(id,owner,name,icon,x,y,z,made_at) VALUES(?,?,?,?,?,?,?,?)", { id, p.citizenid, name, if ICONS[d.icon] then d.icon else "pin", at.x, at.y, z, os.time() }) then return nil, "storage" end
			return { id = id }
		end,
		edit = function(p, d)
			local id, name = text_of(d.id, 40), Phone.clean(d.name, 40)
			if not id then return nil, "invalid" end
			if not name then return nil, "name" end
			local n = Phone.run("UPDATE phone_places SET name=?,icon=? WHERE id=? AND owner=?", { name, if ICONS[d.icon] then d.icon else "pin", id, p.citizenid })
			if not n then return nil, "storage" end
			return n ~= 0, "not_found"
		end,
		remove = function(p, d)
			local id = text_of(d.id, 40)
			if not id then return nil, "invalid" end
			return Phone.run("DELETE FROM phone_places WHERE id=? AND owner=?", { id, p.citizenid }) ~= nil, "storage"
		end,
	},
})

---------------------------------------------------------------------------
-- Health
---------------------------------------------------------------------------

local CARE = "leonidamp_bodycare"
local PARTS = { "head", "chest", "left_arm", "right_arm", "left_leg", "right_leg" }
local function share(n: any): number? return if type(n) == "number" and n == n then math.clamp(round(n), 0, 100) else nil end
-- What leonidamp_bodycare tells about them, and the core's own needs. What nobody knows is left out.
local function health(p)
	local ok, told = pcall(call, CARE, "wounds", p.source)
	if not ok or type(told) ~= "table" then return nil, "missing" end
	local wounds, bleeding = {}, false
	for _, part in PARTS do
		local w = told[part]
		if type(w) == "table" then
			table.insert(wounds, { part = part, heavy = w.level == "heavy", bleeding = w.bleeding == true })
			bleeding = bleeding or w.bleeding == true
		end
	end
	local body = player(p.source)
	local most = body and body.max_health
	return {
		wounds = wounds, bleeding = bleeding,
		health = if body and type(body.health) == "number" and type(most) == "number" and most > 0 then share(body.health / most * 100) else nil,
		hunger = share(p:getMeta("hunger")), thirst = share(p:getMeta("thirst")), stress = share(p:getMeta("stress")),
	}
end

Phone.app("health", {
	needs = CARE,
	limit = { look = 0.4, treat = 1 },
	ask = {
		look = health,
		-- Its own page, where bandages are used. The phone goes away first.
		treat = function(p)
			if not Phone.running(CARE) then return nil, "missing" end
			Phone.close(p)
			local ok, opened = pcall(call, CARE, "open", p.source)
			return ok and opened == true, "missing"
		end,
	},
	state = function(p)
		local all = health(p)
		return all, if all and all.bleeding then 1 else nil
	end,
})
LM.lifecycle.listen("leonidamp:bodycare:changed", function(source)
	local p = LM.players.getPlayer(source)
	local all = p and Phone.carried(p) and health(p)
	if not all then return end
	Phone.push(p, "health", "changed", all)
	Phone.badge(p, "health", if all.bleeding then 1 else 0)
end)
