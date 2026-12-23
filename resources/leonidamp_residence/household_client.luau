-- Client. The cleaner at work, and the game's own residents and street cars out of the way. Of "homes interior".
--
-- NOT CHECKED IN THE GAME: how the cleaner looks and works, whether he finds his way between the furniture (after a while he is
-- set down where he should be), and how well a home stays empty of the game's own people.

local CHANNEL = Homes.CHANNEL .. "house:"
local visits = {} -- home id -> {began (our clock), lasts, spots, model}
local exits = {} -- home id -> {x, y, z} of the garage
local residents = false

local canPlace = type(peds) == "table" and type(peds.place) == "function"
local canHide = type(peds) == "table" and type(peds.hide_area) == "function"
local canClear = type(car) == "table" and type(car.clear_street) == "function"

-- What he does, in turn. From the game's scenarios as the runtime's list has them (Kerosene, MIT licence): mop, spray a
-- counter, sweep, clean a table. All of them are sets for a man, and so is the person.
local WORK = { "2BAB131E", "36D38CE5", "5D59F505", "C1B4D5A9" }
local STAY = 20 -- seconds at one spot
local WALKS = 8 -- of them until he is set down there

local function point(at: any): boolean
	return type(at) == "table" and type(at.x) == "number" and type(at.y) == "number" and type(at.z) == "number"
end
local function position()
	local self = me()
	local at = self and player(self.id)
	return at and at.pos
end
local function away(a, b): number return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

LM.network.listen(CHANNEL .. "settings", function(on_) residents = on_ == true end)
LM.network.listen(CHANNEL .. "exit", function(id, at) if type(id) == "number" then exits[id] = if point(at) then at else nil end end)
LM.network.listen(CHANNEL .. "visit", function(id, visit)
	if type(id) ~= "number" then return end
	visits[id] = nil
	-- The panel, if it is open, hears of the beginning and the end.
	if Homes.decorating and Homes.decorating() == id then
		LM.events.thread(function()
			local house = Homes.household(id)
			if house and Homes.decorating() == id then pcall(SendNUIMessage, { interior = { house = house } }) end
		end)
	end
	if type(visit) ~= "table" or type(visit.spots) ~= "table" or type(visit.since) ~= "number" or type(visit.lasts) ~= "number" or type(visit.model) ~= "string" then return end
	local spots = {}
	for _, at in visit.spots do if point(at) then table.insert(spots, at) end end
	if #spots > 0 then visits[id] = { began = now() - visit.since, lasts = visit.lasts, spots = spots, model = visit.model } end
end)

---------------------------------------------------------------------------
-- The cleaner. One at a time in one game: the nearest.
---------------------------------------------------------------------------

local shown = "" -- what was asked for last
local set = "" -- where he was set down
LM.lifecycle.every(1000, function()
	if not canPlace then return end
	local at, best, least = position(), nil, 60
	for id, visit in visits do
		if now() - visit.began > visit.lasts + 30 or not Homes.nearby[id] then
			visits[id] = nil
		elseif at then
			local d = away(visit.spots[1], at)
			if d < least then best, least = id, d end
		end
	end
	local visit = best and visits[best]
	if not visit then
		if shown ~= "" then pcall(peds.place, {}) end
		shown, set = "", ""
		return
	end
	local passed = math.max(0, now() - visit.began)
	local n = math.floor(passed / STAY)
	local spot, first = visit.spots[n % #visit.spots + 1], visit.spots[1]
	local sign = `{best} {visit.began} {n}`
	if shown ~= sign then
		local person = { x = first.x, y = first.y, z = first.z, heading = spot.h or 0, model = visit.model, friend = true, scenario = WORK[n % #WORK + 1] }
		if spot ~= first then person.walk = { x = spot.x, y = spot.y, z = spot.z } end
		local ok, done = pcall(peds.place, { person })
		if ok and done ~= false then shown = sign end
	elseif set ~= sign and passed % STAY > WALKS and type(peds.move) == "function" then
		set = sign
		pcall(peds.move, 1, { x = spot.x, y = spot.y, z = spot.z, heading = spot.h or 0 })
	end
end)

---------------------------------------------------------------------------
-- Residents and street cars
---------------------------------------------------------------------------

local REACH = 2.8 -- metres of one circle
local EDGE = 1.4 -- so far from the outline its middle stays, so that the neighbours keep their people
local ROUND = 4 -- circles in one look
local circles = {} -- home id -> {sign, list}

-- Small circles over the inside of a home, on each of its storeys. Worked out once.
local function circlesOf(id: number, inside)
	local sign = json.encode(inside)
	if circles[id] and circles[id].sign == sign then return circles[id].list end
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, c in inside.corners do x0, y0, x1, y1 = math.min(x0, c.x), math.min(y0, c.y), math.max(x1, c.x), math.max(y1, c.y) end
	local list, storeys = {}, math.clamp(math.floor((inside.top - inside.bottom) / 3 + 0.5), 1, 4)
	local across, down = math.max(1, math.ceil((x1 - x0) / 4)), math.max(1, math.ceil((y1 - y0) / 4))
	for s = 1, storeys do
		local z = inside.bottom + (inside.top - inside.bottom) * (s - 0.5) / storeys
		for i = 1, across do
			for j = 1, down do
				local at = { x = x0 + (x1 - x0) * (i - 0.5) / across, y = y0 + (y1 - y0) * (j - 0.5) / down, z = z }
				local fits = Homes.isInside(inside, at)
				for _, d in { { EDGE, 0 }, { -EDGE, 0 }, { 0, EDGE }, { 0, -EDGE } } do
					fits = fits and Homes.isInside(inside, { x = at.x + d[1], y = at.y + d[2], z = z })
				end
				if fits and #list < 60 then table.insert(list, at) end
			end
		end
	end
	circles[id] = { sign = sign, list = list }
	return list
end

local turn, streetAt = 0, 0
LM.lifecycle.every(1000, function()
	local at = next(Homes.nearby) ~= nil and position()
	if not at then return end
	if residents and canHide then
		local all = {}
		for id, view in Homes.nearby do
			if (view.state == "owned" or view.state == "rented") and view.inside and Catalogue.away(view.inside, at) < 40 then
				for _, c in circlesOf(id, view.inside) do if away(c, at) < 45 then table.insert(all, c) end end
			end
		end
		-- A few each second, the nearest twice as often as the rest.
		table.sort(all, function(a, b) return away(a, at) < away(b, at) end)
		for i = 1, math.min(ROUND, #all) do
			local c = if i <= ROUND // 2 then all[(turn * (ROUND // 2) + i - 1) % math.min(#all, 8) + 1] else all[(turn * (ROUND // 2) + i - 1) % #all + 1]
			pcall(peds.hide_area, REACH, c)
		end
		turn += 1
	end
	if canClear and now() - streetAt > 4 then
		streetAt = now()
		for id, exit in exits do
			if not Homes.nearby[id] then exits[id] = nil elseif away(exit, at) < 60 then pcall(car.clear_street, 4, exit) end
		end
	end
end)

---------------------------------------------------------------------------
-- The tab "Cleaner" of the panel (interior_client.luau)
---------------------------------------------------------------------------

-- Waits. What the server says of the household, or nil.
function Homes.household(id: number)
	local view = LM.events.callback("house_get", id)
	return if type(view) == "table" then view else nil
end
-- Waits. The new view goes to the panel.
function Homes.householdAct(id: number, what: string, value: any)
	local view, why = LM.events.callback("house_do", id, what, value)
	pcall(SendNUIMessage, { interior = if type(view) == "table" then { house = view, note = Homes.say("house_ok"), bad = false } else { note = Homes.why(why), bad = true } })
end

local function leave()
	visits, exits, circles = {}, {}, {}
	if canPlace and shown ~= "" then pcall(peds.place, {}) end
	shown, set = "", ""
end
LM.network.listen("leonidamp:client:unload", leave)
