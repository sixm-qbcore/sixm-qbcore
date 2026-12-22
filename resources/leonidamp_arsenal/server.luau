-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- The guns of catalogue.luau as items, and the rounds in them. Who owns a gun, taking it in the
-- hand, putting it away and refusing hits is the core's work: nothing of that is done here.
--
-- The rounds in a character's guns are kept with the character, by kind, in `metadata.leonidamp_arsenal`.
-- Only this script makes that number bigger, together with the items it takes. A player's game
-- can say that there are fewer, never that there are more.

local KEY = "leonidamp_arsenal"
local PLATFORM = "weapons" -- the platform's own resource, the only one that puts a weapon in a hand

local message = LM.messages(function()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end, Config.text.en)

local guns, byHash, byWeapon, order = {}, {}, {}, {} -- by item name, by hash as a number, by the core's name; as in the catalogue
local rounds = {} -- item name -> kind
for group, list in Config.firearms do
	for i, line in list do
		if type(i) == "number" then
			local gun = {
				item = line[1], label = line[2], hash = line[3], number = tonumber(line[3], 16), weight = line[4],
				group = group, category = list.label, ammo = line.rounds or list.rounds, weapon = line.platform or line[1],
			}
			assert(gun.number and not guns[gun.item] and not byHash[gun.number], "catalogue.luau: twice or without a number: " .. tostring(gun.item))
			assert(not gun.ammo or Config.rounds[gun.ammo], "catalogue.luau: unknown rounds for " .. gun.item)
			guns[gun.item], byHash[gun.number], byWeapon[gun.weapon] = gun, gun, gun
			table.insert(order, gun)
		end
	end
end
table.sort(order, function(a, b)
	return a.item < b.item
end)
for kind, def in Config.rounds do
	assert(not guns[def.item] and not rounds[def.item], "catalogue.luau: twice: " .. def.item)
	rounds[def.item] = kind
end

---------------------------------------------------------------------------
-- What this build can put in a hand. Asked while the server runs, never written down: the
-- platform's list of weapons is in its /weapon command, and the core refuses a name it doesn't know.
---------------------------------------------------------------------------

local function plain(name: string): string
	return (name:lower():gsub("_", "-"))
end

local platform, readAt = nil, -math.huge
local function onPlatform(weapon: any): boolean
	if now() - readAt > 2 then
		readAt, platform = now(), nil
		for _, c in commands() do
			if c.resource == PLATFORM then
				platform = platform or {}
				local names = c.name == "weapon" and type(c.complete) == "table" and c.complete[1]
				if type(names) == "table" then
					platform.names = {}
					for _, name in names do
						platform.names[plain(tostring(name))] = true
					end
				end
			end
		end
	end
	if not platform or type(weapon) ~= "string" then
		return false
	end
	-- A platform that doesn't show its list: the core's word counts alone.
	return platform.names == nil or platform.names[plain(weapon)] == true
end

-- True or false; nil for an item that is neither a weapon nor rounds.
local function supported(name: any): boolean?
	if type(name) ~= "string" then
		return nil
	end
	local kind = rounds[name]
	if kind then
		for _, gun in order do
			if gun.ammo == kind and supported(gun.item) then
				return true
			end
		end
		return false
	end
	local item = LM.sdk.shared.items[name]
	if item and item.weapon then
		return onPlatform(item.weapon)
	end
	return if guns[name] then false else nil
end

---------------------------------------------------------------------------
-- The items
---------------------------------------------------------------------------

-- Two spaces that don't break, at the end of every description of ours: nobody sees them, and after a
-- restart they tell our items from another resource's, whatever the language and the labels are by then.
local MARK = "\u{00A0}\u{00A0}"

local function register(name: string, label: string, weight: number, help: string, stack: boolean, weapon: string?)
	-- `keep`: the core takes nothing away when it is used, and tells us that it was.
	return LM.sdk.call("registry.item", name, {
		label = label, weight = weight, description = help .. MARK, stack = stack, use = { weapon = weapon, keep = true },
	})
end

local function helpOf(gun): string
	local kind = gun.ammo and Config.rounds[gun.ammo]
	return message(if kind then "gunHelp" else "plainHelp", { kind = gun.category, rounds = kind and kind.label })
end

-- One that works is a weapon to the core. One that doesn't is a thing to carry.
local function place(gun)
	if gun.placing or gun.theirs then
		return
	end
	local able = not gun.refused and onPlatform(gun.weapon)
	if gun.able == able then
		return
	end
	gun.placing = true
	local ok, why = nil, nil
	if able then
		ok, why = register(gun.item, gun.label, gun.weight, helpOf(gun), false, gun.weapon)
		if not ok and why ~= "timeout" then
			gun.refused, able = true, false -- until the core starts again
		end
	end
	if not able then
		ok, why = register(gun.item, gun.label, gun.weight, helpOf(gun), false)
	end
	if ok then
		gun.able = able
	else
		print(`{gun.item}: {why}`)
	end
	gun.placing = nil
end

local function place_all()
	for _, gun in order do
		LM.events.thread(place, gun)
	end
end

-- Never one that is there already, unless it is ours from before a restart.
local function taken(name: string): boolean
	local item = LM.sdk.shared.items[name]
	return item ~= nil and (type(item.description) ~= "string" or item.description:sub(-#MARK) ~= MARK)
end

-- Lines of Config.thrown by hash as a number and by the core's name; every hash there is.
local byThrown, thrownWeapon, bodyList = {}, {}, {}
for _, gun in order do
	table.insert(bodyList, gun.hash)
end
for name, line in Config.thrown do
	line.item, line.number = name, tonumber(line.hash, 16)
	byThrown[line.number], thrownWeapon[line.weapon] = line, line
	table.insert(bodyList, line.hash)
end
for _, hash in Config.handheld do
	table.insert(bodyList, hash)
end

local starting = false -- while the core names those who were playing before we started
LM.events.on("ready", function()
	starting = true
	LM.lifecycle.after(0, function()
		starting = false
	end)
	for _, gun in order do
		gun.theirs = taken(gun.item)
		gun.able, gun.refused, gun.placing = nil, nil, nil
	end
	for kind, def in Config.rounds do
		if taken(def.item) then
			rounds[def.item] = nil
			print(`{def.item} is another resource's item: left as it is, so {kind} rounds can't be loaded`)
		else
			LM.events.thread(function()
				local ok, why = register(def.item, def.label, def.weight, message("roundsHelp"), true)
				if not ok then
					print(`{def.item}: {why}`)
				end
			end)
		end
	end
	place_all()
end)
-- The platform's resource may start after us, or stop.
LM.lifecycle.every(5000, function()
	if LM.ready() then
		place_all()
	end
end)

---------------------------------------------------------------------------
-- The rounds of each character
---------------------------------------------------------------------------

-- p: the character. rounds: what is saved. seen: kinds counted on the body they have now.
-- stamps: the number of the last thing we put in, by kind. A count comes back with the number it was
-- made under: one from before is about rounds that have changed since, and says nothing.
-- ask: a question to their game. busy: rounds are going in. deal: they are being saved, and what
-- their game said meanwhile.
local hands = {}

local function whole(n: any, most: number): number?
	return if type(n) == "number" and n >= 0 and n <= most and n % 1 == 0 then n else nil
end

local function read(p)
	local saved = p:getMeta(KEY)
	local out = if type(saved) == "table" then table.clone(saved) else {}
	for kind, def in Config.rounds do
		if out[kind] ~= nil then
			out[kind] = whole(out[kind], math.huge) and math.min(out[kind], def.max) or 0
		end
	end
	return out
end

local function live(s): boolean
	return s ~= nil and s.p.source ~= nil and hands[s.p.source] == s
end

local function save(s)
	s.p:setMeta(KEY, table.clone(s.rounds), function(ok, why)
		if not ok then
			print(`rounds of {s.p.citizenid} not saved: {why}`)
		end
	end)
end

local function believed(s, kind: string): number
	return s.rounds[kind] or math.min(Config.firstRounds, Config.rounds[kind].max)
end

-- Two items may be the same weapon: any of them will do.
local function pocketed(p, weapon: string): boolean
	for name, n in p.items do
		local item = LM.sdk.shared.items[name]
		if n > 0 and item and item.weapon == weapon then
			return true
		end
	end
	return false
end
local function drawn(p, gun): boolean
	local out = p:getMeta("weapons")
	return type(out) == "table" and out[gun.weapon] == true and pocketed(p, gun.weapon)
end

-- The gun of theirs that is in their hand, as their game says.
local function held(p)
	local who = p.source and player(p.source)
	local number = who and type(who.weapon) == "string" and tonumber(who.weapon, 16)
	local gun = number and byHash[number]
	return gun and drawn(p, gun) and gun or nil
end

local lastStamp = math.random(1, 1000000000) -- not where the run before a restart was
local function renew(s, kind: string)
	lastStamp += 1
	s.stamps[kind] = lastStamp
end

-- Their game counts the rounds of this gun from now on. The first time on a new body, what was left goes back in.
-- `stowed`: it is in the weapon wheel, not in the hand.
local function count(s, gun, stowed: boolean?)
	local kind = gun.ammo
	if not kind or s.p:getMeta("isDead") then
		return
	end
	local first = not s.seen[kind]
	local restore = first and s.rounds[kind] ~= nil
	s.seen[kind] = true
	if first or not s.stamps[kind] then
		renew(s, kind)
	end
	if s.rounds[kind] == nil then
		s.rounds[kind] = believed(s, kind)
		if not s.deal then
			save(s)
		end
	end
	LM.network.send(s.p.source, "leonidamp:arsenal:track", gun.hash, s.rounds[kind], restore, kind, s.stamps[kind], stowed)
end

-- We were started again: their body and what is in it are as they were.
local function resume(s)
	for _, gun in order do
		if gun.ammo and drawn(s.p, gun) then
			s.seen[gun.ammo] = true
			count(s, gun)
		end
	end
end

local function drop_ask(s)
	local ask = s.ask
	s.ask = nil
	if ask then
		ask.resolve(nil)
	end
end

LM.events.on("playerLoaded", function(p)
	hands[p.source] = { p = p, rounds = read(p), seen = {}, stamps = {}, kept = starting }
	if starting then
		resume(hands[p.source])
	elseif Config.emptyHands then
		LM.network.send(p.source, "leonidamp:arsenal:strip", bodyList)
	end
end)

LM.events.on("playerUnloaded", function(p, _, source)
	local s = hands[source]
	if s and s.p == p then
		hands[source] = nil
		drop_ask(s)
		LM.network.send(source, "leonidamp:arsenal:reset")
	end
end)

local function empty(s)
	for kind in Config.rounds do
		if s.rounds[kind] ~= nil then
			s.rounds[kind] = 0
		end
	end
end

-- What a falling body has in its hands is no count of anything: nothing is heard until they are up.
LM.events.on("playerDown", function(p)
	local s = p.source and hands[p.source]
	if not s then
		return
	end
	table.clear(s.seen)
	drop_ask(s)
	LM.network.send(p.source, "leonidamp:arsenal:reset", true)
	if Config.onDeath == "clear" then
		if s.deal then
			s.deal.empty = true
		else
			empty(s)
			save(s)
		end
	end
end)

-- A new body: what was left goes back into each gun once it is in the hand.
LM.events.on("playerRevived", function(p)
	local s = p.source and hands[p.source]
	if not s then
		return
	end
	local first = held(p)
	if first then
		count(s, first)
	end
	for _, gun in order do
		if gun.ammo and not s.seen[gun.ammo] and drawn(p, gun) then
			count(s, gun)
		end
	end
end)

---------------------------------------------------------------------------
-- From players' games. A claim, each of them.
---------------------------------------------------------------------------

if type(net.limit) == "function" then
	LM.network.limit("leonidamp:arsenal:remaining", 6, 1000)
	LM.network.limit("leonidamp:arsenal:report", 4, 1000)
	LM.network.limit("leonidamp:arsenal:joined", 3, 5000)
end

LM.network.listen("leonidamp:arsenal:joined", function(source)
	if type(select_weapon) == "function" and type(Config.noGameActions) == "table" and #Config.noGameActions > 0 then
		LM.network.send(source, "leonidamp:arsenal:nogame", Config.noGameActions)
	end
	local s = hands[source]
	if s and s.kept then
		s.kept = false
		resume(s)
	end
end)

LM.network.listen("leonidamp:arsenal:remaining", function(source, hash, n, stamp)
	local s = hands[source]
	n = whole(n, 9999)
	if not s or not n or type(hash) ~= "string" or #hash ~= 8 or not hash:match("^%x+$") then
		return
	end
	local gun = byHash[tonumber(hash, 16)]
	local kind = gun and gun.ammo
	if not kind or not s.seen[kind] or stamp ~= s.stamps[kind] then
		return
	end
	if s.deal then
		s.deal.left[kind] = math.min(n, s.deal.left[kind] or n)
	elseif n < believed(s, kind) then
		s.rounds[kind] = n
		save(s)
	end
end)

LM.network.listen("leonidamp:arsenal:report", function(source, id, have, most)
	local s = hands[source]
	local ask = s and s.ask
	if not ask or type(id) ~= "string" or ask.id ~= id then
		return
	end
	have = whole(have, 9999)
	if have then
		s.ask = nil
		ask.resolve(have, whole(most, 9999))
	elseif most == "busy" or most == "blocked" then
		s.ask = nil
		ask.resolve(false, most)
	end
end)

local boot, asked = tostring(math.random(0, 0xFFFFFF)), 0
-- Waits. Rounds in the gun and how many it takes; false and why; nil when there was no answer.
local function ask(s, gun)
	return LM.events.await(function(resolve)
		asked += 1
		local id = boot .. "-" .. asked
		s.ask = { id = id, resolve = resolve }
		LM.network.send(s.p.source, "leonidamp:arsenal:query", id, gun.hash)
		LM.lifecycle.after(Config.answerMs, function()
			if s.ask and s.ask.id == id then
				drop_ask(s)
			end
		end)
	end)
end

---------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------

-- Waits. How many went in, or nil and the message that says why not.
local function load(s, kind: string): (number?, string?)
	local p, def = s.p, Config.rounds[kind]
	local gun = held(p)
	if not gun then
		return nil, "noGun"
	elseif gun.ammo ~= kind then
		return nil, "otherGun"
	end
	local have, most = ask(s, gun)
	if not live(s) or p:getMeta("isDead") or p:getMeta("cuffed") then
		return nil, "failed"
	elseif not have then
		return nil, if have == false then most else "noAnswer"
	elseif held(p) ~= gun then
		return nil, "noGun"
	end
	-- Fewer than we believe counts at once, but on a new body, where what was left isn't back in yet.
	-- More takes up room, and is never written down.
	local counted = s.seen[kind]
	local start = if counted then math.min(have, believed(s, kind)) else believed(s, kind)
	local n = math.min(math.min(def.max, most or def.max) - math.max(have, start), p:itemCount(def.item), Config.perUse)
	if n < 1 then
		return nil, if p:itemCount(def.item) < 1 then "failed" else "full"
	end

	-- The items and the new number are saved together by the core, or neither is.
	local new = table.clone(s.rounds)
	new[kind] = start + n
	local deal = { left = {} }
	s.deal = deal
	local ok = p:exchange({ take = { { name = def.item, count = n } }, meta = { [KEY] = new } }, "rounds loaded")
	s.deal = nil
	local before = s.rounds
	s.rounds = if ok then new else read(p)
	s.seen[kind] = live(s) and not p:getMeta("isDead") or nil
	-- What they fired meanwhile.
	local changed, gone = false, 0
	for other, n in before do
		if s.rounds[other] == nil then
			s.rounds[other], changed = n, true
		end
	end
	for other, left in deal.left do
		local fired = (if ok and other == kind then start else before[other] or 0) - left
		if fired > 0 and s.rounds[other] then
			s.rounds[other] = math.max(0, s.rounds[other] - fired)
			changed = true
			gone = if other == kind then fired else gone
		end
	end
	if deal.empty then
		empty(s)
		changed = true
	end
	if changed and live(s) then
		save(s)
	end
	if not ok then
		return nil, "failed"
	end
	if live(s) and s.seen[kind] then
		-- The last number is for a build that can only add; one that can set it takes ours.
		local target = (if counted then have else math.max(have - n, start)) + n - gone
		renew(s, kind)
		LM.network.send(p.source, "leonidamp:arsenal:fill", gun.hash, s.rounds[kind], target, kind, s.stamps[kind])
	end
	return n
end

-- Read-only policy for the core. No player, inventory or combat state changes.
-- A frag grenade returns 4 seconds. An unknown hash or disabled counting returns false.
provide("throwWindow", function(number)
	local line = Config.countThrows and type(number) == "number" and byThrown[number]
	return line and line.burns or false
end)

LM.events.on("itemUsed", function(p, item)
	local s = p.source and hands[p.source]
	if not s or s.p ~= p then
		return
	end
	-- By the weapon: another resource's item may put the same one in the hand.
	local def = LM.sdk.shared.items[item.name]
	local weapon = def and def.weapon or ""
	local gun, kind = byWeapon[weapon] or guns[item.name], rounds[item.name]
	local line = thrownWeapon[weapon]
	local hash = if line then line.hash elseif byWeapon[weapon] then gun.hash else Config.handheld[weapon]
	if hash then
		LM.network.send(p.source, "leonidamp:arsenal:keep", hash)
	end
	if line and Config.countThrows then
		return LM.network.send(p.source, "leonidamp:arsenal:throw", line.hash)
	end
	if gun then
		if supported(item.name) then
			count(s, gun)
		elseif guns[item.name] == gun and not gun.theirs then
			LM.ui.notify(p, message("unsupported", { item = gun.label }), "warning")
		end
	elseif kind and not s.busy then
		s.busy = true
		local called, n, why = pcall(load, s, kind)
		s.busy = nil
		if not called then
			print(`loading {item.name}: {n}`)
			why, n = "failed", nil
		end
		if live(s) then
			local words = { item = Config.rounds[kind].label, count = n }
			LM.ui.notify(p, message(if n then "loaded" else why, words), if n then "success" else "warning")
		end
	end
end)

-- What wheel.luau works with.
Arsenal = { hands = hands, order = order, byHash = byHash, byWeapon = byWeapon, onPlatform = onPlatform, pocketed = pocketed, count = count }

---------------------------------------------------------------------------
-- For other resources: call("leonidamp_arsenal", "supported", "sidearm_seagrape")
---------------------------------------------------------------------------

local function ammoFor(name: any)
	local gun = type(name) == "string" and guns[name]
	local def = gun and gun.ammo and Config.rounds[gun.ammo]
	return def and { kind = gun.ammo, item = def.item, label = def.label, weight = def.weight, max = def.max } or nil
end

provide("supported", supported)
provide("ammoFor", ammoFor)
provide("catalogue", function()
	local weapons, ammunition = {}, {}
	for _, gun in order do
		local item = LM.sdk.shared.items[gun.item]
		table.insert(weapons, {
			name = gun.item,
			label = item and item.label or gun.label,
			category = gun.group,
			weight = item and item.weight or gun.weight,
			hash = gun.hash,
			ammo = gun.ammo,
			supported = supported(gun.item),
		})
	end
	for kind, def in Config.rounds do
		table.insert(ammunition, { name = def.item, label = def.label, kind = kind, weight = def.weight, max = def.max, supported = supported(def.item) })
	end
	table.sort(ammunition, function(a, b)
		return a.name < b.name
	end)
	local throwables = {}
	for name in Config.thrown do
		local item = LM.sdk.shared.items[name]
		if item then
			table.insert(throwables, { name = name, label = item.label, weight = item.weight, supported = supported(name) == true })
		end
	end
	table.sort(throwables, function(a, b)
		return a.name < b.name
	end)
	return { weapons = weapons, ammunition = ammunition, thrown = throwables }
end)
