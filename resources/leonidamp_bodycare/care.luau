-- Treatment: a bandage for one part, a kit for everything, by oneself or by somebody close. The item is taken at the end
-- of the bar and only then does anything get better, so stopping costs nothing and nothing is healed for free.

Care = {}

local working = {} -- citizen id of who treats -> true
local cared = {} -- citizen id of who is treated -> true
local say = Body.say

function Care.skilled(p): boolean
	return p.job.type == Config.care.medic.type and p.job.onDuty == true
		and select(2, pcall(call, "leonidamp_jobs", "barred", p.source)) ~= true
end

function Care.item(kind: string): string
	return Config.care[kind].item
end

local function item_label(kind: string): string
	local item = LM.sdk.shared.items[Care.item(kind)]
	return item and item.label or say(kind)
end

function Care.close(p, other): boolean
	if p == other then
		return true
	end
	local a, b = p.source and player(p.source), other.source and player(other.source)
	return a ~= nil and b ~= nil and a.zone == b.zone and a.pos ~= nil and b.pos ~= nil
		and LM.sdk.distance(a.pos, b.pos) <= Config.care.reach
end

local function place(p)
	local entity = p.source and player(p.source)
	return entity and entity.pos
end

-- Why it can't be, as a key of the texts, or nil. `part`: nil with a kit.
local function refusal(p, other, kind: string, part: string?): string?
	local b = Body.of(other)
	if not Config.enabled then
		return "off"
	elseif not Body.up(p) or p.metadata.cuffed then
		return "unable"
	elseif not b or not other.source then
		return "tooFar"
	elseif not Care.close(p, other) then
		return "tooFar"
	elseif other.metadata.isDead then
		return "isDown"
	elseif not next(b.wounds) or (part and not b.wounds[part]) then
		return "nothing"
	elseif not p:hasItem(Care.item(kind)) then
		return "noItem"
	end
	return nil
end

local function refuse(p, why: string, other, kind: string)
	p:notify(say(why, { name = other.fullname, item = item_label(kind) }), if why == "stopped" then "warning" else "error")
	return false
end

local function points(b): number
	local n = 0
	for _, wound in b.wounds do
		n += wound.points
	end
	return n
end

local function give_back(p, kind: string)
	local ok, why = p:addItem(Care.item(kind), 1)
	if not ok then
		print(`owed: 1 {Care.item(kind)} to {p.citizenid}: {tostring(why)}`)
	end
end

-- Taking the item. The core takes it and writes a mark of ours into the character in one step. Without an answer (it was
-- slow, or something failed) nobody knows whether it did: the mark tells, now or later.
-- For one's own body the wounds as they are afterwards go along in that step, so that a server that is killed never keeps
-- the one without the other. Somebody else is another character with a step of its own.
local MARK = "bodycare"
local PATIENCE = 30 -- seconds, after the ten the core has to answer
local owed = {} -- citizen id -> mark -> {kind, after}: what was taken, if that mark ever comes up without a treatment
local serial = 0

-- `after`: what is kept of their own wounds with it, or nil. "paid"; or nil and why: a reason of the core, or "unsure".
local function pay(p, kind: string, after: any)
	serial += 1
	local mark = `{os.time()}-{serial}`
	local ok, why = p:exchange({ take = { { name = Care.item(kind), count = 1 } }, meta = { [MARK] = mark, [Body.META] = after } }, "treatment")
	if ok then
		return "paid"
	elseif why ~= "timeout" and why ~= "failed" then
		return nil, why
	end
	local till = now() + PATIENCE
	while p.source and now() < till do
		if p.metadata[MARK] == mark then
			return "paid"
		end
		LM.events.wait(250)
	end
	if p.metadata[MARK] == mark then
		return "paid"
	end
	local mine = owed[p.citizenid] or {}
	mine[mark] = { kind = kind, after = after }
	owed[p.citizenid] = mine
	return nil, "unsure"
end

-- It was taken after all, when nobody waited for it any more.
local function settle(p, loaded: boolean?)
	local mine = owed[p.citizenid]
	local late = mine and mine[p.metadata[MARK]]
	if late then
		mine[p.metadata[MARK]] = nil
		if not next(mine) then
			owed[p.citizenid] = nil
		end
		if loaded and late.after ~= nil and Rules.same(late.after, p.metadata[Body.META]) then
			return -- they were away, and came back treated
		end
		local b = Body.of(p)
		if b and late.after ~= nil then
			Body.save(b) -- they were told that it didn't work, and so it is
		end
		give_back(p, late.kind)
	end
end
LM.events.on("playerLoaded", function(p) settle(p, true) end)
LM.events.on("playerUpdated", function(p, key)
	if key == "metadata" then
		settle(p)
	end
end)

local function work(p, other, kind: string, part: string?): boolean
	local how, skilled = Config.care[kind], Care.skilled(p)
	local ms = math.max(500, how.seconds * 1000 * (if skilled then Config.care.medic.time else 1))
	local from, there = place(p), place(other)
	if not from or not there then
		return refuse(p, "unable", other, kind)
	end
	if other ~= p then
		other:notify(say("helped", { name = p.fullname }), "info")
	end
	local body = Body.of(other)
	local before = points(body)
	local function moved(who, at): boolean
		local here = place(who)
		return not here or LM.sdk.distance(here, at) > Config.care.step
	end
	local done = p:progress({
		ms = ms,
		label = if part then say("dressing", { part = say(part) }) else say("curing"),
		-- They moved, went down, were hit again, or it is over already.
		stop = function()
			return not Body.up(p) or not Body.up(other) or Body.of(other) ~= body or moved(p, from) or moved(other, there)
				or points(body) > before
		end,
	})
	if not done or moved(p, from) or moved(other, there) then
		return refuse(p, "stopped", other, kind)
	end
	local why = refusal(p, other, kind, part)
	if why then
		return refuse(p, why, other, kind)
	end
	skilled = Care.skilled(p) -- a medic's right may have gone while they worked: then it is what anybody can do
	local own = p == other
	local paid, problem = pay(p, kind, if own then Rules.after(body.wounds, part, skilled) else nil)
	if not paid then
		return refuse(p, if problem == "not_enough_items" then "noItem" else "failed", other, kind)
	end
	if own and Body.of(p) ~= body then
		return true -- they left meanwhile: their wounds went with the item, and come back so
	end
	-- Asking for the item took a moment. Whatever ended the wounds meanwhile did it without this one.
	local still = Body.of(other) == body and Body.up(other) and next(body.wounds) ~= nil and (not part or body.wounds[part] ~= nil)
	if still and not part then
		-- The core gives the health and says so; Body hears it and ends the wounds.
		local healed, trouble = other:heal()
		still = healed == true or trouble == "timeout" -- no answer: it may well have been given
		if still then
			Body.clear(other)
		end
	elseif still then
		Rules.dress(body.wounds, part, if own then skilled else skilled and Care.skilled(p))
		Body.changed(body)
	end
	if not still then
		if own then
			Body.save(body)
		end
		give_back(p, kind)
		return refuse(p, "nothing", other, kind)
	end
	local text = if part then say("dressed", { part = say(part) }) else say("cured")
	p:notify(text, "success")
	if other ~= p then
		other:notify(text, "success")
	end
	return true
end

-- Waits. `kind`: "bandage" with a part, or "kit". True once it is done.
function Care.treat(p, other, kind: string, part: string?): boolean
	if kind == "kit" then
		part = nil
	elseif kind ~= "bandage" or not Rules.isPart(part) then
		return false
	end
	if not LM.events.cooldown(p.source, "care", Config.care.pause) then
		return false
	end
	local why = refusal(p, other, kind, part)
	if why then
		return refuse(p, why, other, kind)
	end
	local mine, theirs = p.citizenid, other.citizenid
	if working[mine] or cared[theirs] then
		return refuse(p, "busy", other, kind)
	end
	working[mine], cared[theirs] = true, true
	local ok, result = pcall(work, p, other, kind, part)
	working[mine], cared[theirs] = nil, nil
	if not ok then
		error(result, 0)
	end
	return result
end

-- Their worst wound: what a bandage from the pockets goes to. Bleeding first, then the heavier.
function Care.worst(b): string?
	local best, most = nil, -1
	for _, part in Rules.PARTS do
		local wound = b.wounds[part]
		local weight = wound and wound.points + (if wound.bleeding then 1000 else 0)
		if weight and weight > most then
			best, most = part, weight
		end
	end
	return best
end

if Config.enabled then
	LM.registry.registerUsableItem(Config.care.bandage.item, function(p)
		local b = Body.of(p)
		local part = b and Care.worst(b)
		if part then
			Care.treat(p, p, "bandage", part)
		else
			p:notify(say("fine"), "info")
		end
	end)
end

-- For the core, when a kit is used from the pockets. True: it is ours, the core leaves kit and health alone.
-- Without wounds it is not: the kit works as it always did.
provide("useKit", function(source, name)
	local p = LM.player(source)
	local b = Body.of(p)
	if not Config.enabled or name ~= Config.care.kit.item or not b or not next(b.wounds) or p.metadata.isDead then
		return false
	end
	LM.events.thread(Care.treat, p, p, "kit", nil)
	return true
end)
