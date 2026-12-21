-- The keys of the game and those of our menus.

-- The game gets no keys while anything here wants them all: a form, a menu that holds
-- the player, someone lying on the ground. The platform knows one wish for the whole
-- resource, so they add up.
local holding = {}
function HoldKeys(why: string, on_: boolean)
	holding[why] = on_ or nil
	input.capture(next(holding) ~= nil)
end

-- The other way: a menu the player walks about with. Only its own keys are kept from the
-- game, and everything else goes on: walking, driving, looking around, talking.
MenuKeys = {}

-- To the game, a keyboard is a controller. Enter is its A, Backspace its B, the arrows its
-- D-pad (up is the phone), so those buttons are hidden from it. `also`: other keys that
-- stand for the same button, as running does. While one is down, the game has its button.
local BUTTONS = {
	{ pad = "up", key = "up", also = {} },
	{ pad = "down", key = "down", also = {} },
	{ pad = "left", key = "left", also = {} },
	{ pad = "right", key = "right", also = { "e" } },
	{ pad = "a", key = "enter", also = { "shift", "space" } },
	{ pad = "b", key = "backspace", also = { "r" } },
}
-- Escape is the button of the game's own menu, which the platform doesn't let anyone hide:
-- what it does is blocked instead.
local PAUSE = { "INPUT_FRONTEND_PAUSE", "INPUT_FRONTEND_PAUSE_ALTERNATE" }

local wishes = {}
local taken, paused, let_go_at = false, false, -10

-- Without these the game would hear a menu's keys too: menus then hold the player.
function MenuKeys.able(): boolean
	return type(input.block) == "function" and type(input.hide_pad) == "function"
end

-- The key that closed a menu is still down then, and the game would take it as a press of
-- its own: it gets a button back once its key is up. A controller's can't be asked: a moment.
local function still_down(key: string): boolean
	local t = now() - let_go_at
	return t < 0.35 or (t < 2 and input.down(key))
end

local function settle()
	for _, b in BUTTONS do
		local hide = b.hidden == true
		if taken then
			hide = true
			for _, key in b.also do
				hide = hide and not input.down(key)
			end
		elseif hide then
			hide = still_down(b.key)
		end
		if hide ~= (b.hidden == true) then
			b.hidden = hide
			input.hide_pad(b.pad, hide)
		end
	end
	local block = taken or (paused and still_down("escape"))
	if block ~= paused then
		paused = block
		Body.block("menu", PAUSE, block)
	end
end

function MenuKeys.take(why: string, on_: boolean)
	wishes[why] = on_ or nil
	local want = next(wishes) ~= nil
	if want ~= taken and MenuKeys.able() then
		taken = want
		if not want then
			let_go_at = now()
		end
		settle()
	end
end

on("tick", function()
	if taken or paused or now() - let_go_at < 3 then
		settle()
	end
end)

local DELAY, EVERY = 0.4, 0.08 -- an arrow held down goes on by itself
local due = {}
local PLAIN = { home = "home", ["end"] = "end", pageup = "page_up", pagedown = "page_down" }

-- What was pressed for a menu since the last frame: "up", "down", "page_up", "page_down",
-- "home", "end", "accept", "back" (one step), "close" (all of it), and whether it was on a
-- controller. Nothing while someone types in the chat or has the console open.
function MenuKeys.read(): ({ string }, boolean)
	local out, by_pad = {}, false
	local function pad(button: string): boolean
		local hit = type(input.pad_pressed) == "function" and input.pad_pressed(button) == true
		by_pad = by_pad or hit
		return hit
	end
	for _, way in { "up", "down" } do
		if pad(way) or input.pressed(way) or input.action_pressed(way) then
			table.insert(out, way)
			due[way] = now() + DELAY
		elseif due[way] and input.down(way) then
			if now() >= due[way] then
				table.insert(out, way)
				due[way] = now() + EVERY
			end
		else
			due[way] = nil
		end
	end
	for key, name in PLAIN do
		if input.pressed(key) then
			table.insert(out, name)
		end
	end
	if pad("a") or input.pressed("enter") or input.action_pressed("accept") then
		table.insert(out, "accept")
	elseif pad("b") or input.pressed("backspace") then
		table.insert(out, "back")
	elseif input.pressed("escape") or input.action_pressed("back") then
		table.insert(out, "close")
	end
	return out, by_pad
end
