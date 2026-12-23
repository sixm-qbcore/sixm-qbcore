-- Hits and bleeding. One source for a hit: the platform's "impact", which one player's game sends for another.
-- It names the bone when the shooter's game knows it. It is asked before the hit goes on, so another script or a vest may
-- still stop it: the wound waits until the health of who was hit has really gone down, and is as big as that.
-- Falls, and hits by the game's own people, never reach the server: they leave no wound.
--
-- Hits as the source of wounds, and bleeding by chance, are adapted from Phantom Inventory by BlckPhantom (Zach Insco),
-- commit 7d209381, MIT: see LICENSE-phantom.txt.

local QUIET = 0.7 -- seconds after the last hit, and their ping, until the health is read
local LONGEST = 3 -- seconds a moment lasts, however long somebody goes on shooting
local MOST = 60 -- hits kept of one moment: more of them only say the same

local open = {} -- player number -> the moment that is under way

local function finish(source: number, m)
	open[source] = nil
	local b = Body.of(LM.player(source))
	if not b or b ~= m.body or not Body.up(b.who) then
		return
	end
	local _, after, most = Body.health(source)
	if not after or after <= 0 then
		return -- down, or about to be: the core has the word now
	end
	local lost = (m.before - after) / most * 100
	Body.wound(b, Rules.share(m.parts, m.claimed, lost), m.bleeds)
end

local function wait_for(source: number, m)
	local entity = player(source)
	local ping = math.clamp(tonumber(entity and entity.ping) or 0, 0, 800) / 1000
	set_timeout((QUIET + ping) * 1000, function()
		if open[source] ~= m then
			return
		end
		if now() - m.last < QUIET - 0.05 and now() - m.first < LONGEST then
			return wait_for(source, m)
		end
		finish(source, m)
	end)
end

if Config.enabled then
	-- The platform waits for this answer: nothing here but a note.
	LM.lifecycle.listen("impact", function(_, hit)
		local target = type(hit) == "table" and type(hit.target) == "table" and hit.target.player
		if not target or hit.kind == "push" or type(hit.damage) ~= "number" or hit.damage <= 0 then
			return nil
		end
		local b = Body.of(LM.player(target))
		if not b or b.who.metadata.isDead then
			return nil
		end
		local m = open[target]
		if not m then
			local _, before, most = Body.health(target)
			if not before or before <= 0 then
				return nil
			end
			m = { body = b, before = before, most = most, parts = {}, bleeds = {}, claimed = 0, count = 0, first = now() }
			open[target] = m
			wait_for(target, m)
		end
		m.last = now()
		m.count += 1
		if m.count > MOST then
			return nil
		end
		-- In percent. No single claim counts for more than a whole life.
		local claim = math.min(100, hit.damage / m.most * 100)
		local part = Rules.partOf(hit.bone)
		m.parts[part] = (m.parts[part] or 0) + claim
		m.claimed += claim
		if math.random() < (Config.bleeding.chance[hit.kind] or 0) then
			m.bleeds[part] = true
		end
		return nil
	end)
end

-- Healed or gone in the middle: what came before doesn't count any more.
local function forget(source: number)
	open[source] = nil
end
LM.lifecycle.listen("leonidamp:playerHealed", forget)
LM.events.on("playerRevived", function(p) forget(p.source) end)
LM.events.on("playerDown", function(p) forget(p.source) end)
LM.events.on("playerUnloaded", function(_, _, source) forget(source) end)

-- Bleeding and healing by itself ---------------------------------------------

local seconds = math.clamp(Config.bleeding.every, 5, 300)
local floor = if Config.bleeding.deadly then 0 else math.clamp(math.floor(Config.bleeding.floor), 1, 99)
local told_old = false

local function call_medics(b, share: number)
	local alert = Config.alert
	if not alert.enabled or share > alert.below or now() < (b.called or 0) then
		return
	end
	b.called = now() + alert.pause
	local p = b.who
	p:notify(Body.say("weak"), "error")
	local entity = player(p.source)
	local at = entity and entity.zone == 0 and entity.pos
	if at then
		pcall(call, "leonidamp_incidents", "alert", { title = Body.say("alertTitle"), text = Body.say("alertText", { name = p.fullname }),
			kind = "medical", x = at.x, y = at.y, z = at.z, radius = 0, except = p.source, from = { name = p.fullname, id = p.source } })
	end
end

local function bleed(b, loss: number)
	local source = b.who.source
	local share = Body.health(source)
	if not share or share <= 0 then
		return
	end
	call_medics(b, share)
	if share <= floor then
		return
	end
	-- The core takes it, and keeps the floor in their own game too, where the health is known to the point.
	LM.sdk.call("body.hurt", source, math.max(1, math.floor(loss + 0.5)), floor, function(_, why)
		if why == "unknown_method" and not told_old then
			told_old = true
			print("bleeding takes no health: this leonidamp_core is older than leonidamp_bodycare")
		end
	end)
end

local round = 0
local function beat()
	round += seconds
	local save = round >= 60
	if save then
		round = 0
	end
	for _, b in Body.all() do
		if not next(b.wounds) then
			if b.dirty and save then Body.save(b) end
			continue
		end
		if not Body.up(b.who) then
			continue -- down: nothing gets worse, nothing gets better
		end
		local bled = Rules.bleeds(b.wounds)
		local loss, changed = Rules.age(b.wounds, seconds)
		if loss > 0 then
			bleed(b, loss)
		end
		if changed then
			if bled and not Rules.bleeds(b.wounds) then
				b.who:notify(Body.say("stops"), "success")
			end
			Body.changed(b)
		elseif save then
			Body.save(b)
		end
	end
end
if Config.enabled then
	LM.lifecycle.every(seconds * 1000, beat)
end
