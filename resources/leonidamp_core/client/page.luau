-- The page's other half: what it should show is kept here, so it can be shown
-- again if the browser unloads or restarts, and focus follows what is open.

Page = {
	works = false, -- the page has said it is there
	given_up = false, -- it never did: menus go through TextUI
	joined = false, -- the game has been seen ready once since joining
}

local state = {} -- action -> the last message, for those that stay on screen
local hud = { visible = false }
local modal = {} -- which of the screens that take the mouse are open
local typing, typing_since = false, 0
local has_page = type(SendNUIMessage) == "function"

local function send(message)
	if Page.works then
		SendNUIMessage(message)
	end
end

-- The black loading screen over everything (the move to the scene, a spawn).
-- Kept with the rest, so that a page that only now got ready shows it too (joining).
-- `clear`: nothing over the picture, only the list out of sight (the trip through the clouds).
function Page.loading(on_: boolean, clear: boolean?)
	state.loading = { action = "loading", on = on_, clear = clear == true }
	send(state.loading)
	if not on_ then
		Page.joined = true -- the world is in sight: the list in its scene, or the character where they play
	end
end

-- A loading screen of another resource says every moment that it is up: this
-- page leaves it the mouse and keyboard meanwhile, and takes them back when it stops saying so.
-- `screen_quiet`: how high it wants the camera meanwhile, so that the street isn't heard.
local screen_until, screen_quiet = 0, 0
local screen_going = false -- it said how long the way down takes: once

-- A page can have the screen and still not get the keyboard: on build 192 it only does
-- the first time, and anyone can lose it by switching windows. So while a screen is open,
-- this side reads the keys too and hands them over; the page uses them when it has none
-- of its own.
local function set_typing(on_: boolean)
	if typing ~= on_ then
		typing, typing_since = on_, now()
		HoldKeys("form", on_)
		input.text(on_)
	end
end

-- Decide once per opening. A changed inventory must not steal the keys mid-entry.
local walking, field, has_keys = false, false, false
function Page.inventory(): boolean
	return (modal.inventory == true or modal.edit == true) and Page.works and now() >= screen_until
end

function Page.walks(): boolean
	if not walking or field or not Page.inventory() then return false end
	for name in modal do
		if name ~= "inventory" then return false end
	end
	return true
end

local function focus()
	if not has_page then
		return
	end
	local want = Page.works and next(modal) ~= nil and now() >= screen_until
	local free = want and Page.walks()
	local keys = want and not free
	local focused = IsNuiFocused()
	if want ~= focused or (want and keys ~= has_keys) then
		set_typing(false)
		if want and not focused and type(input.overlay_busy) == "function" and input.overlay_busy() then
			return -- the console or a menu of the platform is open: later
		end
		if want then
			SetNuiFocusKeepInput(true) -- so that this side can read the keys
		end
		SetNuiFocus(keys, want)
		has_keys = keys
	end
	set_typing(keys)
	MenuKeys.take("page", (state.menu ~= nil and not want) or free)
	Body.hands("inventory", free)
end

local HANDED = { "left", "right", "up", "down", "home", "end", "delete", "tab" }
on("tick", function()
	if not typing then
		return
	end
	local text, pressed = input.typed(), {}
	if now() - typing_since < 0.15 then
		return -- the key that opened the screen, and its letter a moment later
	end
	for _, key in HANDED do
		if input.pressed(key) then
			table.insert(pressed, key)
		end
	end
	if text ~= "" or #pressed > 0 then
		send({ action = "typed", text = text, keys = pressed })
	end
end)

-- A screen that stays: shown now and after a reload.
function Page.radialOpen(id)
	local m = state.menu
	return m and m.radial and (id == nil or id == m.id)
end

function Page.show(action: string, message, takes_mouse: boolean?)
	if takes_mouse and action ~= "menu" and Page.radialOpen() then Page.hide("menu") end
	message.action = action
	state[action] = message
	modal[action] = takes_mouse or nil
	send(message)
	focus()
end

function Page.hide(action: string, message)
	if action == "edit" and modal.edit then Places.try(nil) end
	if action == "inventory" then walking, field = false, false end
	state[action], modal[action] = nil, nil
	message = message or { open = false }
	message.action = action
	send(message)
	focus()
end

function Page.closeInventory()
	if not modal.inventory then return end
	Page.hide("inventory")
	net.emit("leonidamp:inv:close")
end

-- The editor owns the keys until it closes, even over a walking inventory.
local finishing = false
function Page.edit(scene: any)
	if not Page.works then
		return ui.notify("This needs the interface, which can't open here.", 6000)
	end
	if not LeonidaMP.player or Body.down or modal.characters or modal.edit
		or not Page.settings or Page.settings.customize == false then return end
	field, finishing = false, false
	Page.show("edit", { open = true, scene = (scene == "hud" or scene == "map") and scene or "inventory", map = Places.kinds() }, true)
end

net.on("leonidamp:client:edit", function(scene)
	Page.edit(scene == "map" and "map" or "hud")
end)

function Page.isOpen(): boolean
	return next(modal) ~= nil or state.menu ~= nil or TextUI.isOpen()
end

function Page.notify(n)
	if Page.works then
		send({ action = "notify", text = n.text, type = n.type, title = n.title, ms = n.ms or 5000 })
	else
		ui.notify(n.text, n.ms)
	end
end

-- What came into the pockets and what left them: {{name, label, by}}.
net.on("leonidamp:client:items", function(news)
	if type(news) ~= "table" then
		return
	end
	if Page.works then
		return send({ action = "items", list = news })
	end
	for _, n in news do
		ui.notify(`{n.by > 0 and "+" or ""}{n.by} {n.label}`, 3000)
	end
end)

Page.send = send

function Page.short(text)
	if not utf8.len(text) then return "" end
	local cut = utf8.offset(text, 201)
	return if cut then text:sub(1, cut - 1) else text
end

-- Another resource has a screen of its own over everything: our HUD, the speedometer and the prompts of places are
-- away meanwhile. The platform doesn't say who asks, nor when they stop: so each gives its name, says it again at least
-- every three seconds, and is forgotten otherwise.
local LEASE = 3
local screens = {} -- name -> until when
local wished = false -- whether the HUD would be there

function Page.clear(): boolean
	local t = now()
	for name, till in screens do
		if till > t then
			return true
		end
		screens[name] = nil
	end
	return false
end

-- Only what changed goes to the page.
function Page.hud(changes)
	if changes.visible ~= nil then
		wished = changes.visible
	end
	if changes.visible ~= nil or next(screens) ~= nil or hud.visible ~= wished then
		changes.visible = wished and not Page.clear()
	end
	local patch = { action = "hud" }
	local any = false
	for k, v in changes do
		if hud[k] ~= v then
			hud[k], patch[k], any = v, v, true
		end
	end
	if any then
		send(patch)
	end
end

local draw_task
if type(provide) == "function" then
	provide("roadHud", function(active, angle)
		local bearing = type(angle) == "number" and angle >= 0 and angle < 360 and math.floor(angle) or false
		local previous = state.roadHud
		if previous and previous.active == active and previous.bearing == bearing then return end
		state.roadHud = { action = "roadHud", active = active == true, bearing = bearing }
		send(state.roadHud)
	end)

	provide("clearScreen", function(name, on_)
		if type(name) ~= "string" or name == "" or #name > 64 then
			return false
		end
		screens[name] = on_ == true and now() + LEASE or nil
		Page.hud({})
		draw_task()
		return true
	end)
end

-- What the player is busy with, under their money: the work in hand, how much of it is done, the time left. It belongs
-- to one resource at a time, which says it again at least every three seconds. False: the page can't show it.
local task = nil -- {name, till, message}
local shown_task = nil
draw_task = function()
	if task and now() >= task.till then task = nil end
	local want = task and now() < task.till and not Page.clear() and task.message or nil
	if want ~= shown_task then
		shown_task = want
		if want then
			local message = table.clone(want)
			if want.seconds then message.seconds = math.max(0, task.ends - now()) end
			Page.show("task", message)
		else
			Page.hide("task")
		end
	end
end
if type(provide) == "function" then
	provide("task", function(name, values)
		if type(name) ~= "string" or name == "" or #name > 64 or (task and task.name ~= name and now() < task.till) then
			return false
		end
		if type(values) ~= "table" then
			task = nil
			draw_task()
			return false
		end
		local m = { open = true }
		for _, key in { "title", "text", "note" } do
			m[key] = type(values[key]) == "string" and Page.short(values[key]) or nil
		end
		for _, key in { "done", "count", "seconds" } do
			m[key] = type(values[key]) == "number" and math.abs(values[key]) < math.huge and values[key] or nil
		end
		-- The time runs on the page: the same task again is no news.
		local same = task ~= nil and now() < task.till and task.name == name
		for _, key in { "title", "text", "note", "done", "count" } do
			same = same and task.message[key] == m[key]
		end
		same = same and math.abs((m.seconds or -9) - (task.message.seconds and task.ends - now() or -9)) < 2
		if not same then
			task = { name = name, message = m, ends = now() + (m.seconds or 0) }
		end
		task.till = now() + LEASE
		draw_task()
		return Page.works
	end)
	function Page.refreshTask()
		if task then draw_task() end
	end
end

local function phoneStatus(mode, peer)
	state.phoneCall = { action = "phoneCall", mode = mode or "idle", peer = peer or "" }
	send(state.phoneCall)
	Page.callMode=state.phoneCall.mode
	if Page.refreshRadial then Page.refreshRadial() end
end
net.on("leonidamp:phone:status", phoneStatus)
on("other_resource_stopping", function(name)
	if name == "leonidamp_phone" then phoneStatus() end
end)
net.on("leonidamp:client:unload", function() phoneStatus() end)

local function resetOverlay()
	finishing = false
	if modal.edit then Page.hide("edit") end
	table.clear(screens)
	task = nil
	draw_task()
	Page.hud({ visible = false })
end
net.on("leonidamp:client:again", resetOverlay)
net.on("leonidamp:client:unload", resetOverlay)

-- The same for the vehicle's (client/drive.luau, which keeps `all`). It can come ten times a second.
function Page.drive(patch, all)
	local message = table.clone(all)
	message.action = "drive"
	state.drive = message
	send(patch)
end

local function everything()
	if state.init then
		send(state.init)
	end
	local all = table.clone(hud)
	all.action = "hud"
	send(all)
	if task and now() >= task.till then draw_task() end
	for action, message in state do
		if action ~= "init" and action ~= "edit" then
			if action == "task" and task and task.message.seconds then
				message = table.clone(message)
				message.seconds = math.max(0, task.ends - now())
			end
			send(message)
		end
	end
	-- The preview needs the underlying inventory first.
	if state.edit then send(state.edit) end
	focus()
end

---------------------------------------------------------------------------
-- Questions from server scripts: one at a time, the newest wins
---------------------------------------------------------------------------

local asking = {} -- "menu" / "dialog" / "progress" -> request id
local closing = nil

local function answer(kind: string, id: any, value)
	if asking[kind] == nil or asking[kind] ~= id then
		return
	end
	asking[kind] = nil
	net.emit("leonidamp:ui:result", id, value)
	if kind == "progress" then
		return Page.hide("progress")
	end
	-- The script often asks the next thing at once: leave the screen up for a
	-- moment rather than let it blink.
	closing = kind
	set_timeout(250, function()
		if closing == kind and not asking[kind] then
			Page.hide(kind)
			closing = nil
		end
	end)
end

local phoneGeneration=0
local function ask(kind: string, id: any, def, as_text)
	if type(id) ~= "string" or type(def) ~= "table" then
		return
	end
	if not Page.works then
		if Page.given_up then
			return as_text(id, def)
		end
		return net.emit("leonidamp:ui:result", id, false)
	end
	if kind ~= "progress" and modal.inventory then
		-- Asked from their pockets: left open, these would take the keys from what is asked.
		Page.closeInventory()
	end
	for _, other in kind == "progress" and { "progress" } or { "menu", "dialog" } do
		if asking[other] then
			net.emit("leonidamp:ui:result", asking[other], false)
			asking[other] = nil
		end
		if other ~= kind then
			Page.hide(other)
		end
	end
	if kind ~= "progress" then
		closing = nil -- it takes the place of the one that was about to go. A bar takes nobody's
	end
	if kind~="progress" then phoneGeneration+=1 end
 asking[kind] = id
	local message = table.clone(def)
	message.open, message.id = true, id
	local holds = kind == "dialog" or (kind == "menu" and (def.hold == true or not MenuKeys.able()))
	if kind == "menu" then
		message.free, message.pad = not holds, Page.onPad
	end
	Page.show(kind, message, holds)
end

net.on("leonidamp:ui:menu", function(id, def)
	ask("menu", id, def, TextUI.menu)
end)
net.on("leonidamp:ui:dialog", function(id, def)
	ask("dialog", id, def, TextUI.dialog)
end)
net.on("leonidamp:ui:progress", function(id, def)
	ask("progress", id, def, TextUI.progress)
	if Page.works then
		set_timeout(def.ms, function()
			answer("progress", id, true)
		end)
	end
end)
net.on("leonidamp:staff:revoked", function()
	for _, kind in { "menu", "dialog" } do
		if asking[kind] then answer(kind, asking[kind], false) end
	end
end)
net.on("leonidamp:ui:close", function(id)
	TextUI.close(id)
	for kind, open in asking do
		if open == id then
			asking[kind] = nil
			Page.hide(kind)
			break
		end
	end
end)
net.on("leonidamp:ui:notify", Page.notify)
if provide then
	provide("discordNotice", function(text)
		if invoking() ~= "leonidamp_discord" or type(text) ~= "string" then return false end
		Page.notify({ title = "Discord", text = text, type = "info", ms = 5000 })
		return true
	end)
end

-- A bar that fills takes no mouse, so stopping it is a key.
on("tick", function()
	local id = asking.progress
	if id and state.progress and state.progress.cancel and Page.pressed("cancel") then
		answer("progress", id, false)
	end
end)

-- Anything open on the player's screen goes (they went down, they left).
function Page.dismiss()
	if Page.radialOpen() then Page.hide("menu") end
	for kind, id in table.clone(asking) do
		asking[kind] = nil
		net.emit("leonidamp:ui:result", id, false)
		Page.hide(kind)
	end
	TextUI.dismiss()
	if modal.edit then
		-- A forced close can return one last change before editClose.
		finishing = true
		Page.hide("edit")
	end
	Page.closeInventory()
end

-- At once, and all of it: the script hears that the player closed it.
local function shut_menu()
	local id = asking.menu
	if id then
		asking.menu = nil
		net.emit("leonidamp:ui:result", id, false)
		Page.hide("menu")
	end
end

-- The keys of a menu that leaves the player free. The page has no keyboard then: it is
-- handed what was pressed.
local function roaming(): boolean
	return state.menu ~= nil and next(modal) == nil
end
on("tick", function()
	if not roaming() then
		return
	end
	local keys, pad = MenuKeys.read()
	if #keys == 0 then
		return
	end
	if Page.works then
		send({ action = "typed", free = true, keys = keys, pad = pad })
	elseif table.find(keys, "close") then
		shut_menu() -- the browser is starting again: they aren't stuck with it
	end
end)

-- A menu of a place closes when they walk away from it, and any menu they walk about with
-- when the game's own map or menu opens, whose keys are its own.
set_interval(250, function()
	local def = state.menu or TextUI.menuOpen()
	if not def then
		return
	end
	local spot, gone = def.near, false
	if type(spot) == "table" and type(def.reach) == "number" then
		local self = me()
		local p = self and player(self.id)
		gone = p ~= nil and p.pos ~= nil and LeonidaMP.distance(spot, p.pos) > def.reach
	end
	if gone or (not def.hold and type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() == true) then
		shut_menu()
		if TextUI.menuOpen() then
			TextUI.dismiss()
		end
	end
end)

---------------------------------------------------------------------------
-- What the page sends back
---------------------------------------------------------------------------

local function route(name: string, fn)
	RegisterNUICallback(name, function(data, cb)
		cb({ ok = true })
		fn(type(data) == "table" and data or {})
	end)
end

if has_page then
	route("ready", function()
		Page.works, Page.given_up = true, false
		everything()
	end)
	route("characterSelect", function(d)
		Body.leaving()
		net.emit("leonidamp:char:select", d.citizenid)
	end)
	route("characterCreate", function(d)
		Body.leaving()
		net.emit("leonidamp:char:create", d)
	end)
	-- The look someone is choosing, or the character they point at: shown as a person on
	-- the scene's spot, or put on them as soon as the platform allows (Body.point).
	route("characterLook", function(d)
		if not modal.characters then
			return
		end
		local look = type(d.model) == "string" and #d.model <= 16 and d.model:match("^%x+$") and d.model:lower() or nil
		local preset = type(d.preset) == "string" and #d.preset == 8 and d.preset:match("^%x+$") and d.preset:lower() or nil
		-- `roll`: a new character's outfit at random, a new one for each number.
		local roll = type(d.roll) == "number" and d.roll >= 1 and d.roll < 2 ^ 31 and math.floor(d.roll) or nil
		if look then
			Body.point(look, preset, roll, type(d.pieces) == "table" and d.pieces or nil)
		end
	end)
	route("characterDelete", function(d)
		net.emit("leonidamp:char:delete", d.citizenid)
	end)
	-- Out of the bag they wear, not the pockets.
	-- Never nil: a hole in what is sent would pull the mark forward.
	local function bag_of(d): any
		return d.bag == "bag" and "bag" or false
	end
	route("inventoryMove", function(d)
		if not modal.inventory then return end
		net.emit("leonidamp:inv:move", d.from, d.fromSlot, d.to, d.toSlot, d.count, d.mark)
	end)
	route("inventoryUse", function(d)
		if not modal.inventory then return end
		net.emit("leonidamp:inv:use", d.slot, d.mark)
	end)
	route("inventoryGive", function(d)
		if not modal.inventory then return end
		net.emit("leonidamp:inv:give", d.slot, d.count, d.target, bag_of(d), d.mark)
	end)
	route("inventoryDestroy", function(d)
		if not modal.inventory then return end
		net.emit("leonidamp:inv:destroy", d.slot, d.count, bag_of(d), d.mark)
	end)
	route("inventoryDrop", function(d)
		if not modal.inventory or state.inventory.drop ~= true then return end
		if type(d.slot) ~= "number" or not LeonidaMP.int(d.slot, 1) then return end
		if type(d.count) ~= "number" or not LeonidaMP.int(d.count, 1, 1000000) then return end
		if bag_of(d) or d.mark then
			return net.emit("leonidamp:inv:drop", d.slot, d.count, bag_of(d), d.mark)
		end
		net.emit("leonidamp:inv:drop", d.slot, d.count)
	end)
	route("inventoryClose", Page.closeInventory)
	route("inventoryKeys", function(d)
		if not walking or not modal.inventory or modal.edit then return end
		field = d.on == true
		focus()
	end)
	route("editOpen", function(d)
		Page.edit(d.scene)
	end)
	route("editSave", function(d)
		if not (modal.edit or finishing) or not Page.settings or Page.settings.customize == false
			or type(d.ui) ~= "table" then return end
		finishing = false
		Page.settings.ui = d.ui
		Places.try(nil)
		Page.init()
		net.emit("leonidamp:ui:save", d.ui)
	end)
	route("editMap", function(d)
		if modal.edit then Places.try(d.map) end
	end)
	route("editClose", function()
		finishing = false
		if modal.edit then Page.hide("edit") end
	end)
	route("menuSelect", function(d)
		if d.id and Page.radialOpen(d.id) then
			return Page.radialSelect(state.menu.radial, d.index)
		end
		answer("menu", d.id, d.index)
	end)
	route("phoneBack",function(d)
  local kind=d.kind
  if kind~="menu" and kind~="dialog" then return end
  if not d.id or asking[kind]~=d.id or not state[kind] or not tostring(state[kind].title):match("^Phone / ") then return end
  local generation=phoneGeneration
  answer(kind,d.id,kind=="menu" and "back" or false)
  -- Service forms can finish their own flow on cancellation.
  set_timeout(680,function()
   if phoneGeneration==generation and LeonidaMP.player and Page.works and not Page.isOpen() and not IsNuiFocused() and not Page.clear() then execute("phone")end
  end)
 end)
 route("menuBack", function(d)
		answer("menu", d.id, "back")
	end)
	route("menuClose", function(d)
		if d.id and Page.radialOpen(d.id) then return Page.hide("menu") end
		if asking.menu and asking.menu == d.id then
			shut_menu()
		end
	end)
	route("dialogSubmit", function(d)
		answer("dialog", d.id, type(d.values) == "table" and d.values or {})
	end)
	route("dialogClose", function(d)
		answer("dialog", d.id, false)
	end)
	route("progressCancel", function(d)
		answer("progress", d.id, false)
	end)
	route("respawn", function()
		net.emit("leonidamp:respawn")
	end)
	on("nui_unloaded", function()
		Page.works = false
		finishing = false
		if modal.inventory or modal.edit then
			field = false
			focus()
		end
	end)
end

-- Sent again when the player moves their HUD (/hudzone).
function Page.init()
	local m = Page.settings
	Page.show("init", {
		locale = m.locale,
		currency = m.currency,
		keys = m.keys,
		theme = m.theme,
		hudMode = m.hudMode,
		inventoryLayout = m.inventoryLayout,
		quickKeys = m.quickKeys,
		ui = m.customize ~= false and m.ui or nil,
		customize = m.customize,
		hudShift = m.hudShift,
		drive = m.drive,
		safeZone = LeonidaMP.player and tonumber(LeonidaMP.player.metadata.hudZone) or 0,
	})
end

-- Which the player uses now, the keyboard or a controller: the last one pressed. The platform
-- doesn't say, so watch a few buttons of each. Page.onInput(fn) runs fn when it changes.
Page.onPad = false
local changed = {}
function Page.onInput(fn)
	table.insert(changed, fn)
end
local PAD_BUTTONS = { "a", "b", "x", "y", "up", "down", "left", "right", "lb", "rb" }
local KEYS = { "w", "a", "s", "d", "e", "f", "space", "shift", "enter", "escape" }
local function set_pad(on: boolean)
	if Page.onPad ~= on then
		Page.onPad = on
		for _, fn in changed do
			fn()
		end
	end
end
on("tick", function()
	if type(input.pad_pressed) == "function" then
		for _, b in PAD_BUTTONS do
			if input.pad_pressed(b) then
				return set_pad(true)
			end
		end
	end
	for _, k in KEYS do
		if input.pressed(k) then
			return set_pad(false)
		end
	end
end)

-- The keys a menu names follow it too.
Page.onInput(function()
	if roaming() then
		send({ action = "typed", free = true, keys = {}, pad = Page.onPad })
	end
end)

-- What to show for one of our own keys: the keyboard's, or the controller's while that is in use.
local PAD_LABEL = {
	a = "A", b = "B", x = "X", y = "Y", lb = "LB", rb = "RB",
	up = "\u{2191}", down = "\u{2193}", left = "\u{2190}", right = "\u{2192}",
}
function Page.keyLabel(name: string): string
	local m = Page.settings
	local pad = m and m.pad and m.pad[name]
	if Page.onPad and pad ~= nil and pad ~= "" then
		local parts = {}
		for part in string.gmatch(pad, "[^+]+") do
			table.insert(parts, PAD_LABEL[part] or part:upper())
		end
		return table.concat(parts, " ")
	end
	return m and m.keys[name] and m.keys[name]:upper() or ""
end

-- One of our own keys went down, on the keyboard or the controller.
function Page.pressed(name: string): boolean
	local m = Page.settings
	if not m then
		return false
	end
	local pad = m.pad and m.pad[name]
	local key = m.keys[name]
	if type(key) == "string" and key ~= "" and input.pressed(key) then
		set_pad(false)
		return true
	end
	if pad ~= nil and pad ~= "" and type(input.pad_pressed) == "function" and input.pad_pressed(pad) then
		set_pad(true)
		return true
	end
	return false
end

net.on("leonidamp:client:init", function(message)
	Page.settings = message
	if message.customize == false then
		finishing = false
		if modal.edit then Page.hide("edit") end
	end
	Page.driveSettings(message.drive)
	Page.init()
	if has_page then
		SetNuiPersistent(true) -- loads it now and keeps it
	end
	set_timeout(20000, function()
		if not Page.works then
			Page.given_up = true
			if state.characters then
				ui.notify("The interface can't open here. Type /char in chat.", 15000)
			end
		end
	end)
end)

net.on("leonidamp:client:characters", function(message)
	if message.open then
		-- A face of one's own needs a version of LeonidaMP that can make people.
		if not (type(skin) == "table" and type(skin.make) == "function" and type(skin.made) == "function") then
			for sex, list in message.models do
				local left = {}
				for _, m in list do
					if not m.made then
						table.insert(left, m)
					end
				end
				message.models[sex] = left
			end
		end
		Page.hud({ visible = false })
		-- The loading screen first, so the list never shows over the trip to the scene.
		Body.scene(message.scene)
		Page.show("characters", message, true)
		if Page.given_up then
			ui.notify("Type /char in chat to choose a character.", 15000)
		end
	else
		Page.hide("characters")
	end
end)

net.on("leonidamp:client:charactersError", function(text)
	Body.stay()
	if Page.works then
		send({ action = "charactersError", text = text })
	else
		ui.notify(text, 8000)
	end
end)

net.on("leonidamp:client:inventory", function(message)
	if message.open and Page.works then
		if not modal.inventory then
			walking = Page.settings ~= nil and Page.settings.walk == true and not Page.onPad
				and MenuKeys.able() and Body.onFoot()
			field = false
		end
		message.free = walking
		message.health, message.armour = Page.vitals()
		Page.show("inventory", message, true)
	elseif message.open then
		ui.notify("The inventory needs the interface, which can't open here.", 6000)
		net.emit("leonidamp:inv:close")
	else
		Page.hide("inventory")
	end
end)

-- Focus can be lost to the console, or refused while it is open.
set_interval(700, focus)

local function keep_quiet()
	Body.quiet(if now() < screen_until then screen_quiet else 0)
end
set_interval(500, keep_quiet)

-- For a loading screen, in this game: up (true), gone (false), or only asking (nil). With
-- `quiet`, the camera waits that many metres up while it is: give 0 just before the picture
-- shows, and with `arrive` it comes down in one shot of that many milliseconds. Its answer: whether the game is ready behind it, and what it should look and read like.
if type(provide) == "function" then
	provide("loadingScreen", function(up, quiet, arrive)
		if up == true then
			screen_until = now() + 3 -- a screen that stops answering leaves by itself
			quiet = tonumber(quiet)
			screen_quiet = if quiet and quiet == quiet then math.clamp(quiet, 0, 1000) else 0
			arrive = tonumber(arrive)
			if arrive and arrive > 0 and not screen_going then
				screen_going = true
				Body.arrive(math.min(arrive, 10000))
			end
		elseif up == false then
			screen_until, screen_going = 0, false
			Body.land()
		end
		focus()
		keep_quiet()
		local m = Page.settings
		return {
			joined = Page.joined == true or LeonidaMP.player ~= nil,
			language = m and m.language or nil,
			accent = m and m.theme and m.theme.accent or nil,
		}
	end)
end

-- While the list is open: whether the character pointed at stands there yet, and how
-- long before the next look can be put on. Said when it changes.
local told_look = ""
set_interval(250, function()
	if not modal.characters then
		told_look = ""
		return
	end
	-- With people shown nothing waits: their own look changes once, under the loading screen.
	local ready, wait, coming = true, 0, false
	if not Preview.on() then
		ready, wait = Look.status()
	else
		coming = Preview.waiting()
	end
	local outfits = Preview.outfits()
	local read = Preview.read
	local key = `{ready}:{wait}:{outfits}:{read and read.roll or ""}:{coming}`
	if key ~= told_look then
		told_look = key
		send({ action = "characterState", ready = ready, wait = wait, outfits = outfits, read = read, coming = coming })
	end
end)

on("resource_stopping", function()
	set_typing(false)
	if has_page then
		SetNuiFocus(false, false)
	end
end)

-- Same player-side routing as chat. Never accept a command line or arguments.
local phoneCommands = {
	taxi = "taxi", fares = "fares", bill = "bill", id = "id",
	duty = "duty", applications = "applications", ads = "ads",
}
net.on("leonidamp:phone:launch", function(key, id)
	if key == "place" and type(id) == "number" then
		net.emit("leonidamp:place:use", id)
	elseif phoneCommands[key] then
		execute(phoneCommands[key])
	end
end)

on("tick",function()
 if not input.pressed("m") or not LeonidaMP.player or not Page.works then return end
 if Body.down or Page.isOpen() or Page.clear() or IsNuiFocused() then return end
 if type(input.overlay_busy)=="function" and input.overlay_busy() then return end
 if type(IsTitleOverlayOpen)=="function" and IsTitleOverlayOpen() then return end
 execute("phone")
end)
