-- The prompt and the marks of what the server says is near. The server decides whether the key does anything.
local CHANNEL = "leonidamp_greenhouse:"
local MARKS = 12 -- a resource has 32, and the game shows 16 at once
local near, reach, marks, shown = {}, 2, {}, false

local function number(n) return type(n) == "number" and n == n and math.abs(n) < 1e6 end

local function position()
	local self = me()
	local at = self and player(self.id)
	return at and at.pos
end

local function away(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

local canMark = type(marker) == "table" and type(marker.set) == "function" and type(marker.clear) == "function"
local function draw()
	if not canMark then return end
	local keep, at = {}, position()
	if at then
		local list = {}
		for _, t in near do if t.colour then table.insert(list, t) end end
		table.sort(list, function(a, b) return away(a, at) < away(b, at) end)
		for i = 1, math.min(#list, MARKS) do
			local t = list[i]
			if pcall(marker.set, t.id, { x = t.x, y = t.y, z = t.z, colour = t.colour, scale = 0.5 }) then keep[t.id] = true end
		end
	end
	for id in marks do
		if not keep[id] then pcall(marker.clear, id) end
	end
	marks = keep
end

LM.network.listen(CHANNEL .. "near", function(list, metres)
	near = {}
	if type(list) == "table" then
		for _, t in list do
			if type(t) == "table" and number(t.id) and number(t.x) and number(t.y) and number(t.z) and type(t.text) == "string" then
				table.insert(near, { id = t.id, x = t.x, y = t.y, z = t.z, text = t.text, colour = if type(t.colour) == "string" then t.colour else nil })
			end
		end
	end
	if number(metres) then reach = metres end
	draw()
end)

LM.lifecycle.every(150, function()
	if #near == 0 and not shown then return end
	local at, best, least = position(), nil, reach
	for _, t in if at then near else {} do
		local d = away(t, at)
		if d <= least then best, least = t, d end
	end
	if not best then
		if shown then LM.core.prompt(resource, false) end
		shown = false
		return
	end
	shown = true
	if LM.core.prompt(resource, best.text) == true then LM.network.send(CHANNEL .. "use", best.id) end
end)
LM.lifecycle.every(2000, function() if #near > MARKS then draw() end end)

LM.network.listen("leonidamp:client:unload", function()
	near = {}
	draw()
end)
