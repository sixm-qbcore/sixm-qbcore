-- The phone on the player's side: shows the page beside the game (with the mouse) or as the screen of the phone in the hand,
-- and carries words between page and server. Decides nothing.
-- The way in the hand (takeover, keys, camera, photo) follows HEADKNOCKA Phone Lite by HEADKNOCKA Scripts, used with permission.

local paged = type(SendNUIMessage) == "function" and type(SetNuiFocus) == "function" and type(RegisterNUICallback) == "function"
local function has(api, name: string): boolean return type(api) == "table" and type(api[name]) == "function" end
local HANDS = { "attack", "aim", "punch", "grapple", "wheel", "enter" }
local LOOK = { "INPUT_LOOK_UD", "INPUT_SCALED_LOOK_UD", "INPUT_LOOK_LR", "INPUT_SCALED_LOOK_LR" }

if type(SetNuiPersistent) == "function" then pcall(SetNuiPersistent, true) end -- timers, alarms and a call go on while it is away

PhoneSide = { may = false, shown = false, out = false, hand = false, typing = false }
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

local function block(on_: boolean, look: boolean?)
	if not has(input, "block") then return end
	for _, control in HANDS do pcall(input.block, control, on_, "phone") end
	for _, control in LOOK do pcall(input.block, control, on_ and not look, "phone") end
end
-- The mouse is the page's; the feet stay the player's. While they type, all keys are the page's.
local function focus()
	if not Side.shown then
		block(false)
		pcall(SetNuiFocusKeepInput, false)
		SetNuiFocus(false, false)
		return
	end
	-- Looking for a picture (client/lens.luau): the mouse turns the camera, but a click is a photo and no punch.
	local aim = Side.camera == "aim"
	pcall(SetNuiFocusKeepInput, not Side.typing and not aim)
	SetNuiFocus(Side.typing, not aim)
	block(true, aim)
end
Side.focus = focus
local holding = false
local function hold(on_: boolean)
	if on_ == holding or not has(anim, "play") then return end
	if on_ then
		local mine = me()
		local rec = mine and player(mine.id)
		if rec and type(rec.car) == "table" then return end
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
	Side.shown, Side.typing, Side.shut_at = false, false, now()
	focus()
	hold(false)
	send("close")
end
function Side.show(d)
	if not paged then return LM.sdk.notify("This game can't show the phone.") end
	if Side.hand then
		-- The page is the screen in the hand: it goes to the app when the phone is out.
		if d.app then send("app", d) end
		if not Side.out then LM.sdk.notify("Take your phone out with the Up arrow or D-pad up.") end
		return
	end
	if Side.shown and not d.app then return Side.close() end
	if not d.app and now() - (Side.shut_at or -9) < 0.5 then return end -- the key that just put it away also asked for it
	if not Side.shown and has(input, "overlay_busy") and input.overlay_busy() then return end
	Side.shown = true
	focus()
	hold(true)
	send("open", { inhand = false, app = d.app, params = d.params, state = { world = clock() } })
end
LM.network.listen("leonidamp:phone:open", function(d) if Side.may then Side.show(type(d) == "table" and d or {}) end end)
LM.network.listen("leonidamp:phone:close", function() Side.close() end)
LM.network.listen("leonidamp:phone:may", function(may)
	Side.may = may == true
	if not Side.may then
		Side.close()
		send("reset")
	end
	if Side.allow then Side.allow(Side.may) end
	if Side.may and Side.out then LM.network.send("leonidamp:phone:hello") end
end)
-- Everything the server says to the page.
LM.network.listen("leonidamp:phone:page", function(action, data)
	send(action, data)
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
on("tick", function()
	if Side.shown or paused or next(hidden) then settle() end
	if not Side.shown or Side.typing then return end
	if input.pressed("escape") and Side.camera ~= "aim" then send("nav", "back") end
	-- The core's key for the phone puts it away too.
	if input.pressed("m") then Side.close() end
end)
local beat = 0
LM.lifecycle.every(1000, function()
	beat += 1
	if (Side.shown or Side.out) and beat % 5 == 0 then send("state", { world = clock() }) end
	if not Side.shown or Side.camera == "aim" then return end
	-- F8, the console or a page of another resource had the mouse: it comes back when they are done.
	if type(IsNuiFocused) == "function" and not IsNuiFocused() and not (has(input, "overlay_busy") and input.overlay_busy()) then focus() end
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
hear("page", function(d, reply)
	reply({ ok = true })
	-- Beside the game B never belongs to the game: at the first screen it puts the phone away.
	PhonePad.page({ root = d.root == true and Side.out, scroll = d.scroll })
	if Side.front then Side.front(d.app) end
end)
hear("ready", function(_, reply)
	reply({ ok = true })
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
	LM.events.wait(100)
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
