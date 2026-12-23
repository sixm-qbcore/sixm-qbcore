-- The page as the screen of the phone in the character's hand, for who chose that and where the game can do it; else it stays
-- beside the game. And the keyboard: arrows, Enter, Backspace and typed text, in the hand and where the page doesn't hold the
-- input itself (PhoneSide.held).

local Side, Pad = PhoneSide, PhonePad
local function has(api, name: string): boolean return type(api) == "table" and type(api[name]) == "function" end
local PAGE = "leonidaos" -- the name of the picture the page is drawn into
local PHONE = 1291350480 -- INPUT_PHONE, by its hash: the control that takes the game's phone out

local HOW = {
	en = "Arrows and Enter to choose, Backspace for back, Space for home. Controller: D-pad, A, B and X.",
	fr = "Flèches et Entrée pour choisir, Retour arrière pour revenir, Espace pour l’accueil. Manette : croix, A, B et X.",
}

function Side.can_hand(): boolean
	for _, name in { "available", "screen_page", "takeover", "events" } do
		if not has(phone, name) then return false end
	end
	local ok, can = pcall(phone.available)
	return ok and can == true
end
local function state(): string?
	if not has(phone, "state") then return nil end
	local ok, _, name = pcall(phone.state)
	return if ok then name else nil
end

-- The player's choice. Until they make one it is the server's.
local wish = Config.show
pcall(function() wish = store.get("show") or wish end)

---------------------------------------------------------------------------
-- Out and away
---------------------------------------------------------------------------

-- `opened`: the page knows it is out. `old`: the phone was out already when the screen was taken over, and shows the
-- game's own until it comes out anew.
local opened, old, explained = false, false, false

-- While they type in the hand all keys are the page's. With the controller they write on the phone's own keyboard.
function Side.typed(on_: boolean)
	on_ = on_ and Side.out and Side.may and Pad.device ~= "pad"
	if on_ == Side.typing then return end
	Side.typing = on_
	pcall(input.capture, on_)
	pcall(input.text, on_)
	if on_ then pcall(input.typed) end -- what is left of before isn't part of it
end
local function open()
	opened = true
	Side.send("open", { inhand = true, state = { world = Side.clock() } })
end
local function take_out()
	if Side.out or old then return end
	local is = state()
	if is == "away" or is == "closing" then return end -- a late word about a tile
	Side.out = true
	if not Side.may then return end
	open()
	LM.network.send("leonidamp:phone:hello")
	if not explained then
		explained = true
		LM.sdk.notify(HOW[LM.locale(Config.locale)] or HOW.en, 7000)
	end
end
local function put_away()
	old = false
	if not Side.out then return end
	Side.typed(false)
	Side.out, opened = false, false
	Side.send("close")
end

-- Without a phone on them, or in cuffs, the game's own must not come out in its place.
local barred = false
local function bar(on_: boolean)
	if on_ == barred or not has(input, "block") then return end
	barred = on_
	pcall(input.block, PHONE, on_, "phone_none")
end
function Side.allow(may: boolean)
	bar(Side.hand and not may)
	if not may then return Side.typed(false) end
	if Side.out and not opened then open() end
end

---------------------------------------------------------------------------
-- One way or the other
---------------------------------------------------------------------------

local function enter(): boolean
	if Side.hand then return true end
	if not Side.can_hand() then return false end
	local drawn, picture = pcall(phone.screen_page, PAGE)
	local ok, taken = false, nil
	if drawn and picture then ok, taken = pcall(phone.takeover, true) end
	if not ok or taken ~= true then
		-- Another resource has the phone, or this game can't: the page goes back over the game.
		print(`phone in the hand: {if not drawn then picture else taken or "refused"}`)
		if drawn then pcall(phone.screen_page, nil) end
		return false
	end
	Side.close()
	Side.hand = true
	local is = state()
	old = is ~= nil and is ~= "away"
	pcall(phone.events) -- of before
	bar(not Side.may)
	return true
end
local function leave()
	if not Side.hand then return end
	put_away()
	bar(false)
	Side.hand = false
	pcall(phone.takeover, false)
	pcall(phone.screen_page, nil)
end
local tries = 0
function Side.apply(set: string)
	wish, tries = if set == "hand" then "hand" else "game", 0
	if wish == "game" then return leave() end
	local was = Side.shown
	if enter() and was then LM.sdk.notify("Take your phone out with the Up arrow or D-pad up.") end
end
Side.gone = leave

if wish == "hand" then enter() end
-- The game may need a moment until its phone can be changed. Not under their fingers: only while the page is away.
LM.lifecycle.every(1000, function()
	if wish ~= "hand" or Side.hand or Side.shown or tries >= 10 or not Side.can_hand() then return end
	tries += 1
	enter()
end)

LM.lifecycle.listen("phone_state", function(_, name)
	if not Side.hand then return end
	if name == "away" or name == "closing" then put_away() elseif name == "home" then take_out() end
end)

---------------------------------------------------------------------------
-- The keyboard
---------------------------------------------------------------------------

local ARROWS = { "up", "down", "left", "right" }
local ONCE = { enter = "enter", backspace = "back" }
local keys = Pad.reader()
local function press(name: string)
	Pad.use("keys")
	Pad.press(name)
end
on("tick", function()
	if Side.hand then
		local ok, list = pcall(phone.events)
		for _, e in if ok and type(list) == "table" then list else {} do
			if e.kind == "exit" then put_away() elseif e.kind == "focus" or e.kind == "launch" then take_out() end
		end
	end
	if Side.typing or Side.held or not (Side.shown or Side.out and Side.may) then
		keys.forget() -- the Enter that answered a call is still down when the keys come back here
		if Side.typing and Side.out then
			local text = input.typed()
			if type(text) == "string" and text ~= "" then Side.send("typed", { text = text }) end
		end
		return
	end
	for _, way in ARROWS do
		if keys.step(way, input.down(way), input.pressed(way)) then press(way) end
	end
	for key, name in ONCE do
		if keys.hit(key, input.down(key), input.pressed(key)) then press(name) end
	end
	-- Beside the game Space is the player's jump.
	if Side.out and keys.hit("space", input.down("space"), input.pressed("space")) then press("home") end
end)
