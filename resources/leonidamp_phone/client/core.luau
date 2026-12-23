-- The phone on the player's side: shows the page beside the game (with the mouse) or as the screen of the phone in the hand,
-- and carries words between page and server. Decides nothing.
-- Where parts of this come from: NOTICE.md at the root of the project.

local paged = type(SendNUIMessage) == "function" and type(SetNuiFocus) == "function" and type(RegisterNUICallback) == "function"
local function has(api, name: string): boolean return type(api) == "table" and type(api[name]) == "function" end
local HANDS = { "attack", "aim", "punch", "grapple", "wheel", "enter" }
local STILL = { "INPUT_LOOK_UD", "INPUT_SCALED_LOOK_UD", "INPUT_LOOK_LR", "INPUT_SCALED_LOOK_LR", "INPUT_MOVE_UD", "INPUT_MOVE_LR", "INPUT_MOVE_UP_ONLY" }
-- What a driver keeps, on wheels, on water and in the air. A name the game doesn't know changes nothing.
local DRIVE = { "INPUT_VEH_ACCELERATE", "INPUT_VEH_BRAKE", "INPUT_VEH_MOVE_LR", "INPUT_VEH_MOVE_UD", "INPUT_VEH_HANDBRAKE", "INPUT_VEH_HORN", "INPUT_VEH_EXIT",
	"INPUT_VEH_FLY_THROTTLE_UP", "INPUT_VEH_FLY_THROTTLE_DOWN", "INPUT_VEH_FLY_YAW_LEFT", "INPUT_VEH_FLY_YAW_RIGHT", "INPUT_VEH_FLY_ROLL_LR", "INPUT_VEH_FLY_PITCH_UD" }
-- Whether the platform can hold the game's controls and leave the keys to everybody. One that can refuses `allow` on its own;
-- to one before it this gives back a hold we don't have.
local gentle = has(input, "capture") and not pcall(input.capture, false, { allow = {} })

if type(SetNuiPersistent) == "function" then pcall(SetNuiPersistent, true) end -- timers, alarms and a call go on while it is away

-- held: the page has the mouse and every key, and nothing is read on this side. call: they talk with somebody.
-- wheel: they drive, with the phone beside the game.
PhoneSide = { may = false, shown = false, out = false, hand = false, typing = false, held = false, call = false, wheel = false }
local Side = PhoneSide
local function send(action: string, data: any)
	if not paged then return end
	local ran, ok, err = pcall(SendNUIMessage, { action = action, data = data })
	if not ran or ok == false then print(`phone page: {action}: {err or ok}`) end
end
Side.send = send

---------------------------------------------------------------------------
-- Beside the game
---------------------------------------------------------------------------

local function busy(): boolean return has(input, "overlay_busy") and input.overlay_busy() == true end
local function block(controls, on_: boolean)
	if not has(input, "block") then return end
	for _, control in controls do pcall(input.block, control, on_, "phone") end
end
-- Whose keys they are, for ui/os/input.js: a page that was clicked can hear keys that are read here too.
local told_keys: boolean? = nil
local function tell_keys()
	local page = Side.held or not Side.shown
	if page == told_keys then return end
	told_keys = page
	send("keys", { page = page })
end
-- The game's controls and the camera are off, and the keys stay everybody's: push to talk, the chat, this side.
local calm = false
local function still(on_: boolean)
	if not on_ and not calm then return end
	calm = on_
	if gentle then
		pcall(input.capture, on_, { controls_only = true, allow = if on_ and Side.wheel then DRIVE else nil })
	else
		block(STILL, on_)
	end
end
-- The player stands still while the phone is used: the page has all input, and the game gets none. In three cases the page has
-- only the mouse, and the keys are read on this side: looking for a picture (client/lens.luau), where the mouse turns the camera
-- but a click is a photo and no punch; a call that stands, because the platform opens no microphone while a page holds the input;
-- and driving, where the car would be without gas, brake and wheel. While they type all keys are the page's, also then.
-- While another page or the console has the input nothing is taken from it: a call that begins or ends meanwhile counts when
-- they are done (watch and beat, below).
local function focus()
	local aim = Side.shown and Side.camera == "aim"
	if Side.shown and not aim and busy() and type(IsNuiFocused) == "function" and not IsNuiFocused() then return end
	local open = Side.shown and not aim and not Side.typing and (Side.call or Side.wheel)
	Side.held = Side.shown and not aim and not open
	block(HANDS, aim or open and not gentle)
	still(open)
	pcall(SetNuiFocusKeepInput, open)
	SetNuiFocus(Side.held, Side.shown and not aim)
	tell_keys()
end
Side.focus = focus
local function in_car(): boolean
	local ok, model = false, nil
	if has(car, "model") then ok, model = pcall(car.model) end
	return ok and model ~= nil
end
local function at_wheel(): boolean
	if not has(car, "seats") then return false end
	local ok, seats = pcall(car.seats)
	if ok and type(seats) == "table" then
		local mine = me()
		return mine ~= nil and seats[-1] == mine.id
	end
	return Side.wheel and in_car() -- a seat that can't be read now: as it was
end
local holding = false
local function hold(on_: boolean)
	if on_ == holding or not has(anim, "play") then return end
	if on_ then
		if in_car() then return end
		holding = pcall(anim.play, "ambient@scenarios@stand@cellphone@male_a@average@base", "base", { mode = "loop", cancel_on_move = true })
	else
		holding = false
		pcall(anim.stop)
	end
end
local function clock()
	local ok, w = pcall(function() return world.clock() end)
	return ok and type(w) == "table" and { hour = w.hour, minute = w.minute } or nil
end
Side.clock = clock
function Side.close()
	if not Side.shown then return end
	Side.shown, Side.typing, Side.wheel, Side.shut_at = false, false, false, now()
	focus()
	hold(false)
	send("close")
end
-- Waits. After a page let go the platform still holds the input until every key and button is up.
local function let_go()
	local till = now() + 2.5
	repeat LM.events.wait(100) until not busy() or now() > till
end
-- The core's menu, form or pockets came: they need the mouse. The core doesn't take it from a page that holds the input, and
-- looks again when somebody asks for its loading screen: without an argument nothing else happens.
local function yield()
	if not Side.held then return end
	Side.close()
	LM.events.thread(function()
		let_go()
		pcall(LM.core.loadingScreen)
	end)
end
LM.network.listen("leonidamp:ui:menu", yield)
LM.network.listen("leonidamp:ui:dialog", yield)
LM.network.listen("leonidamp:client:inventory", function(m) if type(m) == "table" and m.open == true then yield() end end)
local elsewhere = false -- F8, the console or another page took the input from ours
local lost: number? = nil -- since when ours hasn't had it
function Side.show(d)
	if not paged then return LM.sdk.notify("This game can't show the phone.") end
	if Side.hand then
		-- The page is the screen in the hand: it goes to the app when the phone is out.
		if d.app then send("app", d) end
		if not Side.out then LM.sdk.notify("Take your phone out with the Up arrow or D-pad up.") end
		return
	end
	if Side.shown and not d.app then return Side.close() end
	if not d.app then
		-- The key that put it away here asked the server for it too, however long that takes.
		local asked = Side.asked
		Side.asked = nil
		if asked and now() - asked < 3 or now() - (Side.shut_at or -9) < 0.5 then return end
	end
	if not Side.shown and busy() then return end -- shown, it is busy because of this page itself
	if not Side.shown then elsewhere, lost = false, nil end
	Side.shown, Side.wheel = true, at_wheel()
	focus()
	hold(true)
	send("open", { inhand = false, app = d.app, params = d.params, state = { world = clock() } })
end
LM.network.listen("leonidamp:phone:open", function(d) if Side.may then Side.show(type(d) == "table" and d or {}) end end)
LM.network.listen("leonidamp:phone:close", function() Side.close() end)
LM.network.listen("leonidamp:phone:may", function(may)
	Side.may = may == true
	if not Side.may then
		Side.call = false
		Side.close()
		send("reset")
	end
	if Side.allow then Side.allow(Side.may) end
	if Side.may and Side.out then LM.network.send("leonidamp:phone:hello") end
end)
-- A call stands from the answer to the end; one that only rings doesn't need the microphone.
local function heed_call(action, data)
	if type(data) ~= "table" then return end
	local call: any = nil
	if action == "state" then call = data.call elseif action == "push" and data.app == "phone" then
		if data.event == "call" then call = data.data elseif data.event == "over" then call = false end
	end
	if call == nil then return end
	local on_ = type(call) == "table" and call.active == true
	if on_ == Side.call then return end
	Side.call = on_
	if Side.shown then focus() end
end
-- Everything the server says to the page.
LM.network.listen("leonidamp:phone:page", function(action, data)
	send(action, data)
	heed_call(action, data)
	if action == "notice" and Side.hand and not Side.out and type(data) == "table" and data.title and not data.quiet then
		LM.sdk.notify(data.title .. (data.text and "  " .. data.text or ""), 5000)
	end
end)

-- What the phone uses is kept from the game while it is out: the arrows (up is the game's own phone), Enter, Backspace and
-- the controller's buttons for them, and the pause menu of Escape. To the game a keyboard is a controller, so a button is
-- given back while another key that stands for it is down: running, jumping. As the core does it (client/keys.luau).
local BUTTONS = { up = {}, down = {}, left = {}, right = { "e" }, a = { "shift", "space" }, b = { "r" } }
local TWIN = { a = "enter", b = "backspace" }
local PAUSE = { "INPUT_FRONTEND_PAUSE", "INPUT_FRONTEND_PAUSE_ALTERNATE" }
local hidden, paused = {}, false
local function settle(all: boolean?)
	local on_ = Side.shown and not all
	local late = not all and now() - (Side.shut_at or -9) < 2
	for button, also in BUTTONS do
		local hide = on_ or late and hidden[button] == true and input.down(TWIN[button] or button)
		for _, key in also do hide = hide and not input.down(key) end
		if hide ~= (hidden[button] == true) and has(input, "hide_pad") then
			hidden[button] = hide
			pcall(input.hide_pad, button, hide)
		end
	end
	local block = on_ or late and paused and (input.down("escape") or now() - Side.shut_at < 0.35)
	if block ~= paused and has(input, "block") then
		paused = block
		for _, control in PAUSE do pcall(input.block, control, block, "phone") end
	end
end
-- The input isn't ours any more. The platform took it back (Escape held for a second, a page that shows nothing): the phone goes,
-- or it would lock the player again. F8, the console or a page of another resource has it: it comes back when they are done.
-- After the platform took it, it stays busy until what was down is up: a key that can be read, or a moment. Who else has it hides the keys.
local HELD = { "escape", "enter", "mouse1", "mouse2", "w", "a", "s", "d", "shift", "space" }
local function watch()
	if type(IsNuiFocused) ~= "function" then return end
	if Side.camera == "aim" or IsNuiFocused() then
		elsewhere, lost = false, nil
	elseif not elsewhere then
		lost = lost or now()
		if not busy() then return Side.close() end
		for _, key in HELD do
			if input.down(key) then return Side.close() end
		end
		elsewhere = now() - lost > 0.2
	end
end
on("tick", function()
	if Side.shown then watch() end
	if Side.shown or paused or next(hidden) then settle() end
	if not Side.shown or Side.held then return end -- held: ui/os/input.js does the same
	if input.pressed("escape") and Side.camera ~= "aim" then send("nav", "back") end
	-- The core's key for the phone puts it away too. The core heard it as well, but for the camera (it is out of the way then).
	if input.pressed("m") then
		if Side.camera ~= "aim" then Side.asked = now() end
		Side.close()
	end
end)
local beat = 0
LM.lifecycle.every(1000, function()
	beat += 1
	if (Side.shown or Side.out) and beat % 5 == 0 then send("state", { world = clock() }) end
	if not Side.shown then return end
	if holding and in_car() then hold(false) end
	local wheel = at_wheel() -- they sat down, got out or changed seats
	local back = Side.camera ~= "aim" and elsewhere and not IsNuiFocused() and not busy()
	if wheel ~= Side.wheel or back then
		Side.wheel = wheel
		focus()
	end
end)

---------------------------------------------------------------------------
-- From the page
---------------------------------------------------------------------------

local function hear(name: string, fn)
	if paged then
		RegisterNUICallback(name, function(d, reply) fn(if type(d) == "table" then d else {}, reply) end)
	end
end
hear("ask", function(d, reply)
	if type(d.app) ~= "string" or type(d.op) ~= "string" then return reply({ ok = false, why = "invalid" }) end
	-- The page's own patience ends after 15 s, with less to say than "look before you try again".
	local done = false
	local function say(answer)
		if done then return end
		done = true
		reply(answer)
	end
	LM.lifecycle.after(13000, function() say({ ok = false, why = "timeout" }) end)
	LM.events.callback("ask", d.app, d.op, d.data, function(answer, why)
		say(if type(answer) == "table" then answer else { ok = false, why = if why == "timeout" then "timeout" else "lost" })
	end)
end)
hear("close", function(_, reply)
	reply({ ok = true })
	Side.close()
end)
hear("typing", function(d, reply)
	reply({ ok = true })
	if Side.out and Side.typed then return Side.typed(d.on == true) end
	-- With the controller they write on the phone's own keyboard: the buttons stay here.
	if Side.shown and PhonePad.device == "pad" and d.on == true then return end
	if Side.shown and Side.typing ~= (d.on == true) then
		Side.typing = d.on == true
		focus()
	end
end)
-- What they press while the page has the keys.
hear("device", function(d, reply)
	reply({ ok = true })
	PhonePad.device = if d.k == "pad" then "pad" else "keys"
end)
hear("page", function(d, reply)
	reply({ ok = true })
	-- Beside the game B never belongs to the game: at the first screen it puts the phone away.
	PhonePad.page({ root = d.root == true and Side.out, scroll = d.scroll })
	if Side.front then Side.front(d.app) end
end)
hear("ready", function(_, reply)
	reply({ ok = true })
	told_keys = nil
	tell_keys()
	LM.network.send("leonidamp:phone:hello")
end)
-- What only the game can do. Files add theirs: Side.game.name = function(d) return value | nil end (it may wait).
Side.game = {}
function Side.game.waypoint(d)
	local x, y, z = tonumber(d.x), tonumber(d.y), tonumber(d.z) or 0
	if not x or not y or math.abs(x) > 99999 or math.abs(y) > 99999 or not has(map, "waypoint") then return nil end
	return map.waypoint(x, y, z) and true or nil
end
function Side.game.here()
	local mine = me()
	local rec = mine and player(mine.id)
	local pos = rec and rec.pos
	return pos and { x = pos.x, y = pos.y, z = pos.z, heading = rec.heading or rec.yaw } or nil
end
function Side.game.map()
	if not has(map, "open") then return nil end
	Side.close() -- the game refuses its map while a page has the input
	let_go()
	return map.open() or nil
end
local SOUNDS = { tap = 0.25, key = 0.2, lock = 0.4, unlock = 0.4, sent = 0.4, note = 0.55, alarm = 0.7, shutter = 0.5, paid = 0.55, ["end"] = 0.4 }
-- The game takes ten sounds in five seconds from one resource: taps never use up what a call needs.
local starts = {}
local function play(name: string, options): any
	if not has(sound, "play") then return nil end
	local t = now()
	while starts[1] and t - starts[1] > 5 do table.remove(starts, 1) end
	if #starts >= (if name == "tap" or name == "key" then 4 elseif options.loop then 10 else 8) then return nil end
	table.insert(starts, t)
	local ok, id = pcall(sound.play, `phone/{name}.opus`, options)
	return ok and id or nil
end
function Side.game.sound(d)
	if SOUNDS[d.name] then play(d.name, { volume = SOUNDS[d.name] }) end
	return true
end
local ringing, rings: any = false, nil
function Side.game.ring(d)
	ringing = d.on == true
	if rings and has(sound, "stop") then pcall(sound.stop, rings) end
	rings = if ringing then play("ring", { volume = 0.6, loop = true }) else nil
	return true
end
LM.lifecycle.every(1000, function()
	if ringing and not rings then rings = play("ring", { volume = 0.6, loop = true }) end
end)
-- Beside the game or in the hand: the player's own choice, kept on their PC.
function Side.game.mode(d)
	if d.set ~= nil then
		pcall(function() store.set("show", d.set == "hand" and "hand" or "game") end)
		if Side.apply then Side.apply(d.set) end
	end
	return { can = Side.can_hand and Side.can_hand() or false, now = if Side.hand then "hand" else "game" }
end
hear("game", function(d, reply)
	local fn = type(d.what) == "string" and Side.game[d.what]
	if not fn then return reply({ ok = false, why = "missing" }) end
	LM.events.thread(function()
		local ok, value = pcall(fn, d)
		if not ok then print(`phone {d.what}: {value}`) end
		reply(if ok and value ~= nil and value ~= false then { ok = true, data = value } else { ok = false, why = "missing" })
	end)
end)

LM.lifecycle.listen("resource_stopping", function()
	Side.game.ring({})
	Side.close()
	settle(true)
	if Side.gone then Side.gone() end
end)
