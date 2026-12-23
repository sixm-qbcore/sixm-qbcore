-- The controller on the phone, and what a press means, whatever it came from. While the page holds the input (PhoneSide.held)
-- the platform tells the page itself, and nothing is read here. Read before core.luau, which names PhoneSide:
-- it is looked up when something happens, not at the start.

local function has(api, name: string): boolean return type(api) == "table" and type(api[name]) == "function" end

PhonePad = { device = "keys" }
local Pad = PhonePad
local page = { root = true, scroll = false } -- as the page last told: its first screen, something to scroll

function Pad.page(d)
	page.root, page.scroll = d.root == true, d.scroll == true
end
-- The page names the buttons it shows after what is in use, and opens its own keyboard for a controller.
function Pad.use(kind: string)
	if Pad.device == kind then return end
	Pad.device = kind
	PhoneSide.send("device", kind)
end

-- Every press goes through here: up, down, left, right, enter, back, home, and x, y, lb, rb of the controller.
-- Side.grab(name) answers true to keep one for itself (the camera).
local EXTRA = { x = true, y = true, lb = true, rb = true }
function Pad.press(name: string)
	if PhoneSide.grab and PhoneSide.grab(name) then return end
	if EXTRA[name] then PhoneSide.send("pad", { k = name }) else PhoneSide.send("nav", name) end
end

-- Remembers what is down. A press is one that began while we looked: a key that was already down (it took the phone out,
-- it ended a text) counts once it has been up.
local DELAY, EVERY = 0.4, 0.09 -- a direction held down goes on by itself
function Pad.reader()
	local was, due = {}, {}
	local reader = {}
	-- `quick`: pressed and let go between two frames.
	function reader.hit(name: string, down: boolean, quick: boolean?): boolean
		local is = down or quick == true
		local new = is and was[name] == false
		was[name] = is
		return new
	end
	function reader.step(name: string, down: boolean, quick: boolean?): boolean
		if reader.hit(name, down, quick) then
			due[name] = now() + DELAY
			return true
		end
		if not down then due[name] = nil end
		if not due[name] or now() < due[name] then return false end
		due[name] = now() + EVERY
		return true
	end
	function reader.forget()
		table.clear(was)
		table.clear(due)
	end
	return reader
end

---------------------------------------------------------------------------
-- The keyboard, that is a controller to the game
---------------------------------------------------------------------------

-- The runner presses these buttons for these keys. The phone reads keys as keys: such a press must not count twice.
local TWINS = {
	up = { "up" }, down = { "down" }, left = { "left" }, right = { "right", "e" }, a = { "enter", "shift", "space" }, b = { "backspace", "r" },
	x = { "x" }, y = { "y" }, lb = { "q" }, rb = { "e" }, walk = { "w", "a", "s", "d" }, look = { "i", "j", "k", "l" },
}
local seen = {}
local function key_down(key: string): boolean
	local ok, down = pcall(input.down, key)
	return ok and down == true
end
local function by_key(button: string): boolean
	for _, key in TWINS[button] do
		if key_down(key) then
			seen[button] = now()
			return true
		end
	end
	return now() - (seen[button] or -9) < 0.15 -- the button may come up a frame after its key
end

---------------------------------------------------------------------------
-- What the game must not hear
---------------------------------------------------------------------------

-- The page's own buttons. The keys that stand for them stay the player's: while one is down the game has the button.
-- At the wheel they are the car's: the D-pad, A and B are enough for the phone.
-- B is the core's beside the game; in the hand it puts the phone away from the first screen, and belongs to the page elsewhere.
local KEPT = { x = { "x" }, y = { "y" }, lb = { "q" }, rb = { "e" }, b = { "r" } }
local hidden, over = {}, {}
local function settle(live: boolean, pad)
	if not has(input, "hide_pad") then return end
	local Side = PhoneSide
	for button, keys in KEPT do
		local hide = live and not Side.wheel and Side.camera ~= "game" and (button ~= "b" or Side.out and not page.root)
		if hide then
			over[button] = nil
		elseif hidden[button] then
			-- Its press isn't over: given back now, the game would take it for one of its own.
			over[button] = over[button] or now()
			hide = now() - over[button] < 2 and (pad ~= nil and pad[button] == true or button == "b" and key_down("backspace"))
		end
		for _, key in keys do hide = hide and not key_down(key) end
		if hide ~= (hidden[button] == true) then
			hidden[button] = hide or nil
			pcall(input.hide_pad, button, hide)
		end
	end
end

local LOOK = { "INPUT_LOOK_UD", "INPUT_SCALED_LOOK_UD", "INPUT_LOOK_LR", "INPUT_SCALED_LOOK_LR" }
local still = false
local function hold_camera(on_: boolean)
	if on_ == still or not has(input, "block") then return end
	still = on_
	for _, control in LOOK do pcall(input.block, control, on_, "phone_scroll") end
end

---------------------------------------------------------------------------
-- Reading it
---------------------------------------------------------------------------

local reader = Pad.reader()
local PRESSES = { a = "enter", b = "back", x = "x", y = "y", lb = "lb", rb = "rb" }
-- The left stick is the player's own: they walk with it, also with the phone in the hand.
local SPEED = 1500 -- pixels of the page in a second, with the stick all the way
local last, rest = 0, 0
local function scroll(pad)
	local y, t = tonumber(pad.ry) or 0, now()
	local passed = math.min(t - last, 0.1)
	last = t
	local on_ = page.scroll and not PhoneSide.camera and Pad.device == "pad" and math.abs(y) > 0.2 and not by_key("look")
	hold_camera(on_)
	if not on_ then
		rest = 0
		return
	end
	rest -= y * math.abs(y) * SPEED * passed -- up is positive on the stick, down on the page
	local whole = math.round(rest)
	if whole ~= 0 then
		rest -= whole
		PhoneSide.send("scroll", whole)
	end
end

local function idle()
	reader.forget()
	hold_camera(false)
end
local on_before = false
on("tick", function()
	local Side = PhoneSide
	if not Side then return end
	local live = Side.shown or Side.out and Side.may
	if live and not on_before then Side.send("device", Pad.device) end
	on_before = live
	if not live and not next(hidden) then return idle() end
	local pad = has(input, "pad") and input.pad() or nil
	if pad and pad.connected == false then pad = nil end
	settle(live, pad)
	-- While they type on the keyboard its letters are buttons too. What was down before the page let go is no press.
	if not live or not pad or Side.typing or Side.held then return idle() end
	for _, way in { "up", "down", "left", "right" } do
		if reader.step(way, pad[way] == true and not by_key(way)) then
			Pad.use("pad")
			Pad.press(way)
		end
	end
	for button, name in PRESSES do
		if reader.hit(button, pad[button] == true and not by_key(button)) then
			if not (Side.wheel and EXTRA[name]) then
				Pad.use("pad")
				Pad.press(name)
			end
		end
	end
	scroll(pad)
end)

LM.lifecycle.listen("resource_stopping", function()
	idle()
	for button in table.clone(hidden) do pcall(input.hide_pad, button, false) end
	table.clear(hidden)
end)
