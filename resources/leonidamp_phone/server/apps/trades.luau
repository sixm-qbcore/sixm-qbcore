-- Trades: what work with one's hands brings today. All of it is said by the resources that own it, and only shown here:
-- leonidamp_fishing (prices), leonidamp_farm (the round one is in), leonidamp_greenhouse (one's own plants), and the places
-- of the map. Who doesn't run isn't there.

local BY = { "fishing", "farm", "delivery", "greenhouse" }
-- Kinds of place, whose they are, and how many of them are worth a line.
local SELL = { { "fish_market", "fishing", 3 }, { "glow_collector", "greenhouse", 2 } }
local WORK = { { "fishing", "fishing", 3 }, { "delivery", "delivery", 2 }, { "farm", "farm", 6 } }
local AROUND, PLANTS = 1000, 12 -- metres, and lines: how far one's own plants are looked for

local function runs(name: string): boolean return Phone.running("leonidamp_" .. name) end
-- A table that an export of a partner gives, or nil.
local function tell(name: string, what: string, ...)
	if not runs(name) then return nil end
	local ok, value = pcall(call, "leonidamp_" .. name, what, ...)
	return if ok and type(value) == "table" then value else nil
end
local function any()
	local by = {}
	for _, name in BY do by[name] = runs(name) or nil end
	return if next(by) then by else nil
end

-- The nearest of each kind that are open to them.
local function nearest(p, at, kinds)
	local list = {}
	for _, kind in kinds do
		if not runs(kind[2]) then continue end
		local some = {}
		for _, spot in LM.registry.getPlaces(kind[1]) or {} do
			local rule = spot.data or {}
			if rule.gang and rule.gang ~= p.gang.name or rule.job and rule.job ~= p.job.name then continue end
			table.insert(some, { id = spot.id, kind = kind[1], name = spot.label or spot.name, x = spot.x, y = spot.y, z = spot.z, away = math.floor(LM.sdk.distance(at, spot)) })
		end
		table.sort(some, function(a, b) return a.away < b.away end)
		table.move(some, 1, math.min(kind[3], #some), #list + 1, list)
	end
	table.sort(list, function(a, b) return a.away < b.away end)
	return list
end

-- Only one's own: where those of others stand is nobody's business.
local function plants(p, at)
	local list = {}
	for _, id in tell("greenhouse", "objects", { x = at.x, y = at.y, z = at.z }, AROUND) or {} do
		local t = tell("greenhouse", "object", id)
		if not t or t.owner ~= p.citizenid then continue end
		local one = { id = t.id, kind = t.kind, x = t.x, y = t.y, z = t.z, away = math.floor(LM.sdk.distance(at, t)) }
		if t.kind == "plant" then
			one.quality, one.state = t.quality, if t.withered then "withered" elseif t.ripe then "ripe" else "grows"
			one.at = if one.state == "grows" and t.left then os.time() + t.left else nil
		else
			one.state, one.at = if t.ready then "ready" elseif t.batch then "works" else "idle", t.batch and not t.ready and t.batch.ready or nil
		end
		table.insert(list, one)
		if #list >= PLANTS then break end
	end
	return list
end

Phone.app("trades", {
	limit = { look = 0.7 },
	state = function() return any() end,
	ask = {
		look = function(p)
			local by = any()
			if not by then return nil, "missing" end
			local at = p:position()
			local fish, round = tell("fishing", "prices"), tell("farm", "round", p.citizenid)
			for _, one in fish and fish.list or {} do one.have = p:itemCount(one.name) or 0 end
			if round then
				round = { label = round.label, name = round.name, step = round.step, steps = round.steps, crew = round.crew, lead = round.leader == p.citizenid, test = round.test or nil,
					earned = round.earned, total = round.total, left = round.left, ends = round.seconds and os.time() + round.seconds or nil }
			end
			return { by = by, fish = fish, round = round, sell = if at then nearest(p, at, SELL) else {}, work = if at then nearest(p, at, WORK) else {}, plants = if at then plants(p, at) else {} }
		end,
	},
})
