-- The two keys, and the commands behind built-in lines. What a key opens is for the server to say.

local keys = {}
for menu, key in Config.keys do
	if type(key) == "string" and key ~= "" then
		if input.has_key(key) then
			keys[menu] = key:lower()
		else
			print(`"{key}" is no key: the {menu} menu has only its command`)
		end
	end
end

local lines = {}
for _, entry in Builtin do
	lines[entry.id] = entry
end

-- A menu that people walk about with takes no keys from the game, so the platform doesn't call it open: what the core
-- shows is remembered here. A menu and a dialog take each other's place, a bar has its own. The answer to one goes to
-- the server only, which tells us about it.
local shown, pockets = {}, false -- "screen" / "bar" -> id
for name, place in { ["leonidamp:ui:menu"] = "screen", ["leonidamp:ui:dialog"] = "screen", ["leonidamp:ui:progress"] = "bar" } do
	LM.network.listen(name, function(id) shown[place] = id end)
end
local function over(id)
	for place, open in shown do
		if open == id then shown[place] = nil end
	end
end
LM.network.listen("leonidamp:ui:close", over)
LM.network.listen("leonidamp_quickmenu:answered", over)
LM.network.listen("leonidamp:client:inventory", function(m)
	pockets = type(m) == "table" and m.open == true
end)
LM.network.listen("leonidamp_quickmenu:closed", function() pockets = false end)

local function free(): boolean
	if not LM.player() or pockets or next(shown) then
		return false
	elseif type(input.overlay_busy) == "function" and input.overlay_busy() then
		return false -- the radial menu, the console, a page with the mouse, a text field
	elseif type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() then
		return false
	end
	if type(phone) == "table" and type(phone.state) == "function" then
		local ok, state, name = pcall(phone.state)
		return not (ok and state ~= nil and name ~= "away")
	end
	return true
end

local function ask(menu: string)
	LM.network.send("leonidamp_quickmenu:open", menu)
end

if next(keys) then
	LM.lifecycle.listen("tick", function()
		for menu, key in keys do
			if input.pressed(key) and free() then
				return ask(menu)
			end
		end
	end)
end

-- The command was typed: the chat or the console may need a moment to close.
local waiting
LM.network.listen("leonidamp_quickmenu:ask", function(menu)
	if menu ~= "actions" and menu ~= "job" then
		return
	end
	if waiting then
		clear_timer(waiting)
	end
	local tries = 0
	waiting = set_interval(100, function()
		tries += 1
		local go = free()
		if go or tries >= 20 then
			clear_timer(waiting)
			waiting = nil
			if go then ask(menu) end
		end
	end)
end)

-- An id of our own list and places in the lists of our own config, never a command or its words.
LM.network.listen("leonidamp_quickmenu:run", function(id, first, second)
	local entry = type(id) == "string" and lines[id]
	if not entry or not entry.line or not LM.player() then
		return
	end
	if entry.choose == "jail" then
		local minutes = type(first) == "number" and Config.jail.minutes[first]
		local reason = type(second) == "number" and Config.jail.reasons[second]
		if minutes and reason then
			execute(`{entry.line} {minutes} {reason}`)
		end
		return
	end
	execute(entry.line)
end)
