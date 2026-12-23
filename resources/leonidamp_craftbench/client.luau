-- The page of the bench. The server decides everything: here the page is shown, and what is pressed goes to the server.
-- Folded, only its strip with the progress stays and the player walks freely. The controller is the page's own to hear: the
-- platform tells the page that has the keys, and no script.
local CHANNEL = "leonidamp_craftbench:"
local nui = type(SendNUIMessage) == "function" and type(SetNuiFocus) == "function"
local held = false -- the page has the keys
local session = nil
local folded = nil -- when the player folded it, until the server says so too
local WAIT = 5 -- seconds the page may take to load
local missing = nil -- since when it is not there
local taken = nil -- when the keys went away from it

local function clear(on: boolean) pcall(LM.core.clearScreen, "leonidamp_craftbench", on) end

-- False when the page can't have the keys: its browser never started, or is gone.
local function hold(on: boolean): boolean
	if held == on then return true end
	if on and SetNuiFocus(true, true) == false then return false end
	held = on
	clear(on)
	if not on then SetNuiFocus(false, false) end
	return true
end

local function close()
	session, folded = nil, nil
	if not nui then return end
	hold(false)
	SendNUIMessage({ close = true })
end

-- Everything is given back, and the server goes on with the core's menu.
local function lost()
	close()
	LM.network.send(CHANNEL .. "nopage")
end

-- The strip stays while there is work, else the server closes it. The keys go back at once.
local function fold()
	folded = now()
	hold(false)
	LM.network.send(CHANNEL .. "do", session, "fold")
end

LM.network.listen(CHANNEL .. "page", function(message)
	if not nui then return end
	if type(message) ~= "table" then return close() end
	if message.close then
		if message.id == session then close() end
		return
	end
	if type(message.sheet) == "table" then
		if message.sheet.id ~= session then missing, taken = nil, nil end
		session, folded = message.sheet.id, nil
	end
	if not session then return end
	if message.folded then
		folded = nil
	elseif folded and now() - folded < 1 then
		return -- it was on its way when they folded it
	end
	SendNUIMessage(message)
	if not hold(message.folded ~= true) then lost() end
end)

if nui then
	RegisterNUICallback("do", function(data, reply)
		reply({ ok = true })
		if type(data) ~= "table" or not session then return end
		if data.what == "fold" then return fold() end
		local id = session
		if data.what == "close" then close() end -- the keys go back at once, not when the server has answered
		LM.network.send(CHANNEL .. "do", id, data.what, data.a, data.b)
	end)
	RegisterNUICallback("ready", function(_, reply)
		reply({ ok = true })
		LM.network.send(CHANNEL .. "ready")
	end)
	-- The core forgets who clears the screen after three seconds, and F8 or the console may have taken the keys.
	LM.lifecycle.every(700, function()
		if not held then return end
		-- False while it loads as well, so a page that comes late is waited for.
		if type(IsNuiReady) == "function" and not IsNuiReady() then
			missing = missing or now()
			if now() - missing >= WAIT then return lost() end
		else
			missing = nil
		end
		clear(true)
		if type(IsNuiFocused) ~= "function" or IsNuiFocused() then return end
		if type(input.overlay_busy) == "function" and input.overlay_busy() then return end
		-- The platform takes the keys from a page that hangs, and for who holds Escape. Once may be chance.
		if taken and now() - taken < 10 then return fold() end
		taken = now()
		if SetNuiFocus(true, true) == false then lost() end
	end)
	LM.lifecycle.listen("resource_started", function() SendNUIMessage({ close = true }) end)
end

LM.lifecycle.listen("resource_stopping", function() if nui then hold(false) end end)
LM.events.on("playerUnloaded", close)
