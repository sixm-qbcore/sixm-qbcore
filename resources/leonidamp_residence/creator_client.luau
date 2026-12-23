-- Client. Staff make and change homes: the doors this game sees, where they stand, and setting points while walking.
-- Of "homes pages". The server decides who is staff and checks everything a home is made of.

local NAME = "leonidamp_residence"
local Page = Homes.page
local LOOK = 25 -- metres around them in which doors are listed
local REACH = 3 -- metres to the door that is picked while walking
local CLOSE, SHOWN = 70, 14 -- the game keeps 16 marks on the ground at once, within 75 metres
local ground = type(marker) == "table" and type(marker.set) == "function" and type(marker.clear) == "function"
local HIGH = { least = 8, most = 90, usual = 28 } -- metres of the camera above the floor
local AWAY = 60 -- metres it may be from where they stand: the world is loaded round them, not round the camera
local PLACE = { storage = "blue", wardrobe = "white", garage = "green", wake = "yellow" }

local function near_by(radius: number)
	if type(world) ~= "table" or type(world.doors) ~= "function" then return nil, "noDoors" end
	local ran, list = pcall(world.doors, radius)
	if not ran or type(list) ~= "table" then return nil, "noDoors" end
	return list
end
-- Where they stand. On the way they face: the vehicle's for the bay, their own beside the bed.
local function standing()
	local at, entity = Page.here()
	if not at then return nil, "unable" end
	return { x = at.x, y = at.y, z = at.z, h = tonumber(entity.heading) or 0 }
end
-- The homes' doors that this game knows of: an id isn't told, but no two doors stand at one spot.
local function home_at(door): number?
	for id, view in Homes.nearby do
		for _, d in view.doors or {} do
			if LM.sdk.distance(d, door) < 0.3 then return id end
		end
	end
	return nil
end
local function door_row(d)
	return { id = d.id, x = d.x, y = d.y, z = d.z, distance = d.distance, locked = d.locked, closed = d.closed, home = home_at(d) }
end

---------------------------------------------------------------------------
-- Marks on the ground: what the draft has, and the door under the hand
---------------------------------------------------------------------------

local spots, drawn = {}, {} -- {key, x, y, z, colour, scale}, key -> said
local function draw()
	if not ground then return end
	local at, list = Page.here(), {}
	for _, spot in at and spots or {} do
		local far = LM.sdk.distance(at, spot)
		if far < CLOSE then table.insert(list, { spot = spot, far = far }) end
	end
	table.sort(list, function(a, b) return a.far < b.far end)
	local keep = {}
	for i = 1, math.min(#list, SHOWN) do
		local s = list[i].spot
		keep[s.key] = true
		local said = `{s.x} {s.y} {s.z} {s.colour}`
		if drawn[s.key] ~= said and pcall(marker.set, "make" .. s.key, { x = s.x, y = s.y, z = s.z, colour = s.colour, scale = s.scale, kind = s.kind }) then drawn[s.key] = said end
	end
	for key in table.clone(drawn) do
		if not keep[key] then
			marker.clear("make" .. key)
			drawn[key] = nil
		end
	end
end
local function read(draft: any)
	spots = {}
	if type(draft) ~= "table" then return draw() end
	local floor = 0
	for i, d in type(draft.doors) == "table" and draft.doors or {} do
		if Homes.point(d) then
			floor = if i == 1 then d.z else floor
			table.insert(spots, { key = "d" .. i, x = d.x, y = d.y, z = d.z, colour = if i == 1 then "red" else "white", scale = 0.4 })
		end
	end
	for i, c in type(draft.corners) == "table" and draft.corners or {} do
		if type(c) == "table" and Homes.point({ x = c.x, y = c.y, z = floor }) then
			table.insert(spots, { key = "c" .. i, x = c.x, y = c.y, z = tonumber(c.z) or floor, colour = "blue", scale = 0.25 })
		end
	end
	for place, colour in PLACE do
		local at = type(draft.places) == "table" and draft.places[place]
		if Homes.point(at) then table.insert(spots, { key = place, x = at.x, y = at.y, z = at.z - 0.95, colour = colour, scale = 0.6 }) end
	end
	-- The way a car faces that comes out.
	local bay = type(draft.places) == "table" and draft.places.garage
	if Homes.point(bay) and tonumber(bay.h) then
		local h = math.rad(bay.h)
		for i = 1, 2 do table.insert(spots, { key = "way" .. i, x = bay.x - math.sin(h) * i * 1.6, y = bay.y + math.cos(h) * i * 1.6, z = bay.z - 0.95, colour = "green", scale = 0.6 - i * 0.18 }) end
	end
	draw()
end
local marked = 0
function Page.mark(at: any): boolean
	if not ground or not Homes.point(at) then return true end
	marked += 1
	local mine = marked
	pcall(marker.set, "makehand", { x = at.x, y = at.y, z = at.z + 1.4, kind = "chevron", colour = "yellow", scale = 0.5 })
	LM.lifecycle.after(4000, function()
		if marked == mine then marker.clear("makehand") end
	end)
	return true
end

---------------------------------------------------------------------------
-- Walking: the sheet makes room, the key sets a point, Backspace brings the sheet back
---------------------------------------------------------------------------

-- The key that sets it is in the core's prompt, as the player has it set, or their controller's.
local walk = nil -- {step, n}
local KEYS = { doors = "make_keyDoor", inside = "make_keyCorner" }
local WORDS = { doors = "make_stripDoors", inside = "make_stripInside" }
local function strip()
	if not walk then return Page.send({ action = "strip" }) end
	local place = Homes.PLACES[table.find(Homes.PLACES, walk.step) or 0]
	Page.send({ action = "strip", title = Homes.say(if place then "page_" .. place else "make_step_" .. walk.step),
		text = Homes.say(WORDS[walk.step] or "make_stripPlace", { n = walk.n }),
		keys = { { key = "Backspace", text = Homes.say("make_keyBack") } } })
end
local function stop()
	if not walk then return end
	walk = nil
	Homes.busy, Page.resting = false, false
	LM.core.prompt(NAME .. ":make", false)
	strip()
end
local function return_()
	stop()
	Page.send({ action = "back" })
	Page.rest(false)
end
local function set()
	if walk.step == "doors" then
		local list, why = near_by(REACH)
		if not list or not list[1] then return LM.events.notify(Page.why(why or "noDoor"), 3000) end
		local door = door_row(list[1])
		if door.home then return LM.events.notify(Page.why("taken"), 3000) end
		return Page.send({ action = "point", step = "doors", at = door })
	end
	local at = standing()
	if not at then return end
	Page.send({ action = "point", step = walk.step, at = at })
	if walk.step ~= "inside" then return_() end
end
local function pressed(key: string): boolean
	if type(input) ~= "table" or type(input.pressed) ~= "function" then return false end
	if type(input.overlay_busy) == "function" and input.overlay_busy() then return false end
	local ran, down = pcall(input.pressed, key)
	return ran and down == true
end
LM.lifecycle.every(150, function()
	if not walk then return end
	if LM.core.prompt(NAME .. ":make", Homes.say(KEYS[walk.step] or "make_keyPlace")) == true then set() end
end)
LM.lifecycle.listen("tick", function()
	if walk and pressed("backspace") then return_() end
end)
LM.lifecycle.every(1000, function()
	if #spots > 0 or next(drawn) then draw() end
end)
Page.on("walk", function(d)
	if Page.mode ~= "staff" or (d.step ~= "doors" and d.step ~= "inside" and not PLACE[d.step]) then return nil, "invalid" end
	if d.step == "doors" then
		local list, why = near_by(REACH)
		if not list then return nil, why end
	end
	walk = { step = d.step, n = tonumber(d.n) or 0 }
	Homes.busy, Page.resting = true, true
	Page.rest(true)
	strip()
	return true
end)
Page.on("tally", function(d)
	if walk then
		walk.n = tonumber(d.n) or walk.n
		strip()
	end
	return true
end)

---------------------------------------------------------------------------
-- The sheet
---------------------------------------------------------------------------

local function entries()
	local list = {}
	for _, entry in Homes.map do table.insert(list, entry) end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end
-- Homes.staffPage(12): the creator, with a home picked. /homes, and "Edit" on a card. While they walk it brings the sheet back.
function Homes.staffPage(id: number?)
	if walk then return return_() end
	if Page.mode == "staff" then return end
	LM.events.thread(function()
		local ok = Page.open("staff", { list = entries(), limits = Homes.LIMITS, usual = LM.events.callback("make_usual"), id = id })
		if not ok then
			Page.send({ action = "close" }) -- the card it was asked from
			LM.events.notify(Page.why("unable"), 4000)
		end
	end)
end
local due = false
Homes.hook("map", function()
	if Page.mode ~= "staff" or due then return end
	due = true
	LM.events.wait(200)
	due = false
	if Page.mode == "staff" then Page.send({ action = "list", list = entries() }) end
end)

local function ask(name: string, ...)
	return LM.events.callback("make_" .. name, ...)
end
Page.on("get", function(d) return ask("get", d.id) end)
Page.on("save", function(d) return ask("save", d.id or false, d.draft) end)
Page.on("publish", function(d) return ask("publish", d.id, d.on) end)
Page.on("evict", function(d) return ask("evict", d.id, d.reason, d.refund == true, d.tenure) end)
Page.on("give", function(d) return ask("give", d.id, d.to) end)
Page.on("ground", function(d) return ask("ground", d.inside) end)
Page.on("goto", function(d) return ask("goto", d.id) end)
Page.on("remove", function(d) return ask("remove", d.id) end)
Page.on("test", function(d) return ask("test", d.door) end)
Page.on("marks", function(d)
	read(d.draft)
	return true
end)
Page.on("here", standing)
Page.on("doors", function()
	local list, why = near_by(LOOK)
	if not list then return nil, why end
	local rows = {}
	for i = 1, math.min(#list, 24) do rows[i] = door_row(list[i]) end
	return rows
end)
-- The name of the street, for the field that is still empty.
Page.on("street", function()
	if type(map) ~= "table" or type(map.location) ~= "function" then return "" end
	local ran, at = pcall(map.location)
	return ran and type(at) == "table" and type(at.street) == "string" and at.street or ""
end)

---------------------------------------------------------------------------
-- The outline from above: the camera looks straight down, the page sets corners by clicks
---------------------------------------------------------------------------

local sky = nil -- {x, y, z: the floor, high}
local function land()
	if not sky then return end
	sky = nil
	if type(camera) == "table" and type(camera.clear) == "function" then camera.clear(300) end
end
-- Where the floor is on the screen: a place on it, and what a metre east and a metre north are. Asked of the game itself, so
-- that no lens has to be known. Nil when it can't say.
local function lens()
	local step = sky.high * 0.2 -- always within the picture: a place outside of it has no answer
	local ran, s = pcall(world.project, { sky.x, sky.y, sky.z, sky.x + step, sky.y, sky.z, sky.x, sky.y + step, sky.z })
	if not ran or type(s) ~= "table" then return nil end
	for i = 1, 6 do
		if type(s[i]) ~= "number" or s[i] ~= s[i] or s[i] == -1 then return nil end
	end
	local out = { x = sky.x, y = sky.y, z = sky.z, sx = s[1], sy = s[2], ax = (s[3] - s[1]) / step, ay = (s[4] - s[2]) / step, bx = (s[5] - s[1]) / step, by = (s[6] - s[2]) / step }
	return if math.abs(out.ax * out.by - out.bx * out.ay) > 1e-9 then out else nil
end
local function number(v: any, most: number): number
	local n = tonumber(v)
	return if n and n == n then math.clamp(n, -most, most) else 0
end
Page.on("sky", function(d)
	if d.on ~= true then
		land()
		return true
	end
	local at = Page.here()
	if Page.mode ~= "staff" or not at then return nil, "unable" end
	if type(camera) ~= "table" or type(camera.set) ~= "function" or type(world) ~= "table" or type(world.project) ~= "function" then return nil, "noCamera" end
	if not sky then
		local start = type(d.at) == "table" and Homes.point({ x = d.at.x, y = d.at.y, z = 0 })
		sky = { x = if start then start.x else at.x, y = if start then start.y else at.y, z = at.z - 1.2, high = HIGH.usual }
	end
	if tonumber(d.z) then sky.z = math.clamp(number(d.z, 100000), at.z - AWAY, at.z + AWAY) end
	sky.x = math.clamp(sky.x + number(d.dx, 50), at.x - AWAY, at.x + AWAY)
	sky.y = math.clamp(sky.y + number(d.dy, 50), at.y - AWAY, at.y + AWAY)
	sky.high = math.clamp(sky.high * 1.15 ^ number(d.zoom, 5), HIGH.least, HIGH.most)
	-- Not quite straight down: a view along the axis of up has no north.
	if camera.set({ x = sky.x, y = sky.y, z = sky.z + sky.high }, { x = sky.x, y = sky.y + sky.high * 0.002, z = sky.z }, 50, 0) ~= true then
		land()
		return nil, "noCamera"
	end
	LM.events.wait(60) -- the picture has to be drawn from there first
	local seen = sky and lens()
	if not seen then
		land()
		return nil, "noCamera"
	end
	return seen
end)

Page.onShut(function()
	stop()
	land()
	read(nil)
	if ground then marker.clear("makehand") end
end)
