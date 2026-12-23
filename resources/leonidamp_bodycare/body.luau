-- Whose body is how: kept with the character (its "wounds"), shown to the player, told to other scripts.
-- The core owns health, being down and getting up. This only asks it to take or give health, and listens.

Body = {}
Body.EVENT = "leonidamp_bodycare:"
local META = "wounds"
Body.META = META

local function dictionary()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end
Body.say = LM.messages(dictionary, Config.text.en)
Body.words = dictionary

local bodies = {} -- citizen id -> {who, wounds, stored: something of it may be saved, dirty: save again, called}
local listeners = {}

function Body.onChange(fn)
	table.insert(listeners, fn)
end

function Body.of(p)
	return p and p.source and bodies[p.citizenid] or nil
end

function Body.all()
	return bodies
end

-- Someone in the world and on their feet.
function Body.up(p): boolean
	return p ~= nil and p.source ~= nil and LM.player(p.source) == p and not p.metadata.isDead
end

-- Percent of full health, as their game last said it, and the numbers behind it. Nil from a game that doesn't say.
function Body.health(source: number): (number?, number?, number?)
	local entity = player(source)
	local now_, most = entity and entity.health, entity and entity.max_health
	if type(now_) ~= "number" or type(most) ~= "number" or most <= 0 then
		return nil
	end
	return math.clamp(now_ / most * 100, 0, 100), now_, most
end

-- What their own game needs: which controls a wound takes.
local function effects(b)
	local out = {}
	if not Config.enabled then
		return out
	end
	for _, part in { "left_leg", "right_leg" } do
		local wound = b.wounds[part]
		if wound and Rules.level(wound) == "heavy" then
			if Config.effects.jump then out.jump = true end
			if Config.effects.sprint then out.sprint = true end
		end
	end
	return out
end

function Body.send(b)
	if b.who.source then
		LM.network.send(b.who.source, Body.EVENT .. "state", effects(b))
	end
end

function Body.save(b)
	b.dirty = false
	-- `false` for nobody's wounds: short, and the core only writes what is different.
	local value = if next(b.wounds) then b.wounds else false
	if not value and not b.stored then
		return
	end
	b.stored = value ~= false
	b.who:setMeta(META, value, function(ok, why)
		if not ok and why ~= "not_found" then
			b.dirty, b.stored = true, true -- again at the next round
		end
	end)
end

function Body.changed(b)
	Body.save(b)
	Body.send(b)
	local source = b.who.source
	if source then
		emit("leonidamp:bodycare:changed", source, Rules.describe(b.wounds))
	end
	for _, fn in listeners do
		fn(b)
	end
end

function Body.clear(p): boolean
	local b = Body.of(p)
	if not b or not next(b.wounds) then
		return false
	end
	table.clear(b.wounds)
	Body.changed(b)
	return true
end

-- `amount`: percent of full health. Tells them once, when it is new or worse.
function Body.wound(b, hits, bleeds)
	local any = false
	for part, amount in hits do
		local new, started = Rules.hurt(b.wounds, part, amount, bleeds[part])
		if new then
			any = true
			local name = Body.say(part)
			if started then
				b.who:notify(Body.say("starts", { part = name, command = Config.command }), "warning")
			elseif new ~= "same" then
				b.who:notify(Body.say("wounded", { part = name, level = Body.say(Rules.level(b.wounds[part])) }), "info")
			end
			if new ~= "same" and part:find("leg", 1, true) and effects(b).jump then
				b.who:notify(Body.say("limp"), "info")
			end
		end
	end
	if any then
		Body.changed(b)
	end
	return any
end

LM.events.on("playerLoaded", function(p)
	local b = { who = p, wounds = Rules.clean(p.metadata[META]), stored = p.metadata[META] ~= nil and p.metadata[META] ~= false, dirty = false }
	bodies[p.citizenid] = b
	if not Config.enabled and b.stored then
		table.clear(b.wounds) -- switched off: nothing stays that nobody can treat
		Body.save(b)
	end
	Body.send(b)
end)

LM.events.on("playerUnloaded", function(p)
	bodies[p.citizenid] = nil
end)

-- Full health, from anybody: a medic, a kit, a hospital, the staff.
LM.lifecycle.listen("leonidamp:playerHealed", function(source)
	Body.clear(LM.player(source))
end)
LM.events.on("playerRevived", function(p)
	Body.clear(p)
end)
-- Without the core's own dying (Config.death.enabled = false) the game brings them back whole.
LM.lifecycle.listen("player_respawned", function(who)
	local p = LM.player(who.id)
	if p and not p.metadata.isDead then
		Body.clear(p)
	end
end)

LM.network.limit(Body.EVENT .. "ready", 4, 10000)
LM.network.listen(Body.EVENT .. "ready", function(source)
	local b = Body.of(LM.player(source))
	if b then
		Body.send(b)
	end
end)

-- For other scripts --------------------------------------------------------

provide("wounds", function(source)
	local b = Body.of(LM.player(source))
	return b and Rules.describe(b.wounds)
end)

-- hurt(source, part, amount, bleeding?): a wound without a hit, such as a trap's. `amount`: percent of full health.
-- It takes no health by itself. True, or nil and why.
provide("hurt", function(source, part, amount, bleeding)
	local p = LM.player(source)
	local b = Body.of(p)
	if not Config.enabled then
		return nil, "off"
	elseif not b then
		return nil, "offline"
	elseif not Rules.isPart(part) then
		return nil, "bad_part"
	elseif type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount > 100 then
		return nil, "invalid_amount"
	elseif not Body.up(p) then
		return nil, "is_down"
	end
	return Body.wound(b, { [part] = amount }, { [part] = bleeding == true })
end)

-- treat(source, part?, by?): takes care of one part, or of everything. For scripts that have been paid already:
-- it asks for no item and gives no health. `by`: who did it, told to them.
provide("treat", function(source, part, by)
	local b = Body.of(LM.player(source))
	if not b then
		return nil, "offline"
	elseif part ~= nil and not Rules.isPart(part) then
		return nil, "bad_part"
	elseif not next(b.wounds) or (part ~= nil and not b.wounds[part]) then
		return nil, "nothing"
	end
	if part then
		b.wounds[part] = nil
	else
		table.clear(b.wounds)
	end
	Body.changed(b)
	local helper = by ~= nil and LM.player(by)
	local text = if part then Body.say("dressed", { part = Body.say(part) }) else Body.say("cured")
	b.who:notify(text, "success")
	if helper and helper ~= b.who then
		helper:notify(text, "success")
	end
	return true
end)
