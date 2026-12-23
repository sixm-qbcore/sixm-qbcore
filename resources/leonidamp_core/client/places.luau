-- Places near the player: the prompt, the key, and the marks on the map.

Places = {}

local all = {}
local near = nil

-- A spot of another resource's own, such as the next door of a round: it asks for our prompt while the player
-- stands there, says it again at least once a second, and hears whether the key was pressed meanwhile. Second value:
-- whether a menu, a form or a screen of ours is open, also one the player walks about with, or anybody cleared the
-- screen. Third: the same without the cleared screen, for whoever cleared it. One at a time, the first to ask; but
-- whoever has a list open (holdNumbers) goes before it, so that the key is the list's.
local guest = nil -- {name, till, pressed, place}
if type(provide) == "function" then
	provide("prompt", function(name, text)
		if type(name) ~= "string" or name == "" or #name > 64 then
			return false
		end
		local ours = Page.isOpen()
		local open = ours or Page.clear()
		local here = guest and now() < guest.till and guest or nil
		local wants = type(text) == "string" and text ~= ""
		if here and here.name ~= name then
			if not (wants and Places.holdsNumbers(name)) then
				return false, open, ours -- another one has it
			end
			here = nil
		elseif not wants then
			guest = nil
			return false, open, ours
		end
		if not here or here.place.prompt ~= Page.short(text) then
			here = { name = name, till = 0, pressed = false, place = { prompt = Page.short(text), guest = true } }
		end
		local pressed = here.pressed
		here.till, here.pressed = now() + 1, false
		guest = here
		return pressed, open, ours
	end)
end

-- What isn't a place but gets the same prompt and key while the player stands there, such as things on the ground:
-- one of each kind, {id, x, y, z, radius, prompt}, nil for none. `run`: what the key does, with the id.
local spots = {}
function Places.spot(kind: string, spot, run: (any) -> ())
	local old = spots[kind]
	-- The same one stays the same: its prompt isn't drawn again.
	if not spot or not old or old.id ~= spot.id or old.prompt ~= spot.prompt or old.x ~= spot.x or old.y ~= spot.y or old.z ~= spot.z or old.radius ~= spot.radius or old.run ~= run then
		spots[kind] = spot and { id = spot.id, x = spot.x, y = spot.y, z = spot.z, radius = spot.radius, prompt = spot.prompt, run = run }
	end
end

local function position()
	local self = me()
	local p = self and player(self.id)
	return p and p.pos
end

local function mine(place): boolean
	local p = LeonidaMP.player
	return p ~= nil
		and (not place.job or place.job == p.job.name)
		and (not place.gang or place.gang == p.gang.name)
end

local function show_prompt(place)
	Page.show("prompt", { visible = true, key = Page.keyLabel("interact"), text = place.prompt })
end

-- The prompt follows the keyboard or the controller, whichever was used last.
Page.onInput(function()
	if near then
		show_prompt(near)
	end
end)

local function set_near(place)
	if near == place then
		return
	end
	near = place
	-- The key of places is the game's own for taking cover: they would run off to a wall.
	Body.block("place", { "INPUT_COVER" }, place ~= nil and Page.settings.keys.interact == "e")
	if place then
		show_prompt(place)
		if not Page.works then
			ui.notify(`[{Page.keyLabel("interact")}] {place.prompt}`, 2500)
		end
	else
		Page.hide("prompt", { visible = false })
	end
end

-- The game's own map and menus are over everything: its keys are its own there.
local function title_menu(): boolean
	return type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() == true
end

local function refresh_prompt()
	local at = LeonidaMP.player and not Body.down and not Page.isOpen() and not Page.clear() and not title_menu() and position()
	if not at then
		return set_near(nil)
	end
	if guest and now() < guest.till then return set_near(guest.place) end
	guest = nil
	local best, least = nil, math.huge
	for _, place in all do
		local d = not place.mapOnly and LeonidaMP.distance(place, at)
		if d and d <= place.radius and d < least and mine(place) then
			best, least = place, d
		end
	end
	for _, spot in spots do
		local d = LeonidaMP.distance(spot, at)
		if d and d <= spot.radius and d < least then best, least = spot, d end
	end
	set_near(best)
end
set_interval(200, refresh_prompt)

net.on("leonidamp:client:places", function(list)
	all = type(list) == "table" and list or {}
	Places.redraw = true
	-- A key pressed before the next proximity check must not use an old place.
	if near then
		refresh_prompt()
	end
end)

local function usePrompt()
	if near.run then
		near.run(near.id)
	elseif near.guest then
		guest.pressed = true
	else
		net.emit("leonidamp:place:use", near.id)
	end
end

function Places.radialUse()
	refresh_prompt()
	if near then return usePrompt() end
	Page.notify({text="No interaction nearby.",type="info"})
end

on("tick", function()
	if near and Page.pressed("interact") and not title_menu() and not Page.clear() and not Page.isOpen() and not Body.down then
		local shown = near
		refresh_prompt()
		if not near or near ~= shown then return end
		usePrompt()
	end
end)

local function resetPrompts()
	guest = nil
	table.clear(spots)
	set_near(nil)
end
net.on("leonidamp:client:again", resetPrompts)
net.on("leonidamp:client:unload", resetPrompts)

-- Map-only places have first choice. Older clients can accept 20 marks or
-- plain points only. Learn that from the API, never from a build number.
local MAX_MARKS = 100
local shown, icons, limit = "", true, MAX_MARKS
local retry = 0

-- The colours of the game's own marks. LeonidaMP has one list for what stands on a pin and one for the
-- small pictures without: those are all black until they get a colour. An older LeonidaMP reads neither.
local ON_PIN = { white = true, black = true, blue = true, green = true, pink = true, purple = true, red = true, teal = true, yellow = true }
local BARE = { white = true, grey = true, blue = true, green = true, pink = true, purple = true, red = true, teal = true, yellow = true }
-- What has no pin, by the beginning of its name (docs/leonidamp_core/blips.md shows them all; tools/blips.mjs checks this).
local NO_PIN = {
	"ambient_", "emoji_", "app_", "overlay_", "heat_", "compass_", "vehicle_", "bag", "cash", "npc", "wanted_", "objective", "weapon_",
	"car", "taxi", "van", "boat", "bicycle", "motorcycle", "heli", "plane", "parking", "waypoint", "lock", "clock", "complete", "north",
	"law", "sonar", "warning_", "robbery_", "tip_", "collectible_",
}
local PIN_AFTER_ALL = { vehicle_stolen = true, collectible_card = true, weapon_warning_grenade = true }
local function bare(icon: string): boolean
	local name = icon:match("^blip_(.+)$")
	for _, start in name and not PIN_AFTER_ALL[name] and NO_PIN or {} do
		if name:sub(1, #start) == start then
			return true
		end
	end
	return false
end

local function mark(p, style: string)
	local cut = utf8.offset(p.label, 33)
	local m = { x = p.x, y = p.y, z = p.z, kind = "after", label = p.label:sub(1, cut and cut - 1 or -1) }
	if p.mapOnly then
		style = "icon"
	end
	if style == "race" then
		m.kind = "start"
	elseif style == "icon" and icons then
		m.kind, m.icon = "place", p.icon
		-- Fall back to name prefixes for custom icons and older servers.
		local noPin = if type(p.pin) == "boolean" then not p.pin else p.icon and bare(p.icon)
		if p.icon and noPin then
			m.icon_colour = if BARE[p.colour] then p.colour else "white"
		elseif p.icon and ON_PIN[p.colour] then
			m.colour = p.colour
		end
	end
	return m
end

set_interval(1000, function()
	local at = LeonidaMP.player and position()
	local list = {}
	for _, place in at and all or {} do
		if not place.mapOnly and mine(place) then
			table.insert(list, place)
		end
	end
	World.draw(list, at)
end)

local function closer(a, b)
	return a.distance < b.distance or (a.distance == b.distance and a.id < b.id)
end

local listed = {}
local function draw(list, style)
	local marks = {}
	for i = 1, math.min(#list, limit) do
		marks[i] = mark(list[i], style)
		marks[i].listed = listed[i]
	end
	local ok, why = pcall(map.marks, marks)
	if ok then
		return
	end
	local message = tostring(why)
	local count = tonumber(message:match("at most (%d+) %a+ marks"))
	if count and count < #marks then
		-- Another resource may give slots back. Try the full list later
		-- on the existing interval, without a new timer or a busy retry.
		if message:find("marks left", 1, true) then
			retry = 5
		end
		limit = count
	elseif icons and (message:find("icon", 1, true) or message:find("kind", 1, true)) then
		icons = false
	elseif #marks > 20 then
		limit = 20
	elseif icons then
		icons = false
	else
		return
	end
	Places.redraw = true
end

local list, nearby, ids = {}, {}, {}
local shownStyle
local function selection(pins, blips)
	-- Pins and interactions are each sorted by distance. Merge just the
	-- first twelve for the shared map list without changing pin priority.
	table.clear(listed)
	table.clear(ids)
	local visible = math.min(#list, limit)
	pins = math.min(pins, visible)
	if blips.listed ~= false then
		local pin, interaction = 1, pins + 1
		for _ = 1, math.min(visible, 12) do
			if pin <= pins and (interaction > visible or closer(list[pin], list[interaction])) then
				listed[pin] = true
				pin += 1
			else
				listed[interaction] = true
				interaction += 1
			end
		end
	end
	-- A new payload already forces a redraw. While moving, compare just
	-- the selected IDs before building any mark tables or clipping labels.
	for i = 1, visible do
		-- Place IDs are integers. Keep the low bit for row membership.
		ids[i] = list[i].id * 2 + (listed[i] and 1 or 0)
	end
	table.sort(ids)
	return table.concat(ids, "|")
end

local groups = {} -- the kinds other resources draw by themselves: owner -> {title, kinds, till}
local trial = nil -- while they are choosing, before it is saved
local function choices()
	local saved = type(Page.settings) == "table" and type(Page.settings.ui) == "table" and Page.settings.ui.map
	local c = trial or type(saved) == "table" and saved or {}
	return { kinds = type(c.kinds) == "table" and c.kinds or {}, nearest = c.nearest ~= false }
end

-- Ours by what they are called, in whole letters: the server keeps no broken ones.
local function key_of(place): string
	if place.mapKey then return place.mapKey end
	local cut = utf8.offset(place.label, 33)
	place.mapKey = "place." .. place.label:sub(1, cut and cut - 1 or -1)
	return place.mapKey
end

local function has_blip(place): boolean
	-- Its icon may be for everyone while its use stays for its job (a company's showroom).
	return place.blip and (place.seen == "everyone" or mine(place))
		and (place.mapOnly or (Page.settings.blips or {}).enabled)
end

-- What the Map tab shows: those of other resources first, then the places of this server.
function Places.kinds()
	local out, owners = {}, {}
	for owner, g in groups do
		if now() < g.till then
			table.insert(owners, owner)
		end
	end
	table.sort(owners)
	for _, owner in owners do
		table.insert(out, { title = groups[owner].title, kinds = groups[owner].kinds })
	end
	local own, by = {}, {}
	for _, place in Page.settings and all or {} do
		if has_blip(place) then
			local kind = by[place.label]
			if kind then
				kind.count += 1
			elseif #own < 100 then
				kind = { key = key_of(place), label = place.label, icon = place.icon, colour = place.colour, count = 1, now = "on" }
				by[place.label] = kind
				table.insert(own, kind)
			end
		end
	end
	table.sort(own, function(a, b)
		return a.label:lower() < b.label:lower()
	end)
	if #own > 0 then
		table.insert(out, { own = true, kinds = own })
	end
	return out
end

-- A resource with blips of its own puts their kinds in the Map tab: {{id, label, icon?, colour?, count?, now}}, where
-- `now` is how it has them without a choice: "off", "on" or "always". Said again every few seconds, and gone after 10.
-- It hears what the player chose: {kinds = {[id] = "off" | "on" | "always"}, nearest = boolean}, now and from its own
-- "blipsChosen" when that changes.
local STATES = { off = true, on = true, always = true }
local function chosen(owner: string)
	local c, out = choices(), {}
	for _, kind in groups[owner].kinds do
		out[kind.id] = c.kinds[kind.key]
	end
	return { kinds = out, nearest = c.nearest }
end
if type(provide) == "function" then
	provide("blipKinds", function(owner, title, kinds)
		if type(owner) ~= "string" or not owner:match("^[%w_%-]+$") or #owner > 40 or type(kinds) ~= "table" then
			return nil
		end
		local list = {}
		for i, k in ipairs(kinds) do
			if i <= 60 and type(k) == "table" and type(k.id) == "string" and k.id:match("^[%w_%-]+$") and #k.id <= 30 and type(k.label) == "string" then
				table.insert(list, {
					id = k.id, key = owner .. "." .. k.id, label = k.label:sub(1, 60), count = tonumber(k.count),
					icon = type(k.icon) == "string" and k.icon or nil, colour = type(k.colour) == "string" and k.colour or nil,
					now = STATES[k.now] and k.now or "on", three = true,
				})
			end
		end
		groups[owner] = { title = type(title) == "string" and title:sub(1, 60) or owner, kinds = list, till = now() + 10 }
		return chosen(owner)
	end)
end

local draw_blips
-- Shown at once while they choose; nil: what is saved counts again.
function Places.try(wanted: any)
	trial = type(wanted) == "table" and wanted or nil
	draw_blips()
	for owner, g in type(call) == "function" and groups or {} do
		if now() < g.till then
			call(owner, "blipsChosen", chosen(owner))
		end
	end
end

function draw_blips()
	if type(map) ~= "table" or type(map.marks) ~= "function" or not Page.settings then
		return
	end
	local blips = Page.settings.blips or {}
	local wanted = choices().kinds
	local at = LeonidaMP.player and position()
	table.clear(list)
	table.clear(nearby)
	if retry > 0 then
		retry -= 1
		if retry == 0 then
			limit, Places.redraw = MAX_MARKS, true
		end
	end
	if at then
		for _, place in all do
			if has_blip(place) and wanted[key_of(place)] ~= "off" then
				place.distance = LeonidaMP.distance(place, at)
				table.insert(if place.mapOnly then list else nearby, place)
			end
		end
		table.sort(list, closer)
		if #list < limit then
			table.sort(nearby, closer)
		end
	end
	local pins = math.min(#list, limit)
	for i = 1, math.min(#nearby, tonumber(blips.max) or 0, limit - #list) do
		table.insert(list, nearby[i])
	end
	-- One pass normally. A quota and an icon refusal can both occur on old clients.
	for _ = 1, 4 do
		local key = selection(pins, blips)
		if key == shown and shownStyle == blips.style and not Places.redraw then return end
		shown, shownStyle, Places.redraw = key, blips.style, false
		draw(list, blips.style)
		if not Places.redraw then return end
	end
end
set_interval(2000, draw_blips)

LeonidaMP.on("playerUnloaded", function()
	trial = nil
	set_near(nil)
end)
