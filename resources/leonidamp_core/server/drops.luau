-- What lies on the ground: things somebody has dropped, for whoever comes by. A pile is an inventory like a stash, with
-- a spot instead of a name, so what goes in and out of it follows the same rules. It is kept in memory only: after a
-- while, or a restart, it is gone.

local Drops = {}
Core.drops = Drops

local REACH = 2.5 -- metres from a pile to take from it; the position is a moment old
local JOIN = 1.5 -- dropped this close to a pile: onto it
local SEEN = 10 -- metres: further piles are nobody's business, and no game is told of them
local MOST_SEEN, MOST = 8, 300 -- piles one game is told of, and on the whole server

local piles = {} -- number -> {id, x, y, z, zone, inv, by, at}
local last = 0

local function settings()
	return Config.inventory.drop or {}
end

function Drops.enabled(): boolean
	return settings().enabled ~= false
end

local function nearest(pos, zone, reach: number)
	local best, least = nil, reach
	for _, pile in piles do
		local d = pile.zone == zone and LeonidaMP.distance(pile, pos)
		if d and d <= least then
			best, least = pile, d
		end
	end
	return best
end

-- What the key does there: "Pick up: Water ×2".
local function prompt_of(pile): string
	local kinds, one = 0, nil
	for _, item in pile.inv.items do
		kinds += 1
		one = item
	end
	if kinds ~= 1 then
		return L("drop.look", { count = kinds })
	end
	local def = Core.shared.items[one.name]
	local text = (def and def.label or one.name) .. (one.count > 1 and ` ×{one.count}` or "")
	return L("drop.take", { what = text })
end

-- The resource leonidamp_ground puts an object there for each pile. Without it there is the prompt alone.
local shown = ""
local function show(again: boolean?)
	local list, key = {}, {}
	for _, pile in piles do
		if not pile.zone or pile.zone == 0 then -- an object is there for everyone, whatever world they are in
			local kinds, one = 0, nil
			for _, item in pile.inv.items do
				kinds += 1
				one = item.name
			end
			local item = kinds == 1 and one or nil
			table.insert(list, { id = pile.id, x = pile.x, y = pile.y, z = pile.z, item = item })
			table.insert(key, `{pile.id}{item or ""}`)
		end
	end
	table.sort(key)
	local now_ = table.concat(key, "|")
	if (now_ ~= shown or again) and type(call) == "function" then
		local ok, accepted = pcall(call, "leonidamp_ground", "show", list)
		if ok and accepted then shown = now_ end
	end
end
if type(provide) == "function" then provide("dropsAgain", function()
	show(true)
	return true
end) end
set_timeout(1000, function()
	show(true) -- this resource was started again: what lay there before is gone
end)

local soon = false
local function tell_soon()
	if not soon then
		soon = true
		set_timeout(100, function()
			soon = false
			show()
			Drops.tell()
		end)
	end
end

local function remove(pile)
	piles[pile.id] = nil
	Core.inventory.gone(pile.inv)
	tell_soon()
end

-- Each player's game gets the piles around them, and only when those change.
function Drops.tell()
	for source, s in Core.sessions do
		local p = s.character and player(source)
		if p and p.pos then
			local near = {}
			for _, pile in piles do
				local d = pile.zone == p.zone and math.abs(pile.x - p.pos.x) <= SEEN and math.abs(pile.y - p.pos.y) <= SEEN and LeonidaMP.distance(pile, p.pos)
				if d and d <= SEEN then
					table.insert(near, { pile = pile, d = d })
				end
			end
			table.sort(near, function(a, b)
				return a.d < b.d or (a.d == b.d and a.pile.id < b.pile.id)
			end)
			local list, key = {}, {}
			for i = 1, math.min(#near, MOST_SEEN) do
				local pile = near[i].pile
				local prompt = prompt_of(pile)
				list[i] = { id = pile.id, x = pile.x, y = pile.y, z = pile.z, prompt = prompt }
				key[i] = pile.id .. prompt
			end
			table.sort(key)
			local now_ = table.concat(key, "|")
			local before = s.piles
			-- A character that has just come has seen nothing yet.
			if not before or before.character ~= s.character or before.key ~= now_ then
				if before or now_ ~= "" then
					net.emit(source, "leonidamp:client:drops", list)
				end
				s.piles = { character = s.character, key = now_ }
			end
		end
	end
end

-- Once a second.
function Drops.look(at: number?)
	if not next(piles) then return end
	local t = at or now()
	local life = math.max(1, tonumber(settings().minutes) or 15) * 60
	for _, pile in piles do
		if t - pile.at > life and next(pile.inv.viewers) == nil then
			remove(pile)
		end
	end
	Drops.tell()
end

-- The pile somebody can reach from where they stand, for the ground side of their screen.
function Drops.near(source: number)
	local p = player(source)
	local pile = p and p.pos and type(p.car) ~= "table" and nearest(p.pos, p.zone, REACH)
	return pile or nil, pile and { at = { x = pile.x, y = pile.y, z = pile.z }, zone = pile.zone, reach = REACH + 1 } or nil
end

-- Part or all of a slot of their pockets, or of the bag they wear (`from`), to the ground where they stand.
function Drops.put(source: number, c, slot: any, count: any, from)
	from = from or c.inventory
	local p = player(source)
	if not Drops.enabled() then
		return nil -- their screen doesn't offer it
	elseif not p or not p.pos then
		return nil, "offline"
	elseif type(p.car) == "table" then
		return nil, "not_in_car"
	elseif Core.places.at(p.pos) then
		return nil, "place_here"
	end
	local pile = nearest(p.pos, p.zone, JOIN)
	if pile then
		local ok, why = Core.inventory.give(from, slot, pile.inv, count)
		if ok then
			pile.at = now()
			Core.inventory.tend(source)
		end
		return ok, why
	end
	local all, mine = 0, 0
	for _, other in piles do
		all += 1
		mine += other.by == c.citizenid and 1 or 0
	end
	if all >= MOST or mine >= math.max(1, tonumber(settings().perPlayer) or 8) then
		return nil, "too_many_drops"
	end
	last += 1
	local id = last
	pile = { id = id, x = p.pos.x, y = p.pos.y, z = p.pos.z, zone = p.zone, by = c.citizenid, at = now() }
	local inv = Core.inventory.ground(id, function()
		if not piles[id] then return end
		if not next(pile.inv.items) then
			remove(pile)
		else
			tell_soon()
		end
	end)
	pile.inv = inv
	local ok, why = Core.inventory.give(from, slot, inv, count)
	if not ok then
		Core.inventory.gone(inv)
		return nil, why
	end
	piles[id] = pile
	tell_soon()
	Core.inventory.tend(source)
	return true
end

-- The key was pressed at a pile: the only thing on it goes straight into their pockets, else they look through it.
if type(net.limit) == "function" then net.limit("leonidamp:drop:take", 5, 1000) end
net.on("leonidamp:drop:take", function(source, id)
	local s, c = Core.inventory.hands(source)
	local pile = type(id) == "number" and piles[id]
	if not s or not pile or not Drops.enabled() or not LeonidaMP.cooldown(source, "pickup", 0.4) then
		return
	end
	local p = player(source)
	if not p or not p.pos or p.zone ~= pile.zone or LeonidaMP.distance(p.pos, pile) > REACH then
		return Core.tell(source, "error.too_far", nil, "error")
	elseif type(p.car) == "table" then
		return Core.tell(source, "error.not_in_car", nil, "error")
	end
	local slot = next(pile.inv.items)
	if slot and next(pile.inv.items, slot) == nil then
		local ok, why = Core.inventory.give(pile.inv, slot, c.inventory)
		if ok then
			return
		end
		Core.tell(source, "error." .. why, nil, "error")
	end
	Core.inventory.open(source, pile.inv, false, { at = { x = pile.x, y = pile.y, z = pile.z }, zone = pile.zone, reach = REACH + 1 })
end)
