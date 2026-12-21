-- The server owns each pile. The client only chooses which nearby prompt to show.
local REACH = 1.8
local piles = {}
local timer

local function take(id)
	net.emit("leonidamp:drop:take", id)
end

local function refresh()
	local self = LeonidaMP.player and me()
	local p = self and player(self.id)
	local nearest, distance = nil, REACH
	if p and p.pos then
		for _, pile in piles do
			local d = LeonidaMP.distance(p.pos, pile)
			if d <= distance then
				nearest, distance = pile, d
			end
		end
	end
	Places.spot("ground", nearest, take)
end

local function clear()
	if timer then
		clear_timer(timer)
		timer = nil
	end
	table.clear(piles)
	Places.spot("ground", nil, take)
end

net.on("leonidamp:client:drops", function(list)
	if not LeonidaMP.player or type(list) ~= "table" then return clear() end
	table.clear(piles)
	for _, pile in list do
		if type(pile) == "table" and type(pile.id) == "number" and LeonidaMP.int(pile.id, 1)
			and type(pile.x) == "number" and type(pile.y) == "number" and type(pile.z) == "number"
			and type(pile.prompt) == "string" and pile.prompt ~= "" then
			table.insert(piles, {
				id = pile.id, x = pile.x, y = pile.y, z = pile.z, radius = REACH, prompt = Page.short(pile.prompt),
			})
		end
	end
	if #piles == 0 then return clear() end
	-- A key pressed before the next timer must not pick a pile that just disappeared.
	refresh()
	if not timer then timer = set_interval(250, refresh) end
end)

net.on("leonidamp:client:unload", clear)
net.on("leonidamp:client:again", clear)
