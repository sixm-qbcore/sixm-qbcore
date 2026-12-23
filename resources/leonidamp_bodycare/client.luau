-- The player's own game: holds what a wound takes from them, and shows the page. The server decides everything.
local EVENT = "leonidamp_bodycare:"
local N, L = LM.network, LM.lifecycle

-- What a heavy leg wound takes -------------------------------------------------

local CONTROLS = { jump = "jump", sprint = "INPUT_SPRINT" }
local held = {}

local function hold(wanted)
	if type(input) ~= "table" or type(input.block) ~= "function" then
		return
	end
	for name, control in CONTROLS do
		local on_ = wanted[name] == true
		if held[name] ~= on_ and pcall(input.block, control, on_, "bodycare") then
			held[name] = on_ or nil
		end
	end
end

-- The page -----------------------------------------------------------------------
-- The platform's functions are there also when its browser can't show anything: only what they answer, and the page's own
-- "ready", say whether it can. The controller goes from the platform to the page by itself.

local nui = type(SendNUIMessage) == "function" and type(SetNuiFocus) == "function"
local WAIT = 5 -- seconds a page may take to say it is there
local visible, ready = false, false
local sheet = nil -- what it shows, for a page that is loaded again
local lost, lostAt = 0, 0 -- how often the keys went away from it, and since when

local function clear(on_: boolean)
	if type(call) == "function" then
		LM.core.clearScreen("leonidamp_bodycare", on_)
	end
end

local function close(tell: string?)
	if not visible then
		return
	end
	visible, sheet = false, nil
	clear(false)
	SetNuiFocus(false, false)
	SendNUIMessage({ close = true })
	if tell then
		N.send(EVENT .. "do", tell)
	end
end

local function open(m)
	if not nui or SetNuiFocus(true, true) == false then
		visible, sheet = false, nil
		clear(false)
		return N.send(EVENT .. "do", "menu")
	end
	local first = not visible
	visible, sheet = true, m
	clear(true)
	SendNUIMessage(m)
	if first then
		lost = 0
		if not ready then
			set_timeout(WAIT * 1000, function()
				if visible and not ready then
					close("menu")
				end
			end)
		end
	end
end

N.listen(EVENT .. "state", function(effects)
	hold(if type(effects) == "table" then effects else {})
end)

N.listen(EVENT .. "page", function(m)
	if type(m) ~= "table" then
		close()
	elseif m.words then
		open(m)
	elseif visible then -- else: shut here a moment ago
		sheet.state = m.state
		SendNUIMessage(m)
	end
end)

if nui then
	RegisterNUICallback("ready", function(_, reply)
		reply({ ok = true })
		ready = true
		if visible then
			SendNUIMessage(sheet) -- it was opened before it was there, or it is a new copy
		end
	end)
	RegisterNUICallback("do", function(d, reply)
		reply({ ok = true })
		if not visible or type(d) ~= "table" then
			return
		end
		if d.what == "close" then
			close("close")
		elseif d.what == "look" or d.what == "treat" then
			N.send(EVENT .. "do", d.what, d.a, d.b)
		end
	end)
	L.every(700, function()
		if not visible then
			return
		end
		clear(true)
		if type(IsNuiFocused) ~= "function" or IsNuiFocused() or (type(input.overlay_busy) == "function" and input.overlay_busy()) then
			return
		end
		-- The platform takes the keys from a page that hangs, and for who holds Escape. Once may be chance.
		if now() - lostAt > 10 then
			lost, lostAt = 0, now()
		end
		lost += 1
		if lost > 1 or SetNuiFocus(true, true) == false then
			close("close")
		end
	end)
end

L.listen("resource_started", function()
	N.send(EVENT .. "ready")
end)
LM.events.on("playerUnloaded", function()
	hold({})
	close()
end)
L.listen("resource_stopping", function()
	hold({})
	close()
end)
