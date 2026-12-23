-- Both sides: the one table all files of this resource meet in, and what server and game have to agree on.

Homes = {
	CHANNEL = "leonidamp_residence:", -- in front of every net event
	-- What somebody with a key may do. The owner or tenant may do all of it, and what only they may: "own".
	RIGHTS = { "enter", "storage", "garage", "decorate" },
	KINDS = { "house", "flat", "business", "garage" }, -- "garage": one that stands alone
	PLACES = { "storage", "wardrobe", "garage", "wake" }, -- points of a home; each may be missing
	-- "closed": a draft, or taken off the market: only staff hear of it. "free": to buy, to rent, or both.
	STATES = { "closed", "free", "owned", "rented" },
	LIMITS = {
		homes = 500, doors = 8, corners = 16, -- of the inside area
		name = 40, area = 40, -- characters
		price = 1000000000, rent = 100000000,
		spaces = 20, slots = 200, weight = 100000000, -- cars in the garage; the storage, in grams
		doorstep = 10, -- metres from the outline to a door
		span = 200, -- metres between a home's main door and anything else of it
	},
	locale = nil, -- the server's choice, once it is known in the game
}

-- Whether two lines a-b and c-d of a plan cross or touch.
local function side(a, b, c): number return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) end
local function crossing(a, b, c, d): boolean
	local s1, s2, s3, s4 = side(a, b, c), side(a, b, d), side(c, d, a), side(c, d, b)
	return ((s1 > 0 and s2 < 0) or (s1 < 0 and s2 > 0)) and ((s3 > 0 and s4 < 0) or (s3 < 0 and s4 > 0))
end
-- An outline that crosses itself has no inside anyone would expect.
function Homes.isTangled(corners): boolean
	local n = #corners
	local size = 0
	for i = 1, n do
		local a, b = corners[i], corners[i % n + 1]
		size += a.x * b.y - b.x * a.y
		for j = i + 2, n do
			if not (i == 1 and j == n) and crossing(a, b, corners[j], corners[j % n + 1]) then return true end
		end
	end
	return math.abs(size) < 2 -- less than a square metre
end
-- Metres from a place to an outline, seen from above; 0 inside.
function Homes.offOutline(inside, at): number
	if Homes.isInside(inside, { x = at.x, y = at.y, z = inside.bottom }) then return 0 end
	local least, list = math.huge, inside.corners
	for i, a in list do
		local b = list[i % #list + 1]
		local dx, dy = b.x - a.x, b.y - a.y
		local long = dx * dx + dy * dy
		local t = if long > 0 then math.clamp(((at.x - a.x) * dx + (at.y - a.y) * dy) / long, 0, 1) else 0
		least = math.min(least, math.sqrt((at.x - a.x - t * dx) ^ 2 + (at.y - a.y - t * dy) ^ 2))
	end
	return least
end
-- Whether two outlines share room: walls that touch don't, nor storeys above each other.
function Homes.overlap(a, b): boolean
	if a.bottom >= b.top - 0.2 or b.bottom >= a.top - 0.2 then return false end
	for i, p in a.corners do
		local q = a.corners[i % #a.corners + 1]
		for j, r in b.corners do
			if crossing(p, q, r, b.corners[j % #b.corners + 1]) then return true end
		end
	end
	-- One within the other, or the same: by points a little inside each corner.
	for _, pair in { { a, b }, { b, a } } do
		local one, other = pair[1], pair[2]
		local x, y = 0, 0
		for _, c in one.corners do x, y = x + c.x / #one.corners, y + c.y / #one.corners end
		for _, c in one.corners do
			local at = { x = c.x + (x - c.x) * 0.05, y = c.y + (y - c.y) * 0.05, z = other.bottom }
			if Homes.isInside(one, { x = at.x, y = at.y, z = one.bottom }) and Homes.isInside(other, at) then return true end
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Texts: every file with texts adds its own
---------------------------------------------------------------------------

local texts = { en = {}, fr = {} }
function Homes.addText(language: string, words)
	local all = texts[language] or {}
	texts[language] = all
	for key, text in words do
		if all[key] ~= nil then print(`text "{key}" ({language}) is there twice`) end
		all[key] = text
	end
end
-- Homes.say("bought", {name = "..."}): the text in the server's language, {name} filled in.
Homes.say = LM.messages(function() return texts[LM.locale(Homes.locale)] or texts.en end, texts.en)
function Homes.hasText(key: string): boolean return texts.en[key] ~= nil end
-- For a page, which can't ask: every text whose key begins with `prefix`, by the rest of the key.
function Homes.texts(prefix: string)
	local list = {}
	for key in texts.en do
		if key:sub(1, #prefix) == prefix then list[key:sub(#prefix + 1)] = Homes.say(key) end
	end
	return list
end
-- The words for a reason that a function gave: "why_" and the reason.
function Homes.why(reason: any): string
	local key = "why_" .. tostring(reason)
	return Homes.say(if texts.en[key] then key else "why_other")
end

---------------------------------------------------------------------------
-- Hooks: one file tells the others. An error in one listener doesn't stop the rest.
---------------------------------------------------------------------------

local hooks = {}
function Homes.hook(name: string, fn)
	hooks[name] = hooks[name] or {}
	table.insert(hooks[name], fn)
end
function Homes.fire(name: string, ...)
	for _, fn in hooks[name] or {} do LM.events.thread(fn, ...) end
end

---------------------------------------------------------------------------
-- Geometry
---------------------------------------------------------------------------

function Homes.point(at: any)
	if type(at) ~= "table" then return nil end
	for _, k in { "x", "y", "z" } do
		local n = at[k]
		if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return nil end
	end
	return at
end

-- inside = {corners = {{x, y}, ...}, bottom = z, top = z}: whether `at` is in it.
function Homes.isInside(inside: any, at: any): boolean
	if type(inside) ~= "table" or not at or at.z < inside.bottom or at.z > inside.top then return false end
	local list, within = inside.corners, false
	local before = list[#list]
	for _, c in list do
		if (c.y > at.y) ~= (before.y > at.y) and at.x < (before.x - c.x) * (at.y - c.y) / (before.y - c.y) + c.x then within = not within end
		before = c
	end
	return within
end
