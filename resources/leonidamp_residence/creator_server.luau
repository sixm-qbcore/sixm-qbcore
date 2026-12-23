-- Server. Staff make and change homes in the game, the look of the pages, and what the phone reads. Of "homes pages".
-- Every request comes from a player's game: who asks is checked first, then the shape of what they sent. What a home may
-- look like is checked in full by Homes.create and Homes.edit.

Config.pages = {
	theme = "dark", -- "dark", "light", or "auto": as the player's own system has it
	motion = "full", -- "reduced": nothing on the pages slides or rises
	dir = "ltr", -- "rtl": for a language that is written from right to left
	people = 4, -- metres to those shown when a key is given or a home is offered
	history = 20, -- lines of what happened to a home, in the creator
}

local pages = Config.pages
local CHANNEL = Homes.CHANNEL
local LIMITS = Homes.LIMITS

---------------------------------------------------------------------------
-- For everybody
---------------------------------------------------------------------------

LM.events.registerCallback("page_look", function()
	return { theme = pages.theme, motion = pages.motion, dir = pages.dir }
end)

-- Who stands beside them: a key and an offer go to one of these, and the server looks again when it is done.
LM.events.registerCallback("page_people", function(p)
	if not Homes.able(p) then return nil, "unable" end
	if not LM.events.cooldown(p.source, "people", 0.5) then return nil, "slow" end
	local list = {}
	for _, other in LM.players.nearbyPlayers(p.source, pages.people) do
		if #list >= 12 then break end
		table.insert(list, { source = other.source, name = other.fullname })
	end
	return list
end)

---------------------------------------------------------------------------
-- The creator
---------------------------------------------------------------------------

-- make("save", 0.5, function(p, ...) return value | nil, reason end): only for staff, and not faster than that.
local function make(name: string, pause: number, fn)
	LM.events.registerCallback("make_" .. name, function(p, ...)
		if not Homes.staff(p) then return nil, "not_allowed" end
		if not Homes.ready() then return nil, "not_ready" end
		if not LM.events.cooldown(p.source, "make_" .. name, pause) then return nil, "slow" end
		return fn(p, ...)
	end)
end
-- What a home has for which nothing was set.
make("usual", 0, function()
	return { slots = Config.storage.slots, weight = Config.storage.maxWeight, spaces = Config.cars and Config.cars.spaces, days = Config.rent.days }
end)
local function home_of(id: any)
	local home = type(id) == "number" and Homes.get(id)
	if not home then return nil, "not_found" end
	return home
end

-- What a page may have sent: only the fields of a home, of the right kind and not too many. Copied, so that nothing else goes on.
local KEYS = { name = "string", area = "string", kind = "string", price = "number", rent = "number", spaces = "number", slots = "number", weight = "number" }
local function point(at: any, heading: boolean?)
	if not Homes.point(at) then return nil end
	local h = at.h
	if h ~= nil and (type(h) ~= "number" or h ~= h or math.abs(h) > 100000) then return nil end
	return { x = at.x, y = at.y, z = at.z, h = if heading then h or 0 else nil }
end
local function shape(raw: any): (any, string?)
	if type(raw) ~= "table" then return nil, "invalid" end
	local out = {}
	for key, kind in KEYS do
		local value = raw[key]
		if value ~= nil and type(value) ~= kind then return nil, "bad_" .. key end
		if kind == "string" and value and #value > 160 then return nil, "bad_" .. key end
		out[key] = value
	end
	if type(raw.doors) ~= "table" or #raw.doors < 1 or #raw.doors > LIMITS.doors then return nil, "bad_doors" end
	out.doors = {}
	for i = 1, #raw.doors do
		local door = raw.doors[i]
		local at = point(door)
		if not at or type(door.id) ~= "string" or #door.id ~= 16 then return nil, "bad_doors" end
		if door.with ~= nil and type(door.with) ~= "number" then return nil, "bad_doors" end
		out.doors[i] = { id = door.id:lower(), x = at.x, y = at.y, z = at.z, with = door.with }
	end
	if raw.inside then
		local inside = raw.inside
		if type(inside) ~= "table" or type(inside.corners) ~= "table" or #inside.corners > LIMITS.corners then return nil, "bad_inside" end
		out.inside = { corners = {}, bottom = inside.bottom, top = inside.top }
		for i = 1, #inside.corners do
			local c = inside.corners[i]
			if type(c) ~= "table" then return nil, "bad_inside" end
			out.inside.corners[i] = { x = c.x, y = c.y }
		end
	else
		out.inside = false
	end
	if type(raw.places) ~= "table" then return nil, "bad_places" end
	out.places = {}
	for _, place in Homes.PLACES do
		local at = raw.places[place]
		if at then
			at = point(at, place == "garage" or place == "wake")
			if not at then return nil, "bad_places" end
		end
		out.places[place] = at or false
	end
	return out
end

-- A home with all of it, and what happened to it.
make("get", 0.15, function(_, id)
	local home, why = home_of(id)
	if not home then return nil, why end
	local all = {
		id = home.id, name = home.name, area = home.area, kind = home.kind, price = home.price, rent = home.rent, closed = home.closed,
		doors = home.doors, inside = home.inside,
		places = home.base, -- as staff set them, not where the occupant has put them
		state = Homes.state(home), tenure = home.tenure, owner = home.owner, ownerName = home.ownerName,
		label = home.label, spaces = home.spaces, slots = home.slots, weight = home.weight, missing = Homes.missing(home),
	}
	all.history = {}
	for i, row in Homes.history(id, pages.history) or {} do
		local key = "make_did_" .. tostring(row.action):gsub("%s", "_")
		local actor = LM.players.getPlayerByCitizenId(row.actor)
		all.history[i] = { at = row.at, actor = if actor then actor.fullname elseif row.actor == "server" then nil else row.actor,
			text = if Homes.hasText(key) then Homes.say(key) else row.action, detail = if row.detail ~= "" then row.detail else nil }
	end
	return all
end)

-- A new home (`id` false) is saved unfinished, and players see it after make_publish.
make("save", 0.5, function(p, id, raw)
	local draft, why = shape(raw)
	if not draft then return nil, why end
	if id == false then
		draft.closed = true
		return Homes.create(p, draft)
	end
	local home
	home, why = home_of(id)
	if not home then return nil, why end
	local ok
	ok, why = Homes.edit(p, id, draft)
	if not ok then return nil, why end
	return id
end)

make("publish", 0.3, function(p, id, on_)
	local home, why = home_of(id)
	if not home then return nil, why end
	if type(on_) ~= "boolean" then return nil, "invalid" end
	if not on_ and home.owner then return nil, "lived" end
	return Homes.edit(p, id, { closed = not on_ })
end)

make("evict", 0.5, function(p, id, reason, refund, tenure)
	local home, why = home_of(id)
	if not home then return nil, why end
	reason = type(reason) == "string" and #reason <= 800 and LM.sdk.trim((reason:gsub("%c", " "))) or ""
	local n = utf8.len(reason)
	if not n or n < 3 or n > 200 then return nil, "lackReason" end
	local who, name = home.owner, home.name
	local ok
	ok, why = Homes.evict(p, id, reason, refund == true, tenure) -- whom they saw on the page, and nobody who came after
	if not ok then return nil, why end
	local them = who and LM.players.getPlayerByCitizenId(who)
	if them then LM.ui.notify(them, Homes.say("make_evictedYou", { home = name, reason = reason }), "warning", 12000) end
	return true
end)

-- To a character beside the staff member (their number), or to anybody by the character's code. No money moves.
make("give", 0.5, function(p, id, to)
	local home, why = home_of(id)
	if not home then return nil, why end
	if type(to) == "number" then
		local them = LM.player(to)
		if not them or not p:isNear(them, pages.people) then return nil, "no_person" end
		to = them.citizenid
	end
	if type(to) ~= "string" or #to > 64 then return nil, "no_person" end
	return Homes.assign(p, id, LM.sdk.trim(to))
end)

make("remove", 0.5, function(p, id)
	local home, why = home_of(id)
	if not home then return nil, why end
	if home.owner then return nil, "occupied" end
	return Homes.remove(p, id)
end)

-- Which door it is: it swings open for a moment and goes back.
make("test", 0.5, function(p, door) return Homes.testDoor(p, door) end)

-- What already stands on the ground of an outline: places of the core, with which it can't be saved but as a business, and plants.
make("ground", 0.5, function(_, inside)
	local draft, why = shape({ doors = { { id = string.rep("1", 16), x = 0, y = 0, z = 0 } }, inside = inside, places = {} })
	if not draft then return nil, why end
	inside = draft.inside
	if not inside or #inside.corners < 3 or type(inside.bottom) ~= "number" or type(inside.top) ~= "number" then return nil, "bad_inside" end
	for _, c in inside.corners do
		if not Homes.point({ x = c.x, y = c.y, z = 0 }) then return nil, "bad_inside" end
	end
	local found = Homes.inTheWay(inside)
	return { places = { table.unpack(found.places, 1, math.min(#found.places, 8)) }, plants = found.plants }
end)

-- To the main door, in front of it.
make("goto", 1, function(p, id)
	local home, why = home_of(id)
	if not home then return nil, why end
	if not Homes.able(p) then return nil, "unable" end
	local door = home.doors[1]
	Homes.log(p.citizenid, id, "visited", "")
	return LM.character.teleport(p, { x = door.x, y = door.y, z = door.z })
end)

LM.events.registerCommand("homes", { playersOnly = true, permission = Config.staff, help = function() return Homes.say("helpHomes") end }, function(ctx)
	LM.network.send(ctx.source, CHANNEL .. "page", "staff")
end)

---------------------------------------------------------------------------
-- The phone
---------------------------------------------------------------------------

local OFFERS = 24 -- the nearest, on the phone
-- call("leonidamp_residence", "phoneStatus", source, citizen id): what the app "Homes" shows. Nil: it isn't them, or not ready.
provide("phoneStatus", function(source, citizenid)
	local p = LM.player(source)
	if not p or p.citizenid ~= citizenid or not Homes.ready() then return nil end
	local at, mine, offers = p:position(), {}, {}
	for id, home in Homes.all() do
		local own, state = home.owner == citizenid, Homes.state(home)
		local key = not own and home.owner ~= nil and home.keys[citizenid] ~= nil
		if not own and not key and state ~= "free" then continue end
		local garage = if home.places.garage then Homes.spaces(home) else nil
		local row = { kind = home.kind, garage = garage, id = id, name = if own or key then home.label or home.name else home.name, area = home.area, state = state, price = home.price, rent = home.rent,
			distance = at and LM.sdk.distance(at, home.doors[1]) or nil }
		if own or key then
			row.mine, row.locked = if own then "own" else "key", Homes.isLocked(home) == true
			row.keys = 0
			for _ in if own then home.keys else {} do row.keys += 1 end
			row.paidUntil = if own and home.rented then home.paidUntil else nil
			table.insert(mine, row)
		else
			table.insert(offers, row)
		end
	end
	table.sort(mine, function(a, b) return if a.mine ~= b.mine then a.mine == "own" else a.id < b.id end)
	table.sort(offers, function(a, b)
		local x, y = a.distance or math.huge, b.distance or math.huge
		return if x ~= y then x < y else a.id < b.id
	end)
	return { mine = mine, free = #offers, offers = { table.unpack(offers, 1, math.min(#offers, OFFERS)) } }
end)
local ASKS = { open = true, way = true, lock = true, offers = true, cars = true, spot = true, staff = true }
LM.lifecycle.listen("leonidamp:phone:homes", function(source, citizenid, action, id, tab)
	local p = LM.player(source)
	if not p or p.citizenid ~= citizenid or not ASKS[action] then return end
	if action == "staff" and not Homes.staff(p) then return end
	LM.network.send(source, CHANNEL .. "page", action, id, tab)
end)
