-- What can be decided without a player or a network: tested by itself.
Rules = {}

-- What one spot gives, drawn once: {money, items = {{name, count}}}. `random(low, high)` as math.random.
function Rules.draw(step, random)
	local loot = { money = 0, items = {} }
	if step.takings then loot.money = random(step.takings[1], step.takings[2]) end
	for _, item in step.goods or {} do
		local count = random(item.count[1], item.count[2])
		if count > 0 then table.insert(loot.items, { name = item.name, count = count }) end
	end
	return loot
end
function Rules.empty(loot) return loot.money <= 0 and #loot.items == 0 end

local BARE = tonumber("5595784f", 16)
-- One of `weapons` ({item, weapon, hash}) that is in their pockets, that the core put in their hand, and that their
-- game doesn't deny.
-- `claimed` is only what their game says: enough to refuse, never enough alone. nil: it said nothing.
function Rules.armed(weapons, items, drawn, claimed)
	local hand = type(claimed) == "string" and tonumber(claimed, 16) or nil
	if hand == BARE then return false end
	for _, gun in weapons do
		if (items[gun.item] or 0) > 0 and type(drawn) == "table" and drawn[gun.weapon] == true
			and (hand == nil or hand == 0 or hand == tonumber(gun.hash, 16)) then
			return true
		end
	end
	return false
end

local function step(kind, what)
	for _, s in kind.stages do
		if s.what == what then return s end
	end
	return nil
end
Rules.step = step

-- The spots of a place: those staff put down for it, or every step at the place itself.
function Rules.spots(kind, place, field, points)
	local spots = {}
	for _, point in points do
		if point.data[field] ~= nil and tostring(point.data[field]) == place.name and step(kind, point.data.stage) and #spots < 16 then
			table.insert(spots, { what = point.data.stage, x = point.x, y = point.y, z = point.z })
		end
	end
	if #spots == 0 then
		for _, s in kind.stages do
			table.insert(spots, { what = s.what, x = place.x, y = place.y, z = place.z })
		end
	end
	return spots
end

-- A stage that some spot waits for and no spot does: staff forgot a point. Its name, or nil.
function Rules.missing(kind, spots)
	local has = {}
	for _, spot in spots do has[spot.what] = true end
	for _, spot in spots do
		local after = step(kind, spot.what).follows
		if after and not has[after] then return after end
	end
	return nil
end

-- Whether a place is for this player, as the core decides it for its own key.
function Rules.allowed(place, p)
	local data = place.data or {}
	return (not data.job or (p.job ~= nil and p.job.name == data.job))
		and (not data.gang or (p.gang ~= nil and p.gang.name == data.gang))
end

-- Seconds a place still rests. Never more than its whole rest: a clock that was set back would lock it for ever.
function Rules.rest(till, at, most) return math.clamp(till - at, 0, most) end

-- Why a spot can't be worked yet: "notYet" and what comes first, or "wait" and the seconds.
function Rules.blocked(kind, spots, spot, at)
	local after = step(kind, spot.what).follows
	if not after then return nil end
	local opens
	for _, other in spots do
		if other.what ~= after then continue end
		if not other.done then continue end
		if not other.opens or at >= other.opens then
			return nil -- one that is open is enough
		else
			opens = math.min(opens or math.huge, other.opens)
		end
	end
	if opens then return "wait", math.ceil(opens - at) end
	return "notYet", after -- not done, or nowhere to be done
end
