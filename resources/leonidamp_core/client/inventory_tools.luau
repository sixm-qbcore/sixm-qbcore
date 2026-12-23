-- The quick slots' keys, and what the page asks for beyond single moves: sorting, many at once, the tabs. The server
-- decides everything; this only passes on what was pressed.
-- Quick slots that work with the screen closed are after Phantom Inventory by BlckPhantom (MIT, see LICENSE-phantom.txt).

local keys = {}
net.on("leonidamp:client:init", function(message)
	keys = {}
	for i, key in if type(message.quickKeys) == "table" then message.quickKeys else {} do
		if i <= 5 and type(key) == "string" and key ~= "" then
			if type(input.has_key) ~= "function" or input.has_key(key:lower()) then
				keys[i] = key:lower()
			else
				print(`"{key}" is no key: quick slot {i} has none`)
			end
		end
	end
end)

-- Whoever else has the keys now keeps them: a menu of ours (the quick actions read the numbers too), a page with the
-- mouse, the chat or the console, the game's own map, the phone.
-- And a list of another resource that reads the numbers without taking the keys: call("leonidamp_core", "holdNumbers",
-- resource, true), again at least once a second while it is open, and false at its end. The end counts a moment later,
-- so that the press that chose a line isn't a quick slot's as well.
local held = {} -- resource -> until when
local function numbers_held(): boolean
	local t = now()
	for name, till in held do
		if t < till then
			return true
		end
		held[name] = nil
	end
	return false
end
-- Whether this one said so itself, and not yet that it is over.
function Places.holdsNumbers(name: string): boolean
	return held[name] ~= nil and now() < held[name] - 0.25
end
if type(provide) == "function" then
	provide("holdNumbers", function(name, on_)
		if type(name) ~= "string" or name == "" or #name > 64 then
			return false
		end
		held[name] = now() + (if on_ == true then 1.5 else 0.25)
		return true
	end)
end

local function free(): boolean
	if numbers_held() then
		return false
	end
	if not LeonidaMP.player or Body.down or Page.isOpen() or Page.clear() or IsNuiFocused() then
		return false
	elseif type(input.overlay_busy) == "function" and input.overlay_busy() then
		return false
	elseif type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() then
		return false
	end
	if type(phone) == "table" and type(phone.state) == "function" then
		local ok, state, name = pcall(phone.state)
		return not (ok and state ~= nil and name ~= "away")
	end
	return true
end

on("tick", function()
	-- The page shows Q and E for turning over, and has no keyboard while they walk.
	if Page.walks() then
		for _, key in { "q", "e" } do
			if input.pressed(key) then
				return SendNUIMessage({ action = "inventoryKey", key = key })
			end
		end
	end
	for i, key in keys do
		if input.pressed(key) then
			if Page.walks() then
				-- The page has no keyboard while they walk: it puts what the pointer is on into that slot.
				SendNUIMessage({ action = "inventoryKey", slot = i })
			elseif free() then
				net.emit("leonidamp:inv:hot", i)
			end
			return
		end
	end
end)

net.on("leonidamp:client:quick", function(message)
	if Page.works and type(message) == "table" and not Page.isOpen() then
		SendNUIMessage({ action = "quick", slot = message.slot, items = message.items })
	end
end)
net.on("leonidamp:client:inventoryTab", function(message)
	if Page.inventory() and type(message) == "table" then
		SendNUIMessage({ action = "inventoryTab", id = message.id, view = message.view })
	end
end)

-- What the game knows of their health, 0 to 100, and their armour, 0 to 1; nil for what it doesn't say.
local function share(source: any, name: string): number?
	if type(source) ~= "table" or type(source[name]) ~= "function" then
		return nil
	end
	local ok, have, most = pcall(source[name])
	if not ok or type(have) ~= "number" or type(most) ~= "number" or most <= 0 then
		return nil
	end
	return math.clamp(have / most, 0, 1)
end
function Page.vitals(): (number?, number?)
	local well = share(health, "read")
	return well and well * 100, share(armour, "get")
end

if type(RegisterNUICallback) == "function" then
	local function route(name: string, fn)
		RegisterNUICallback(name, function(data, cb)
			cb({ ok = true })
			if Page.inventory() and type(data) == "table" then
				fn(data)
			end
		end)
	end
	route("inventorySort", function(d)
		net.emit("leonidamp:inv:sort", d.side, d.by)
	end)
	route("inventoryBulk", function(d)
		net.emit("leonidamp:inv:bulk", d.from, d.what)
	end)
	route("inventoryLook", function(d)
		if d.kind == "ground" then
			-- Whoever watches over a trunk or a bag hears that it is shut. What follows opens the pockets again.
			net.emit("leonidamp:inv:close")
		end
		net.emit("leonidamp:inv:look", d.kind)
	end)
	route("inventoryPage", function(d)
		net.emit("leonidamp:inv:page", d.id)
	end)
	route("inventoryAct", function(d)
		local args = type(d.args) == "table" and d.args or {}
		net.emit("leonidamp:inv:act", d.id, args[1], args[2], args[3])
	end)
	route("inventoryBag", function()
		net.emit("leonidamp:inv:bag")
	end)
	route("inventoryTab", function(d)
		net.emit("leonidamp:inv:tab", d.id, d.button)
	end)
end
