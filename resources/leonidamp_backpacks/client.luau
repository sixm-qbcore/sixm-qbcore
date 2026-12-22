-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- The prompt for a bag on the ground or one that could be taken from somebody, and the gestures the server asks for.
-- The server decides what is offered and checks everything again: this only says that the key was pressed.

local KEY = "leonidamp_backpacks"
local REACH = 1.8
local bags = {} -- those on the ground near by: {n, x, y, z, text}
local offer = nil -- the words for taking somebody's bag
local shown = false

local function nearest()
	local self = me()
	local p = self and player(self.id)
	local best, least = nil, REACH
	if p and p.pos then
		for _, bag in bags do
			local x, y, z = bag.x - p.pos.x, bag.y - p.pos.y, bag.z - p.pos.z
			local d = math.sqrt(x * x + y * y + z * z)
			if d <= least then
				best, least = bag, d
			end
		end
	end
	return best
end

LM.network.listen(KEY .. ":around", function(list)
	bags = {}
	for _, bag in if type(list) == "table" then list else {} do
		if type(bag) == "table" and type(bag.n) == "number" and type(bag.x) == "number" and type(bag.y) == "number"
			and type(bag.z) == "number" and type(bag.text) == "string" then
			table.insert(bags, bag)
		end
	end
end)
LM.network.listen(KEY .. ":offer", function(text)
	offer = if type(text) == "string" and text ~= "" then text else nil
end)

LM.lifecycle.every(150, function()
	if #bags == 0 and not offer then
		if shown then
			shown = false
			LM.core.prompt(KEY, false)
		end
		return
	end
	local bag = nearest()
	local text = if bag then bag.text else offer
	if not text then
		if shown then
			shown = false
			LM.core.prompt(KEY, false)
		end
		return
	end
	shown = true
	if LM.core.prompt(KEY, text) == true then
		LM.network.send(KEY .. ":press", if bag then bag.n else 0)
	end
end)

LM.network.listen(KEY .. ":act", function(dict, clip, ms)
	if type(anim) == "table" and type(anim.play) == "function" and type(dict) == "string" and type(clip) == "string" then
		pcall(anim.play, dict, clip, { mode = "once", duration = tonumber(ms), cancel_on_move = true })
	end
end)
LM.network.listen(KEY .. ":shut", function()
	LM.network.send("leonidamp:inv:close")
end)
LM.lifecycle.listen("resource_started", function()
	LM.network.send(KEY .. ":hello")
end)
