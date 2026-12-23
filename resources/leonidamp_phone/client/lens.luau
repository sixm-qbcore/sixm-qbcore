-- The camera. Beside the game the phone steps aside and the player looks for a picture; in the hand it is the game's own
-- camera on the phone. Either way the photo is the game's frame, goes to the page in pieces and comes back as a JPEG for the
-- server. Side.camera: "aim" (looking, beside the game), "armed" (the next Enter opens the game's camera), "game" (it is open).

local Side, Pad = PhoneSide, PhonePad
local function has(api, name: string): boolean return type(api) == "table" and type(api[name]) == "function" end
local PIECE = 24000 -- letters in one message, as the server takes them (server/apps/media.luau)
local WIDTH = 1280 -- the page makes it smaller
local CAMERA = "25584db6" -- the game's Camera app

local function can(): boolean
	for _, name in if Side.hand then { "photo", "photo_poll", "native", "native_go", "native_open" } else { "photo", "photo_poll" } do
		if not has(phone, name) then return false end
	end
	return true
end
local function tell(event: string, data)
	Side.send("push", { app = "camera", event = event, data = data or {} })
end
function Side.game.camera() return { can = can(), hand = Side.hand } end

---------------------------------------------------------------------------
-- A photo
---------------------------------------------------------------------------

local busy = false
-- Waits. The game's frame as a PNG in base64, or nil.
local function shoot(): string?
	if busy or not can() then return nil end
	busy = true
	local png: string? = nil
	local ok, asked = pcall(phone.photo, WIDTH)
	local till = now() + 9 -- the game forgets it after ten seconds
	while ok and asked and not png and now() < till do
		LM.events.wait(50)
		local fine, got, why = pcall(phone.photo_poll)
		if not fine or why then break end
		if type(got) == "string" and got ~= "" then png = got end
	end
	busy = false
	return png
end
-- A few in each moment: all at once would be a hitch.
local function deliver(key: string, png: string)
	local n = math.ceil(#png / PIECE)
	for i = 1, n do
		Side.send("part", { key = key, i = i, n = n, s = png:sub((i - 1) * PIECE + 1, i * PIECE) })
		if i % 6 == 0 then LM.events.wait(15) end
	end
end
function Side.game.photo(d)
	if Side.camera ~= "aim" or not Side.may or type(d.key) ~= "string" or #d.key > 40 then return nil end
	local png = shoot()
	if not png then return nil end
	LM.events.thread(deliver, d.key, png)
	return true
end

if type(RegisterNUICallback) == "function" then
	RegisterNUICallback("photo", function(d, reply)
		local good = Side.may and type(d) == "table" and type(d.key) == "string" and #d.key <= 24 and type(d.i) == "number" and type(d.n) == "number"
			and type(d.s) == "string" and #d.s <= PIECE
		if good then LM.network.send("leonidamp:phone:photo", d.key, d.i, d.n, d.s) end
		reply({ ok = good == true })
	end)
end

---------------------------------------------------------------------------
-- Beside the game
---------------------------------------------------------------------------

local mouse = Pad.reader()
-- While somebody looks for a picture the screen is theirs: no HUD, no prompts, and nothing else that takes a click. The core
-- forgets it after three seconds, so it is said again.
local function clear_view(on_: boolean) pcall(LM.core.clearScreen, resource, on_) end
LM.lifecycle.every(1000, function()
	if Side.camera == "aim" then clear_view(true) end
end)
local function stop_aim()
	if Side.camera ~= "aim" then return end
	Side.camera = nil
	clear_view(false)
	if Side.shown then Side.focus() end
	tell("rest")
end
function Side.game.aim(d)
	if d.on ~= true then
		stop_aim()
		return true
	end
	if Side.hand or not Side.shown or not Side.may or not can() then return nil end
	Side.camera, Side.typing = "aim", false
	mouse.forget()
	Side.focus()
	clear_view(true)
	return true
end
-- Something else came to the front, a call or an app the server opened: they need the mouse again.
function Side.front(app: string?)
	if app ~= "camera" then stop_aim() end
end

---------------------------------------------------------------------------
-- In the hand
---------------------------------------------------------------------------

local function let_go()
	pcall(phone.native_go, false)
	pcall(phone.native, nil)
	Side.camera = nil
	tell("rest")
end
function Side.game.native(d)
	if d.on ~= true then
		if Side.camera == "armed" then let_go() end
		return true
	end
	if not Side.hand or not Side.out or not Side.may or not can() then return nil end
	if Side.camera then return true end
	local ok, chosen = pcall(phone.native, CAMERA)
	local ran, ready = false, false
	if ok and chosen then ran, ready = pcall(phone.native_go, true) end
	if not ran or not ready then
		pcall(phone.native, nil)
		return nil
	end
	Side.camera = "armed"
	return true
end
local count = 0
local function snap()
	if busy then return end
	count += 1
	local key = `game-{count}`
	local png = shoot()
	if not png then return tell("failed") end
	tell("shot", { key = key }) -- the page waits for the pieces from here on
	deliver(key, png)
end

---------------------------------------------------------------------------
-- Presses, and the end of it
---------------------------------------------------------------------------

local AIM = { enter = "shoot", left = "left", right = "right", down = "timer" }
function Side.grab(name: string): boolean
	if Side.camera == "aim" then
		if name == "back" then stop_aim() elseif AIM[name] then tell("key", { k = AIM[name] }) end
		return true
	elseif Side.camera == "armed" then
		return name == "enter" -- the game's: it opens the camera with it
	elseif Side.camera == "game" then
		if name == "enter" then LM.events.thread(snap) end
		return true
	end
	return false
end

on("tick", function()
	if not Side.camera then return end
	if Side.camera == "aim" then
		if not Side.shown or not Side.may then return stop_aim() end
		if mouse.hit("escape", input.down("escape"), input.pressed("escape")) then return stop_aim() end
		if mouse.hit("mouse1", input.down("mouse1"), input.pressed("mouse1")) then
			Pad.use("keys")
			tell("key", { k = "shoot" })
		end
		local turned = has(input, "wheel") and input.wheel() or 0
		if turned ~= 0 then tell("key", { k = if turned > 0 then "left" else "right" }) end
		return
	end
	local ok, open = pcall(phone.native_open)
	open = ok and open == true
	if not Side.out or not Side.may or Side.camera == "game" and not open then return let_go() end
	if open then Side.camera = "game" end
end)

LM.lifecycle.listen("resource_stopping", function()
	if Side.camera == "armed" or Side.camera == "game" then let_go() end
	Side.camera = nil
end)
