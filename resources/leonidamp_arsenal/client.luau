-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- The rounds of the gun in the hand: put in as the server says, and counted for it as they go.
-- The server believes this script only when it says that there are fewer.

local canCount = type(ammo) == "table" and type(ammo.count) == "function"
local canSet = canCount and type(ammo.set) == "function" -- not in build 196, which can only add
local canLoad = canCount and (canSet or type(ammo.fill) == "function")
	and type(weapon) == "table" and type(weapon.current) == "function"

-- Rounds belong to a kind: guns of one kind share them.
local kinds = {} -- gun -> its kind, as the server says
local stamps = {} -- kind -> the number of what the server last had put in: every count goes back with it
local waiting = {} -- kind -> what the server wants in, once such a gun is in the hand
local counting = {} -- kind -> how many the server was last told of
local GIVE_UP = 3 -- seconds the game has to show the new number
local ARRIVES = 6 -- seconds a gun has to come into the weapon wheel

local function held(): number?
	local called, hash = pcall(weapon.current)
	return called and type(hash) == "string" and tonumber(hash, 16) or nil
end

-- `hash`: a gun in the weapon wheel instead of the one in the hand.
local function count(hash: string?): (number?, number?)
	local called, have, most
	if hash then
		called, have, most = pcall(ammo.count, hash)
	else
		called, have, most = pcall(ammo.count)
	end
	if called and type(have) == "number" then
		return have, most
	end
	return nil
end

local function number(hash: any): number?
	return type(hash) == "string" and #hash == 8 and tonumber(hash, 16) or nil
end

-- `target`: up to so many, for a game that can only add. False: nothing is put in.
local function want(hash, exact, target, kind, stamp, stowed)
	local gun = canLoad and number(hash)
	if gun and type(exact) == "number" and type(kind) == "string" then
		kinds[gun], stamps[kind] = kind, stamp
		-- Rounds that aren't in yet still go in when the gun is drawn again.
		local before = waiting[kind]
		waiting[kind] = { exact = exact, target = target or (before and before.target), stowed = stowed == true and canSet and hash or nil, since = now() }
	end
end

LM.network.listen("leonidamp:arsenal:track", function(hash, rounds, restore, kind, stamp, stowed)
	want(hash, rounds, restore == true and rounds, kind, stamp, stowed)
end)
LM.network.listen("leonidamp:arsenal:fill", function(hash, rounds, target, kind, stamp)
	want(hash, rounds, target, kind, stamp)
end)
LM.network.listen("leonidamp:arsenal:query", function(id, hash)
	local gun = number(hash)
	if not canLoad then
		return LM.network.send("leonidamp:arsenal:report", id, false, "blocked")
	end
	local have, most = count()
	if not gun or held() ~= gun or (kinds[gun] and waiting[kinds[gun]]) or not have then
		return LM.network.send("leonidamp:arsenal:report", id, false, "busy")
	end
	LM.network.send("leonidamp:arsenal:report", id, have, most or false)
end)

-- A gun on its way into the wheel, with one of the same kind in the hand: the game may add rounds with it, so nothing is
-- settled before it is there. What is fired meanwhile stays fired.
local function arriving(job): boolean
	if not job.stowed or job.goal or now() - job.since > ARRIVES or count(job.stowed) then
		return false
	end
	local have = count()
	if have and job.seen and have < job.seen then
		job.exact = math.max(0, job.exact - (job.seen - have))
	end
	job.seen = have or job.seen
	return true
end

-- True once the game shows what was asked, or won't.
local function settle(job, stowed: string?): boolean
	local have, most = count(stowed)
	if not have then
		if stowed then
			return false -- on its way into the wheel, or never: then once it is in the hand
		end
		job.tries = (job.tries or 0) + 1
		return job.tries > 15
	end
	if not job.goal then
		local goal = have
		if canSet and (have > job.exact or job.target) then
			goal = job.exact
		elseif not canSet and job.target then
			goal = math.max(have, job.target)
		end
		job.goal = if most then math.min(goal, most) else goal
		job.till = now() + GIVE_UP
		if job.goal ~= have then
			if stowed then
				pcall(ammo.set, job.goal, stowed)
			else
				pcall(if canSet then ammo.set else ammo.fill, job.goal)
			end
			return false
		end
	end
	return have == job.goal or now() > job.till
end

---------------------------------------------------------------------------
-- Taking things out of the hands
---------------------------------------------------------------------------

local canRemove = type(weapon) == "table" and type(weapon.remove) == "function"
local taking = {} -- gun -> {hash, at, tries}: to take off this body, not before `at`
local coreThrows = {} -- guns whose surplus the core removes itself
local throws = {} -- gun -> {left, last}: throws paid for, and how many there were at the last look

local function take(hash, seconds, again)
	local gun = canRemove and number(hash)
	if gun then
		taking[gun] = { hash = hash, at = now() + seconds, tries = 0, again = again }
	end
end

-- Not in a car, not while down: the game says so, and it is tried again.
local function take_some()
	local budget = 8
	for gun, job in table.clone(taking) do
		if budget == 0 then
			return
		elseif now() >= job.at then
			budget -= 1
			local called, ok, why = pcall(weapon.remove, job.hash)
			job.tries += 1
			job.at = now() + 3
			if not called or ok or why == "not carried" or why == "bare hands" or job.tries >= 20 then
				-- Once more, for what the game hands out after it made the body.
				taking[gun] = if job.again then { hash = job.hash, at = now() + 5, tries = 0 } else nil
			end
		end
	end
end

-- Another character comes in: the body may have what the one before them carried. The core says when it stands.
local strip, deadline
local function placed()
	for _, hash in strip or {} do
		take(hash, 0, true)
	end
	strip = nil
end

LM.network.listen("leonidamp:arsenal:strip", function(hashes)
	table.clear(throws)
	table.clear(taking)
	strip = {}
	for _, hash in if type(hashes) == "table" then hashes else {} do
		local gun = number(hash)
		if gun then
			strip[gun] = hash
		end
	end
	deadline = now() + 60 -- same fallback as the core if placement never arrives
end)
LM.network.listen("leonidamp:client:placed", placed)
LM.network.listen("leonidamp:arsenal:reset", function(down)
	-- Death keeps this body's pending cleanup. Only unloading retires it.
	if down ~= true then
		strip = nil
		table.clear(taking)
	end
	for _, list in { kinds, stamps, waiting, counting, throws, coreThrows } do
		table.clear(list)
	end
end)

local function keep(hash)
	local gun = number(hash)
	if gun then
		taking[gun] = nil
		if strip then
			strip[gun] = nil
		end
	end
end
LM.network.listen("leonidamp:arsenal:keep", keep)
LM.network.listen("weapons:apply", keep)

-- An arm id means the core watches the count and removes the surplus itself.
-- Older cores only send the arsenal event through itemUsed, one per paid item.
LM.network.listen("leonidamp:body:armed", function(hash, id)
	local gun = number(hash)
	if gun and type(id) == "number" then
		coreThrows[gun] = true
		throws[gun] = nil
		keep(hash)
	end
end)

-- One more of these may be thrown. After the last one, what the game put on top is taken away. Never a
-- sticky bomb: whether it still goes off without another in the hand isn't known.
local STICKY = 0x25eae03c
LM.network.listen("leonidamp:arsenal:throw", function(hash)
	local gun = number(hash)
	if gun and not coreThrows[gun] and gun ~= STICKY and canLoad and canRemove then
		local throw = throws[gun] or { left = 0 }
		throw.left += 1
		throw.last = nil -- the game puts more in
		throw.from = now() + 1
		throws[gun] = throw
	end
end)

local function watch_throws()
	local gun = held()
	local throw = gun and throws[gun]
	if not throw or now() < throw.from then
		return
	end
	local have = count()
	if have and throw.last and have < throw.last then
		throw.left -= throw.last - have
		if throw.left <= 0 then
			throws[gun] = nil
			take(string.format("%08x", gun), 1)
		end
	end
	throw.last = have or throw.last
end

LM.lifecycle.every(250, function()
	if strip and now() >= deadline then
		placed()
	end
	if next(taking) then
		take_some()
	end
	if next(throws) then
		watch_throws()
	end
end)

if canLoad then
	LM.lifecycle.every(250, function()
		if next(waiting) == nil and next(counting) == nil then
			return
		end
		local gun = held()
		-- Right before it is drawn from the wheel, not after.
		for kind, job in table.clone(waiting) do
			if job.stowed and gun ~= number(job.stowed) and settle(job, job.stowed) then
				waiting[kind] = nil
				counting[kind] = -1
			end
		end
		local kind = gun and kinds[gun]
		if not kind then
			return
		end
		local job = waiting[kind]
		if job then
			if not arriving(job) and settle(job) then
				waiting[kind] = nil
				counting[kind] = -1
			end
			return
		end
		local last = counting[kind]
		local have = last and count()
		if have and have ~= last then
			counting[kind] = have
			LM.network.send("leonidamp:arsenal:remaining", string.format("%08x", gun), have, stamps[kind])
		end
	end)
end

-- The game's own prompts for weapons that are nobody's item. They come back when this resource stops.
if type(interaction) == "table" and type(interaction.block) == "function" then
	LM.network.listen("leonidamp:arsenal:nogame", function(actions)
		for _, action in if type(actions) == "table" then actions else {} do
			local called, why = pcall(interaction.block, action, true)
			if not called then
				print(`noGameActions in config.luau: {why}`)
			end
		end
	end)
end

-- What client_wheel.luau works with.
Arsenal = { take = take, number = number, held = held }

on("resource_started", function()
	LM.network.send("leonidamp:arsenal:joined")
end)
