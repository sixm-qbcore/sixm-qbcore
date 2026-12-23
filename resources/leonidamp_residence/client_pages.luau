-- Client. The card at a door and the page of a home, the marks on the map, what the phone asks for, and the options of
-- leonidamp_spotlight. Of "homes pages". Nothing is decided here: the server checks every action again.

local NAME = "leonidamp_residence"
local FAR = 60 -- metres: further away than this the way to a place is on the map, nearer it is a mark on the ground
local FOCUS_REACH = 2.5

local function has(api, name: string): boolean
	return type(api) == "table" and type(api[name]) == "function"
end
local paged = type(SendNUIMessage) == "function" and type(SetNuiFocus) == "function" and type(RegisterNUICallback) == "function"
local ground = has(marker, "set") and has(marker, "clear")

-- Other files of ours say why not with their own words.
local function why(reason: any): string
	for _, start in { "page_why_", "make_why_" } do
		if Homes.hasText(start .. tostring(reason)) then return Homes.say(start .. reason) end
	end
	return Homes.why(reason)
end
-- False when the game didn't take it.
local function waypoint(x: number, y: number, z: number): boolean
	return has(map, "waypoint") and map.waypoint(x, y, z) == true
end
local function here()
	local self = me()
	local entity = self and player(self.id)
	return entity and entity.pos, entity
end

---------------------------------------------------------------------------
-- The page: one at a time, for the door, the home and the creator
---------------------------------------------------------------------------

-- Page.open(mode, message), Page.shut(), Page.send(message), Page.on(what, function(data) return value | nil, reason end).
local Page = { mode = nil, works = paged, why = why, here = here }
Homes.page = Page
local handlers, shutting, last, look = {}, {}, nil, nil

function Page.on(what: string, fn) handlers[what] = fn end
function Page.onShut(fn) table.insert(shutting, fn) end
function Page.send(message)
	if paged then SendNUIMessage(message) end
end
local function clear(on: boolean)
	LM.core.clearScreen(NAME, on)
end
-- False when the page can't have the keys. The runtime gives a page with the focus the controller too.
local function focus(on: boolean): boolean
	clear(on)
	return SetNuiFocus(on, on) ~= false
end
local alive = false -- the page has said that it is there
local instead = nil -- what to do when it turns out not to be: the menus of the core
-- Up, with free hands, and nobody else's page or furniture in the way.
local function free(): boolean
	local data = LM.sdk.player and LM.sdk.player.metadata
	return LM.players.isLoaded() and type(data) == "table" and not data.isDead and not data.cuffed and not data.leonidamp_jail
		and not (type(Homes.decorating) == "function" and Homes.decorating())
end

-- Waits the first time. False: this game has no pages, or they can't have one now. `other`: called when the page doesn't come.
function Page.open(mode: string, message, other): boolean
	if not Page.usable() or not free() then return false end
	if not look then
		look = LM.events.callback("page_look") or {}
		if not Page.usable() or not free() then return false end -- that waited
	end
	local shared = LM.sdk.shared and LM.sdk.shared.config or {}
	local words = Homes.texts("page_")
	if mode == "staff" then
		for key, text in Homes.texts("make_") do words["make_" .. key] = text end
	end
	message.action, message.mode, message.words = "open", mode, words
	message.lang, message.dir, message.currency = LM.locale(Homes.locale), look.dir, shared.currency
	message.theme, message.motion = look.theme or "dark", look.motion or "full"
	Page.mode, last, instead = mode, message, other
	Page.send(message)
	if not focus(true) then
		Page.shut()
		return false
	end
	if not alive then LM.lifecycle.after(5000, function() Page.lost(message) end) end
	return true
end
-- The functions for pages are there also where the browser can't start: then nothing may stay hidden or held.
function Page.usable(): boolean
	return paged and not (type(IsNuiReady) == "function" and not alive and IsNuiReady() == false)
end
function Page.lost(message)
	if alive or last ~= message then return end
	local other = instead
	Page.shut()
	if other then other() end
end
function Page.shut(quiet: boolean?)
	if not Page.mode then return end
	Page.mode, last, instead = nil, nil, nil
	focus(false)
	if not quiet then Page.send({ action = "close" }) end
	for _, fn in shutting do fn() end
end
-- The page stays as it is, without the keys: staff walk.
function Page.rest(on: boolean)
	focus(not on)
end
Page.resting = false
Homes.shut = function() Page.shut() end

if paged then
	RegisterNUICallback("do", function(d, reply)
		local fn = type(d) == "table" and handlers[d.what]
		if not fn then return reply({ ok = false, text = why("invalid") }) end
		LM.events.thread(function()
			local ran, value, reason = pcall(fn, d)
			if not ran then
				reply({ ok = false, text = why("other") })
				error(value, 0)
			end
			if value == nil or value == false then return reply({ ok = false, text = why(reason) }) end
			reply({ ok = true, value = value })
		end)
	end)
	-- It was loaded, or loaded again, after it had been told to open.
	RegisterNUICallback("ready", function(_, reply)
		reply({ ok = true })
		alive = true
		if last then Page.send(last) end
	end)
	LM.lifecycle.every(700, function()
		if not Page.mode then return end
		if not free() then return Page.shut() end
		if Page.resting then return end
		clear(true) -- the core forgets it after some seconds
		if type(IsNuiFocused) == "function" and not IsNuiFocused() and not (has(input, "overlay_busy") and input.overlay_busy()) then
			if SetNuiFocus(true, true) == false then
				alive = false
				Page.lost(last)
			end
		end
	end)
end
Page.on("close", function()
	Page.shut(true)
	return true
end)

---------------------------------------------------------------------------
-- A home
---------------------------------------------------------------------------

local shown = nil -- id of the home on the page
local function called(entry): string return entry.label or entry.name end
local turn = 0 -- one more for each card asked for: a late answer is left

-- The entry as the server told it, and what only this game knows: the plan, how far things are, what can be done here.
local function complete(card)
	local view, at = Homes.nearby[card.id], here()
	local all = table.clone(card)
	all.near = view ~= nil
	if view then
		all.plan = { inside = view.inside, doors = view.doors, places = view.places, me = at and { x = at.x, y = at.y } }
		all.far = {}
		for place, spot in view.places or {} do
			all.far[place] = at and LM.sdk.distance(at, spot) or nil
		end
	end
	all.view = view ~= nil and card.state == "free" and type(view.inside) == "table" and has(camera, "set")
	all.me = LM.sdk.player and LM.sdk.player.citizenid
	all.inside = Homes.inside == card.id
	all.mayDecorate = type(Homes.decorate) == "function" and (card.own == true or (card.rights and card.rights.decorate) == true)
	return all
end
local function load(id: number)
	turn += 1
	local mine = turn
	local card, reason = LM.events.callback("card", id)
	if mine ~= turn or shown ~= id or Page.mode ~= "home" then return end
	if type(card) ~= "table" then return Page.send({ action = "refused", text = why(reason) }) end
	Page.send({ action = "card", card = complete(card) })
end

-- Homes.open(12), Homes.open(12, "money"): the card of a home, or its page for whoever has it or a key. False when this
-- game has no pages: then the menu of the core stands in.
function Homes.open(id: number, tab: string?): boolean
	if not Page.usable() or type(id) ~= "number" then return false end
	if Page.mode == "staff" then return true end
	LM.events.thread(function()
		local function menu() LM.network.send(Homes.CHANNEL .. "menu", id) end
		if Page.open("home", { id = id, tab = tab, entry = Homes.map[id] or Homes.nearby[id] }, menu) then
			shown = id
			load(id)
		elseif free() then
			menu()
		end
	end)
	return true
end
Page.on("again", function()
	if not shown then return nil, "not_found" end
	LM.events.thread(load, shown)
	return true
end)
Page.on("act", function(d)
	if type(d.action) ~= "string" or d.id ~= shown then return nil, "invalid" end
	local id = d.id
	local ok, reason = LM.events.callback("act", d.action, id, type(d.args) == "table" and d.args or {})
	if not ok and reason == "timeout" then reason = "unsure" end -- it may still have happened
	LM.events.thread(load, id)
	return ok, reason
end)
Page.on("people", function()
	if not Page.mode then return nil, "not_found" end
	return LM.events.callback("page_people")
end)

-- What changed near them: a door, a key, an owner. Once for several changes in a row.
local due = false
Homes.hook("nearby", function()
	if (Page.mode ~= "home" and Page.mode ~= "garage") or due then return end
	due = true
	LM.events.wait(300)
	due = false
	if Page.mode == "garage" then return Page.send({ action = "cars" }) end
	if shown and Page.mode == "home" then load(shown) end
end)

local function way(id: number): (boolean?, string?)
	local entry = Homes.map[id] or Homes.nearby[id]
	if not entry then return nil, "not_found" end
	if not waypoint(entry.x, entry.y, entry.z) then return nil, "noMap" end
	LM.events.notify(Homes.say("page_wayOn", { home = called(entry) }), 4000)
	return true
end
Page.way = way
Page.on("way", function(d) return way(tonumber(d.id) or shown or 0) end)

local pointed = 0
local function point(at)
	pointed += 1
	local mine = pointed
	marker.set("page", { x = at.x, y = at.y, z = at.z + 1.2, kind = "chevron", colour = "white", scale = 0.6 })
	LM.lifecycle.after(15000, function()
		if pointed == mine then marker.clear("page") end
	end)
end
-- The storage or the wardrobe: opened when they stand at it, else its mark shows where it is.
Page.on("use", function(d)
	local id, view = shown, shown and Homes.nearby[shown]
	local spot, at = view and type(d.place) == "string" and view.places and view.places[d.place], here()
	if not spot or not at then return nil, "no_place" end
	if LM.sdk.distance(at, spot) > FOCUS_REACH then
		local ok, reason = handlers.show(d)
		if ok then Page.shut(true) end -- the page shuts itself on a good answer
		return ok, reason
	end
	Page.shut(true)
	Homes.use(id, d.place)
	return true
end)
Page.on("show", function(d)
	local view = shown and Homes.nearby[shown]
	local spot, at = view and type(d.place) == "string" and view.places and view.places[d.place], here()
	if not spot or not at then return nil, "no_place" end
	if ground and LM.sdk.distance(at, spot) <= FAR then
		point(spot)
	elseif not waypoint(spot.x, spot.y, spot.z) then
		return nil, "noMap"
	end
	return true
end)

---------------------------------------------------------------------------
-- Cars: at a home's garage, or all of theirs
---------------------------------------------------------------------------

Page.on("cars", function(d)
	local data, reason = LM.events.callback("cars", tonumber(d.home)) -- nil: all of theirs
	if type(data) ~= "table" then return nil, reason end
	local at = here()
	for _, one in type(data.list) == "table" and data.list or {} do
		if at and type(one.x) == "number" and type(one.y) == "number" then one.far = LM.sdk.distance({ x = at.x, y = at.y, z = 0 }, { x = one.x, y = one.y, z = 0 }) end
	end
	return data
end)
Page.on("car", function(d)
	if type(d.action) ~= "string" then return nil, "invalid" end
	local ok, reason = LM.events.callback("car", d.action, d.vehicle, type(d.args) == "table" and d.args or {})
	if ok and d.action == "take" then LM.events.thread(Page.shut) end -- it stands behind the page
	return ok, if reason == "timeout" then "unsure" else reason
end)
Page.on("spot", function(d)
	local at = Homes.point({ x = d.x, y = d.y, z = 0 })
	if not at then return nil, "invalid" end
	if not waypoint(at.x, at.y, 0) then return nil, "noMap" end
	return true
end)
-- Homes.openGarage(12): the cars at a home's garage, also for whoever has a key to one car there. Without an id all of theirs.
-- False when this game has no pages: then the core's menu.
function Homes.openGarage(id: number?): boolean
	if not Page.usable() then return false end
	if Page.mode == "staff" then return true end
	LM.events.thread(function()
		local entry = id and (Homes.map[id] or Homes.nearby[id])
		if Page.open("garage", { id = id or false, name = entry and called(entry), me = LM.sdk.player and LM.sdk.player.citizenid },
			function() if id then LM.network.send(Homes.CHANNEL .. "menu", id, "garage") end end) then shown = id end
	end)
	return true
end
-- Furniture, lights and the rest are interior's own page: it opens as ours goes.
Page.on("decorate", function(d)
	if not shown or type(Homes.decorate) ~= "function" then return nil, "unable" end
	if Homes.inside ~= shown then return nil, "notInside" end
	local id = shown
	Page.shut(true)
	LM.events.thread(Homes.decorate, id, if type(d.tab) == "string" then d.tab else nil)
	return true
end)

---------------------------------------------------------------------------
-- Looking inside a home that is free: a camera at eye height, turned with the mouse
---------------------------------------------------------------------------

local eye = nil -- {x, y, z, yaw, pitch}
local function aim(ms: number): boolean
	local yaw, pitch = math.rad(eye.yaw), math.rad(eye.pitch)
	local flat = 5 * math.cos(pitch)
	return camera.set({ x = eye.x, y = eye.y, z = eye.z }, { x = eye.x - math.sin(yaw) * flat, y = eye.y + math.cos(yaw) * flat, z = eye.z + 5 * math.sin(pitch) }, 65, ms) == true
end
-- A place within the walls: their middle, or for a home with a wing the middle of one of its corners that is within.
local function middle(inside)
	local list, x, y = inside.corners, 0, 0
	for _, c in list do x += c.x / #list y += c.y / #list end
	local z = inside.bottom + math.min(1.8, (inside.top - inside.bottom) * 0.7)
	if Homes.isInside(inside, { x = x, y = y, z = z }) then return { x = x, y = y, z = z } end
	for i, c in list do
		local a, b = list[(i - 2) % #list + 1], list[i % #list + 1]
		local at = { x = (a.x + b.x + 2 * c.x) / 4, y = (a.y + b.y + 2 * c.y) / 4, z = z }
		if Homes.isInside(inside, at) then return at end
	end
	return nil
end
local function unlook()
	if not eye then return end
	eye = nil
	if has(camera, "clear") then camera.clear(300) end
end
Page.on("look", function()
	local view = shown and Homes.nearby[shown]
	if not view or view.state ~= "free" or type(view.inside) ~= "table" then return nil, "noView" end
	if not has(camera, "set") then return nil, "noCamera" end
	local at, door = middle(view.inside), view.doors[1]
	if not at then return nil, "noView" end
	-- As somebody sees it who came in: away from the main door.
	local yaw = door and math.deg(math.atan2(-(at.x - door.x), at.y - door.y)) or 0
	eye = { x = at.x, y = at.y, z = at.z, yaw = yaw, pitch = -4 }
	if not aim(500) then
		eye = nil
		return nil, "noCamera"
	end
	return true
end)
Page.on("turn", function(d)
	local x, y = tonumber(d.x), tonumber(d.y)
	if not eye or not x or not y or x ~= x or y ~= y then return nil, "noView" end
	eye.yaw = (eye.yaw - math.clamp(x, -180, 180)) % 360
	eye.pitch = math.clamp(eye.pitch + math.clamp(y, -90, 90), -60, 60)
	return aim(0)
end)
-- The page tells it when they stop looking; the creator uses the same word for the door under the hand.
Page.on("seen", function(d)
	if type(d.at) == "table" then return Page.mark ~= nil and Page.mark(d.at) or true end
	unlook()
	return true
end)
Page.onShut(function()
	shown = nil
	unlook()
end)

---------------------------------------------------------------------------
-- The map: own homes. Offers when the player asks for them, in the Map tab of the core or in the phone.
---------------------------------------------------------------------------

local MOST = 100 -- marks of one resource
local KINDS = {
	{ id = "own", text = "page_mapOwn", icon = "blip_house", colour = "red", now = "on" },
	{ id = "key", text = "page_mapKey", icon = "blip_house", colour = "white", now = "on" },
	{ id = "offers", text = "page_mapOffers", icon = "blip_app_property", colour = "green", now = "off" },
}
local chosen, drawn, asked = {}, nil, nil
local function kind_of(entry): string?
	if entry.mine == "own" or entry.mine == "key" then return entry.mine end
	return if entry.state == "free" then "offers" else nil
end
local function wanted(kind): boolean
	local state = chosen[kind.id] or kind.now
	if kind.id == "offers" and asked ~= nil then return asked end
	return state ~= "off"
end
local function marks()
	if not has(map, "marks") then return end
	local list, at = {}, here()
	if LM.players.isLoaded() and at then
		for i, kind in KINDS do
			if not wanted(kind) then continue end
			for _, entry in Homes.map do
				if kind_of(entry) ~= kind.id then continue end
				local name = called(entry)
				local cut = utf8.offset(name, 33)
				table.insert(list, { x = entry.x, y = entry.y, z = entry.z, kind = "place", label = name:sub(1, cut and cut - 1 or -1), icon = kind.icon, colour = kind.colour,
					rank = i, far = LM.sdk.distance(at, entry), id = entry.id })
			end
		end
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return if a.far ~= b.far then a.far < b.far else a.id < b.id
	end)
	local most, key = MOST, nil
	for _ = 1, 3 do -- an older game takes fewer
		local batch, said = {}, {}
		for i = 1, math.min(#list, most) do
			local m = list[i]
			batch[i] = { x = m.x, y = m.y, z = m.z, kind = m.kind, label = m.label, icon = m.icon, colour = m.colour }
			said[i] = m.id .. " " .. m.rank .. " " .. m.label .. " " .. m.x .. " " .. m.y
		end
		table.sort(said) -- walking past changes the order, not the marks
		key = table.concat(said, "|")
		if key == drawn then return end
		local ok, reason = pcall(map.marks, batch)
		if ok then
			drawn = if reason == false then nil else key
			return
		end
		local left = tonumber(tostring(reason):match("at most (%d+)"))
		if not left or left >= #batch then
			drawn = key
			return print("the marks of the homes were refused: " .. tostring(reason))
		end
		most = left
	end
end
local function choose(c)
	if type(c) ~= "table" or type(c.kinds) ~= "table" then return end
	-- What they pick there later counts more than what they asked the phone for.
	if asked ~= nil and c.kinds.offers ~= chosen.offers then asked = nil end
	chosen = c.kinds
end
if type(provide) == "function" then
	provide("blipsChosen", function(c)
		choose(c)
		marks()
	end)
end
LM.lifecycle.every(3000, function()
	if not LM.players.isLoaded() then return end
	local offer, counts = {}, {}
	for _, entry in Homes.map do
		local kind = kind_of(entry)
		if kind then counts[kind] = (counts[kind] or 0) + 1 end
	end
	for i, kind in KINDS do
		offer[i] = { id = kind.id, label = Homes.say(kind.text), icon = kind.icon, colour = kind.colour, count = counts[kind.id] or 0, now = kind.now }
	end
	choose((LM.core.blipKinds(NAME, Homes.say("page_map"), offer)))
	marks()
end)
Homes.hook("map", marks)

---------------------------------------------------------------------------
-- From the server: the phone, and staff
---------------------------------------------------------------------------

-- All homes they may enter, or only `one`.
local function lock_all(one: number?)
	local locked, left, reason = 0, 0, nil
	for id, entry in table.clone(Homes.map) do
		if not entry.mine or (one and id ~= one) then continue end
		if locked + left > 0 then LM.events.wait(350) end -- the server takes one at a time
		local ok, no = LM.events.callback("act", "lock", id, { on = true })
		if ok then locked += 1 else left += 1 reason = no end
	end
	if locked + left == 0 then return LM.events.notify(Homes.say("page_noneToLock"), 4000) end
	local text = Homes.say(if left > 0 then "page_someLocked" else "page_allLocked", { n = locked, left = left })
	LM.events.notify(if left > 0 then text .. ". " .. why(reason) else text, 5000)
end
LM.network.listen(Homes.CHANNEL .. "page", function(what, id, tab)
	if what == "open" and type(id) == "number" then
		Homes.open(id, if type(tab) == "string" then tab else nil)
	elseif what == "way" and type(id) == "number" then
		local ok, reason = way(id)
		if not ok then LM.events.notify(why(reason), 4000) end
	elseif what == "lock" then
		LM.events.thread(lock_all, if type(id) == "number" then id else nil)
	elseif what == "spot" and type(id) == "number" and type(tab) == "number" then
		local at = Homes.point({ x = id, y = tab, z = 0 })
		LM.events.notify(if at and waypoint(at.x, at.y, 0) then Homes.say("page_spotOn") else why("noMap"), 4000)
	elseif what == "cars" then
		Homes.openGarage()
	elseif what == "offers" then
		asked = not wanted(KINDS[3])
		LM.events.notify(Homes.say(if asked then "page_offersOn" else "page_offersOff"), 4000)
		marks()
	elseif what == "staff" and Homes.staffPage then
		Homes.staffPage(if type(id) == "number" then id else nil)
	end
end)
Page.on("staff", function(d)
	if not Homes.staffPage then return nil, "unable" end
	local id = tonumber(d.id)
	Page.shut(true)
	Homes.staffPage(id)
	return true
end)

---------------------------------------------------------------------------
-- leonidamp_spotlight, when it runs: the same as the key, by looking
---------------------------------------------------------------------------

local FOCUS = "leonidamp_spotlight"
local OPTIONS = { door = { "door", "lock", "ring" }, storage = { "storage" }, wardrobe = { "wardrobe" }, garage = { "garage" } }
local ICONS = { door = "home", lock = "lock", ring = "info", storage = "parcel", wardrobe = "shirt", garage = "car" }
local WORDS = { door = "page_focusDoor", lock = "page_focusLock", ring = "page_focusRing", storage = "page_focusStorage", wardrobe = "page_focusWardrobe", garage = "page_focusGarage" }
local added = {} -- id of a spec -> what it was made of

-- `n`: which door it is. The key is for the nearest one, a look is for this one.
local function picked(_, choice)
	local id = type(choice) == "table" and type(choice.data) == "table" and choice.data.home
	if type(id) ~= "number" or not Homes.nearby[id] then return end
	local what = choice.option
	if what == "door" then
		Homes.open(id)
	elseif what == "ring" then
		LM.events.thread(function()
			local ok, reason = LM.events.callback("act", "ring", id, {})
			LM.events.notify(if ok then Homes.say("page_did_ring") else why(reason), 3000)
		end)
	elseif type(Homes.use) == "function" and WORDS[what] then
		Homes.use(id, if what == "lock" then "door" else what, if what == "lock" then choice.data.door else nil)
	end
end
local function spec(id: number, view, place: string, at, n: number?)
	local options = {}
	for _, what in OPTIONS[place] do
		local mine = view.rights and view.rights.enter
		if (what == "lock" and not mine and Homes.inside ~= id) or (what == "ring" and (mine or view.state == "free" or view.state == "closed")) then continue end
		if what ~= "door" and what ~= "ring" and type(Homes.use) ~= "function" then continue end
		table.insert(options, { id = what, label = Homes.say(WORDS[what]), icon = ICONS[what] })
	end
	if #options == 0 then return nil end
	return { id = `home:{id}:{place}{n or ""}`, kind = "zone", at = { x = at.x, y = at.y, z = at.z }, radius = if place == "garage" then 2.5 else 1,
		distance = if place == "garage" then 5 else FOCUS_REACH, title = called(view), options = options, handler = picked, data = { home = id, door = n } }
end
local function focusing()
	if type(call) ~= "function" then return end
	local want = {}
	for id, view in Homes.nearby do
		for i, door in view.doors or {} do
			local s = if door.with then nil else spec(id, view, "door", door, door.n or i)
			if s then want[s.id] = s end
		end
		for place, at in view.places or {} do
			local s = OPTIONS[place] and spec(id, view, place, at)
			if s then want[s.id] = s end
		end
	end
	for id in table.clone(added) do
		if not want[id] then
			call(FOCUS, "remove", id)
			added[id] = nil
		end
	end
	for id, s in want do
		local said = `{s.title} {s.at.x} {s.at.y} {s.at.z}`
		for _, option in s.options do said ..= " " .. option.id end
		if added[id] == said then continue end
		local ok = call(FOCUS, "add", s)
		if ok ~= true then
			added[id] = nil
			return -- it doesn't run, or takes no more: tried again in a while
		end
		added[id] = said
	end
end
Homes.hook("nearby", focusing)
Homes.hook("inside", focusing) -- whoever is inside may open the door to get out, with a key or without
LM.lifecycle.every(5000, focusing)
local function anew()
	table.clear(added)
	focusing()
end
LM.lifecycle.listen("leonidamp:spotlight:ready", anew)
LM.lifecycle.listen("other_resource_started", function(name)
	if name == FOCUS then anew() end
end)

---------------------------------------------------------------------------

local function away()
	Page.shut()
	drawn = nil
	if has(map, "marks") then pcall(map.marks, {}) end
	if ground then marker.clear("page") end
end
LM.events.on("playerUnloaded", function()
	asked, look = nil, nil
	away()
end)
LM.lifecycle.listen("resource_stopping", function()
	for id in added do call(FOCUS, "remove", id) end
	away()
end)
LM.lifecycle.listen("resource_started", function() Page.send({ action = "close" }) end)
