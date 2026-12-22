-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Shows the incidents the server sends, and answers its question with a key. The server decides everything else.
-- Someone who never gets an incident never runs any of this: the timer and the key handler start with the first.
local MARKS = 60 -- of the 100 a resource may have, and the 500 of the whole map: the others need theirs
local canMap = type(map) == "table" and type(map.marks) == "function"

local function number(v)
	return type(v) == "number" and v == v and math.abs(v) <= 100000 and v or nil
end

---------------------------------------------------------------------------
-- The map
---------------------------------------------------------------------------

local list = {}
local blink, blinking = 0.5, nil -- the timer while a zone flashes
local retry = 0
local most, ring, kind = MARKS, 8, "place" -- what this build took last

local function label(text)
	text = type(text) == "string" and text or ""
	local past = utf8.offset(text, 33)
	return past and text:sub(1, past - 1) or text
end

local function marks(lit)
	local out = {}
	for _, a in list do
		if #out < most then
			table.insert(out, { x = a.x, y = a.y, z = a.z, kind = kind, label = a.label, icon = a.icon, colour = a.icon and a.colour })
		end
	end
	-- The zones only take what the incidents themselves leave.
	for _, a in list do
		if a.radius <= 0 or ring == 0 or #out + ring > most or (a.till > now() and not lit) then continue end
		for i = 1, ring do
			local turn = i / ring * 2 * math.pi
			table.insert(out, { kind = kind, label = a.label, z = a.z,
				x = a.x + a.radius * math.cos(turn), y = a.y + a.radius * math.sin(turn) })
		end
	end
	return out
end

local function draw(lit)
	if not canMap then return end
	local ok, why = pcall(map.marks, marks(lit))
	if ok then return end
	-- A list that is refused leaves the last one there: give less until this build, or a full map, takes it.
	local left = tonumber(tostring(why):match("at most (%d+)"))
	if left then most = math.min(left, MARKS)
	else ring, kind = 0, "after" end
	if not pcall(map.marks, marks(lit)) then
		ring, kind = 0, "after"
		if not pcall(map.marks, marks(lit)) then pcall(map.marks, {}) end
	end
	retry += 1
	local mine = retry
	if #list > 0 then
		set_timeout(5000, function()
			if mine ~= retry or #list == 0 then return end
			most = MARKS
			if not blinking then draw(true) end
		end)
	end
end

local function flash()
	if blinking then return end
	local lit = true
	local timer
	timer = set_interval(blink * 1000, function()
		if blinking ~= timer then return clear_timer(timer) end
		local more = false
		for _, a in list do more = more or a.till > now() end
		lit = not lit or not more
		draw(lit)
		if not more then
			blinking = nil
			clear_timer(timer)
		end
	end)
	blinking = timer
end

---------------------------------------------------------------------------
-- The route of the one they respond to
---------------------------------------------------------------------------

local route -- {id, token}
local function leaveRoute()
	if route and route.token and type(map.waypoint_release) == "function" then
		pcall(map.waypoint_release, route.token) -- never one the player has put there since
	end
	route = nil
end

LM.network.listen("leonidamp_incidents:route", function(r)
	if type(r) ~= "table" then return end
	if r.off then
		if route and route.id == r.id then leaveRoute() end
		return
	end
	local x, y, z = number(r.x), number(r.y), number(r.z)
	if not (x and y and z) then return end
	leaveRoute()
	local set = type(map) == "table" and (map.route or map.waypoint)
	local ran, ok, token = false, false, nil
	if type(set) == "function" then ran, ok, token = pcall(set, x, y, z) end
	if ran and ok == true then
		route = { id = r.id, token = token }
	elseif type(r.fail) == "string" then
		ui.notify(r.fail, 6000)
	end
end)

LM.network.listen("leonidamp_incidents:map", function(sent, seconds)
	list = {}
	blink = math.clamp(number(seconds) or 0.5, 0.2, 5)
	local flashing, routed = false, false
	for _, a in type(sent) == "table" and sent or {} do
		local x, y, z = number(a.x), number(a.y), number(a.z)
		if not (x and y and z) then continue end
		local till = now() + math.max(0, number(a.flash) or 0)
		table.insert(list, { id = a.id, x = x, y = y, z = z, till = till, label = label(a.label),
			radius = math.clamp(number(a.radius) or 0, 0, 500),
			icon = type(a.icon) == "string" and a.icon or nil, colour = type(a.colour) == "string" and a.colour or nil })
		flashing = flashing or till > now()
		routed = routed or (route ~= nil and route.id == a.id)
	end
	if route and not routed then leaveRoute() end
	most, ring, kind = MARKS, 8, "place"
	draw(true)
	if flashing and canMap then flash() end
end)

---------------------------------------------------------------------------
-- The question
---------------------------------------------------------------------------

local question -- {serial, till, from, yes, no, title, text}
local menu, pockets = nil, false -- what is open and takes no focus
local watching = false

LM.network.listen("leonidamp:ui:menu", function(id) menu = id end)
LM.network.listen("leonidamp:ui:dialog", function(id) menu = id end)
LM.network.listen("leonidamp:ui:close", function(id) if id == menu then menu = nil end end)
LM.network.listen("leonidamp:client:inventory", function(m) pockets = type(m) == "table" and m.open == true end)
LM.network.listen("leonidamp_incidents:closed", function(what)
	if what == false then menu, pockets = nil, false
	elseif what == "inventory" then pockets = false
	elseif what == menu then menu = nil end
end)

local function busy()
	if menu or pockets then return true end
	if type(input.overlay_busy) == "function" and input.overlay_busy() then return true end
	if type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() then return true end
	if type(phone) == "table" and type(phone.state) == "function" then
		local ok, state, name = pcall(phone.state)
		if ok and state ~= nil and name ~= "away" then return true end
	end
	return false
end

local function panel()
	if question then
		LM.core.task("leonidamp_incidents", { title = question.title, text = question.text, seconds = math.max(0, question.till - now()) })
	end
end
local function done()
	question = nil
	LM.core.task("leonidamp_incidents", false)
end

local function pressed(name)
	local ok, hit = pcall(input.pressed, name)
	return ok and hit == true
end
local function watch()
	if watching then return end
	watching = true
	on("tick", function()
		if not question then return end
		if now() >= question.till then return done() end
		local yes = pressed(question.yes)
		if not yes and not pressed(question.no) then return end
		-- A key that was on its way when the question came isn't an answer to it.
		if now() < question.from or busy() then return end
		LM.network.send("leonidamp_incidents:answer", question.serial, yes)
		done()
	end)
end

local function keyName(v, default)
	if type(v) ~= "string" then return default end
	if type(input.has_key) == "function" then
		local ok, known = pcall(input.has_key, v)
		if not ok or not known then return default end
	end
	return v
end

local panels = 0
LM.network.listen("leonidamp_incidents:ask", function(q)
	if type(q) ~= "table" or type(q.serial) ~= "number" then
		if question then done() end
		return
	end
	question = { serial = q.serial, from = now() + 0.4, till = now() + math.clamp(number(q.seconds) or 20, 1, 120),
		yes = keyName(q.yes, "y"), no = keyName(q.no, "n"), title = tostring(q.title), text = tostring(q.text) }
	watch()
	panel()
	panels += 1
	local mine, timer = panels, nil
	-- The core lets a panel go after three seconds without a word.
	timer = set_interval(1000, function()
		if mine ~= panels or not question then return clear_timer(timer) end
		panel()
	end)
end)

LM.events.on("playerUnloaded", function()
	if question then done() end
	menu, pockets = nil, false
	list, blinking = {}, nil
	leaveRoute()
	draw(true)
end)
