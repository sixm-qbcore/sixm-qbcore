-- Weapons are items. Using one puts it in the player's hand through the platform's
-- own `weapons` resource (the only one players' games take a weapon from). One that
-- leaves their pockets is taken back, where the platform can (after build 192). The
-- game hands weapons out itself too, and a player's game can't be trusted: so the
-- server decides what a weapon can do, and a hit with one that isn't in the
-- attacker's pockets is cancelled.
--
-- A thrown one stays in the pockets until it is thrown, and one item is one throw.
-- The platform has no event for a throw. Three things tell of one, whichever is first:
-- the player's game, which sees its count go down (a claim: it can only cost them the
-- item), the first hit that names the weapon, and the blast itself (`explosion`, after
-- build 196 and only with `explosions = true` in server.toml).

local Weapons = {}
Core.weapons = Weapons

local by_number = {} -- weapon hash as a number -> its name

function Weapons.load()
	for name, w in Config.weaponHashes do
		by_number[tonumber(w.hash, 16)] = name
	end
end

-- Runs on every hit, so it only walks the attacker's own pockets.
local function owns(c, weapon: string): boolean
	for _, item in c.inventory.items do
		local def = Core.shared.items[item.name]
		if def and def.weapon == weapon then
			return true
		end
	end
	return false
end

-- What `s` has to throw, for the character they are now:
-- armed: weapon -> {id, name, slot, metadata, keep}, in the hand and not thrown yet
-- closed: id -> {weapon, arm, till}: put away, and their game may still find that it was thrown
-- paid: weapon -> when each throw that has hurt nobody yet stops counting, oldest first
-- going: weapon -> {till}: the blast going on
-- lapsed: how many sticky bombs stopped counting, and may still go off. late: the end of such a blast
-- asking: {id, pending, since}: what their game was asked, and what it said
local function throws(s)
	local t = s.throws
	if not t or t.character ~= s.character then
		t = { character = s.character, armed = {}, closed = {}, paid = {}, going = {} }
		s.throws = t
	end
	return t
end

local AIR = 120 -- seconds a throw may take to hurt someone: a sticky bomb waits
local BURNS = { molotov = 30 } -- seconds in which one of them goes on hurting people
local BLAST = 4 -- the same for the others
-- Seconds in which word of a throw may still come after it was put away. A PS5 reads what is
-- carried every 3 seconds, and it may take two of those readings to know.
local LATE = 15
-- The same after a death: only what was on its way. A new body says nothing of the old one.
local LATE_DOWN = 3
local CLOSED = 8 -- put away and not known yet, at most
local ANSWER = 3 -- seconds their game has to say whether it knows
local PATIENCE = 15 -- seconds a game that doesn't know can keep them from taking another

local last_arm = math.random(1, 1000000000) -- not where the run before a restart was

local function platform_ready(): boolean
	for _, c in commands() do
		if c.resource == "weapons" then
			return true
		end
	end
	return false
end

local function mark(c, weapon: string, on: boolean)
	local drawn = c.metadata.weapons
	drawn = type(drawn) == "table" and table.clone(drawn) or {}
	if (drawn[weapon] == true) ~= on then
		drawn[weapon] = on or nil
		Core.characters.setMeta(c, "weapons", drawn)
		Core.inventory.refresh(c.inventory)
	end
end

-- Whether players' games take this one as something to throw.
function Weapons.thrown(weapon: any): boolean
	local w = Config.weaponHashes[weapon]
	return w ~= nil and w.thrown == true
end

-- Puts a weapon in a player's hand. Their game says on screen how it went.
-- `item`: for a thrown one, what it costs: {name, slot, metadata, keep}.
function Weapons.equip(source: number, weapon: string, item)
	local w = Config.weaponHashes[weapon]
	if not w then
		return nil, "unknown_weapon"
	end
	if not platform_ready() then
		print("weapons: the platform's `weapons` resource isn't running: start it, or weapons can't be used")
		return nil, "weapons_off"
	end
	local p = player(source)
	if p and type(p.car) == "table" then
		return nil, "not_in_car"
	end
	net.emit(source, "weapons:apply", w.hash)
	-- Track issued weapons until holstered, thrown, lost or unloaded.
	local s = Core.sessions[source]
	if s and s.character then
		if w.thrown and item then
			-- Used again while it is out of the hand: still the same throw, never a second one.
			local armed = throws(s).armed
			local id = armed[weapon] and armed[weapon].id
			if not id then
				last_arm += 1
				id = last_arm
			end
			armed[weapon] = { id = id, name = item.name, slot = item.slot, metadata = item.metadata, keep = item.keep }
			net.emit(source, "leonidamp:body:armed", w.hash, id)
		end
		-- A player can equip something between loading and the spawn reply.
		if s.weaponsRestored ~= s.spawnId then
			s.issuedAtSpawn = s.issuedAtSpawn or {}
			s.issuedAtSpawn[weapon] = true
		end
		mark(s.character, weapon, true)
	end
	return true
end

-- Into the game's weapon wheel and not into the hand, for leonidamp_arsenal, which decides what and when. Only what is
-- in their pockets, and tracked as one taken in the hand is. False: not now, or a server that can only do both at once.
function Weapons.stow(source: number, weapon: any): boolean
	local s, w, p = Core.sessions[source], Config.weaponHashes[weapon], player(source)
	local c = s and s.character
	if type(select_weapon) ~= "function" or not w or w.thrown or not c or not p or type(p.car) == "table" then
		return false
	elseif s.weaponsRestored ~= s.spawnId or c.metadata.isDead or c.metadata.cuffed or not owns(c, weapon) or not platform_ready() then
		return false
	end
	net.emit(source, "weapons:apply", w.hash, nil, "give")
	mark(c, weapon, true)
	return true
end

-- Whether the game has been given this weapon for them.
function Weapons.drawn(c, weapon: any): boolean
	local drawn = c and c.metadata.weapons
	return type(drawn) == "table" and drawn[weapon] == true
end

-- Whether it is in their hand now, as their game says: used again, it is put away.
function Weapons.held(c, weapon: any): boolean
	local w = Config.weaponHashes[weapon]
	local p = c and c.source and player(c.source)
	return w ~= nil and Weapons.drawn(c, weapon) and p ~= nil and type(p.weapon) == "string" and tonumber(p.weapon, 16) == tonumber(w.hash, 16)
end

-- `after`: seconds the game is left alone first.
local function take_back(source: number, list, after: number?)
	local hashes = {}
	for weapon in list do
		local w = Config.weaponHashes[weapon]
		if w then
			table.insert(hashes, w.hash)
		end
	end
	if #hashes > 0 then
		net.emit(source, "leonidamp:body:disarm", hashes, after)
	end
end

-- Out of the hand, and not thrown as far as is known: the item stays where it is.
-- `late`: seconds in which their game may still say otherwise.
local function disarm(s, weapon: string, late: number?)
	local t, at = throws(s), now()
	local arm = t.armed[weapon]
	if not arm then
		return
	end
	t.armed[weapon] = nil
	local n, oldest = 0, nil
	for id, closed in table.clone(t.closed) do
		if at >= closed.till then
			t.closed[id] = nil
		else
			n += 1
			oldest = if oldest then math.min(oldest, id) else id
		end
	end
	if n >= CLOSED and oldest then
		t.closed[oldest] = nil
	end
	t.closed[arm.id] = { arm = arm, weapon = weapon, till = at + (late or LATE) }
end

-- Before another one is put in the hand: that would hide from their game whether the one before
-- was thrown. True once it is known, or can't be. Waits for their game's answer, not for long.
function Weapons.settled(source: number, weapon: string): boolean
	local s = Core.sessions[source]
	if not s or not s.character or not Weapons.thrown(weapon) then
		return true
	end
	local t = throws(s)
	local arm = t.armed[weapon]
	if not arm then
		for id, closed in t.closed do
			if closed.weapon == weapon and now() < closed.till and (not arm or id > arm.id) then
				arm = closed.arm
			end
		end
	end
	if not arm then
		return true
	elseif t.asking then
		return false
	end
	local asking = { id = arm.id, pending = nil, since = nil }
	t.asking = asking
	net.emit(source, "leonidamp:body:check", arm.id)
	local till = now() + ANSWER
	while asking.pending == nil and now() < till do
		LeonidaMP.wait(50)
	end
	t.asking = nil
	if not asking.pending or (t.armed[weapon] ~= arm and not t.closed[arm.id]) then
		return true
	end
	-- Back in the hand and out of it again: that is a new question, with its own time.
	if not arm.unknown or arm.since ~= asking.since then
		arm.unknown, arm.since = now(), asking.since
	end
	return now() - arm.unknown >= PATIENCE
end

-- It was thrown: one item goes, once. False: there is none, and the throw counts for nothing.
local function pay(source: number, s, weapon: string, arm): boolean
	local t, c = throws(s), s.character
	-- First, so that nothing that follows from the change finds it still armed.
	if t.armed[weapon] == arm then
		t.armed[weapon] = nil
		mark(c, weapon, false)
	end
	t.closed[arm.id] = nil
	-- The game may hold more than one. Not a sticky bomb: whether one that waits still
	-- goes off without another in the hand isn't known.
	if weapon ~= "sticky-bomb" and not t.armed[weapon] then
		take_back(source, { [weapon] = true }, 1)
	end
	return arm.keep == true or Core.inventory.useUp(c.inventory, arm.name, arm.slot, arm.metadata) == true
end

-- Those of a weapon that still count.
local function paid_throws(t, weapon: string)
	local paid = t.paid[weapon] or {}
	t.paid[weapon] = paid
	while paid[1] and now() >= paid[1] do
		table.remove(paid, 1)
		if weapon == "sticky-bomb" then
			t.lapsed = math.min((t.lapsed or 0) + 1, 50)
		end
	end
	return paid
end

-- Whether a hit alone shows that `weapon` left the hand. The game names what the attacker holds when
-- it hurts, not what did it: a blow, or something else of theirs that still burns or waits, may come
-- under the name of one that wasn't thrown. Then only the word of their game counts.
local function shows_throw(t, weapon: string, kind: any): boolean
	if kind == "melee" then
		return false
	end
	for other in Config.weaponHashes do
		if other ~= weapon and Weapons.thrown(other) then
			local going = t.going[other]
			if (going and now() < going.till) or paid_throws(t, other)[1] then
				return false
			end
		end
	end
	if weapon == "sticky-bomb" then
		-- One that lapsed: refused as a whole, however often it is asked about.
		if (t.lapsed or 0) > 0 and now() >= (t.late or 0) then
			t.lapsed -= 1
			t.late = now() + BLAST
		end
		return now() >= (t.late or 0)
	end
	return true
end

-- Optional, read-only policy. Only this resource can spend the item.
local function throw_window(number: number): number?
	if type(call) == "function" then
		local ok, seconds = pcall(call, "leonidamp_arsenal", "throwWindow", number)
		if ok and type(seconds) == "number" and seconds > 0 and seconds < math.huge then
			return seconds
		end
	end
	return nil
end

-- Several hits in one blast share the same payment.
local function blast(source: number, s, weapon: string, kind: any, window: number?): boolean
	local t, at = throws(s), now()
	local going = t.going[weapon]
	if going and at < going.till then
		return true
	end
	local paid, arm = paid_throws(t, weapon), t.armed[weapon]
	if paid[1] then
		table.remove(paid, 1)
	elseif not arm or not shows_throw(t, weapon, kind) or not pay(source, s, weapon, arm) then
		return false
	end
	local duration = BURNS[weapon] or BLAST
	t.going[weapon] = { till = at + math.min(duration, window or duration) }
	return true
end

-- One blast, as the server heard it, is one throw: hits alone can't tell two of them apart. Whether it is paid for.
local function burst(source: number, s, weapon: string, window: number?): boolean
	local t, at = throws(s), now()
	local going = t.going[weapon]
	if going and at < going.till and not going.heard then
		going.heard = true -- its hits came first, and paid
		return true
	end
	local paid, arm = paid_throws(t, weapon), t.armed[weapon]
	if paid[1] then
		table.remove(paid, 1)
	elseif weapon == "sticky-bomb" and (t.lapsed or 0) > 0 then
		t.lapsed -= 1 -- it waited longer than AIR, and was paid for
	else
		-- Put away or gone down meanwhile, before their game could tell: this says that it was thrown.
		for _, closed in t.closed do
			if not arm and closed.weapon == weapon and at < closed.till then
				arm = closed.arm
			end
		end
		if not arm or not pay(source, s, weapon, arm) then
			return false
		end
	end
	local duration = BURNS[weapon] or BLAST
	t.going[weapon] = { till = at + math.min(duration, window or duration), heard = true }
	return true
end

-- The game's kinds of explosion. The kind is read from the explosion itself; the weapon named with it is only the oldest
-- throw their game still waits for, which may be another one. So the kind decides, and the name where the kind is unknown.
local BLAST_KINDS = { [0] = "frag-grenade", [1] = "sticky-bomb", [2] = "molotov", [53] = "flash-grenade" }

-- Before the others near it are shown it. Never raised on a server that shares none: then the hits do it alone.
on("explosion", function(from, b)
	if type(b) ~= "table" then
		return
	end
	local name = by_number[b.weapon]
	if not name and b.weapon ~= 0 then
		return -- a launcher, say: no item of this server, and it may make one of these kinds too
	end
	name = BLAST_KINDS[b.kind] or name
	if not name or not Weapons.thrown(name) then
		return
	end
	local s = Core.sessions[from]
	local window = throw_window(tonumber(Config.weaponHashes[name].hash, 16) :: number)
	if s and s.character and burst(from, s, name, window) then
		return
	end
	if Config.weapons.enforce or window then
		return false
	end
end)

if type(net.limit) == "function" then
	net.limit("leonidamp:body:thrown", 5, 1000)
	net.limit("leonidamp:body:stowed", 5, 1000)
	net.limit("leonidamp:body:checked", 5, 1000)
end

-- Their game saw one leave the hand. `id`: which one, so that no word counts twice.
net.on("leonidamp:body:thrown", function(source, id)
	local s = Core.sessions[source]
	if not s or not s.character or type(id) ~= "number" then
		return
	end
	local t, weapon, arm = throws(s), nil, nil
	for name, a in t.armed do
		if a.id == id then
			weapon, arm = name, a
		end
	end
	local closed = t.closed[id]
	if not arm and closed and now() < closed.till then
		weapon, arm = closed.weapon, closed.arm
	end
	if arm and pay(source, s, weapon, arm) then
		table.insert(paid_throws(t, weapon), now() + AIR)
	end
end)

-- The answer to `check`: whether their game can't say yet if that one was thrown. `since`: a number
-- for the time it has been out of the hand.
net.on("leonidamp:body:checked", function(source, id, pending, since)
	local s = Core.sessions[source]
	local asking = s and s.character and throws(s).asking
	if asking and asking.id == id then
		asking.since = type(since) == "number" and since or nil
		asking.pending = pending == true
	end
end)

-- They took something else in the hand, and their game has put it away: not thrown.
net.on("leonidamp:body:stowed", function(source, id)
	local s = Core.sessions[source]
	if not s or not s.character or type(id) ~= "number" or id ~= id then
		return
	end
	local t = throws(s)
	t.closed[id] = nil
	for weapon, arm in t.armed do
		if arm.id == id then
			t.armed[weapon] = nil
			mark(s.character, weapon, false)
			return
		end
	end
end)

-- Who goes down lets go of what they have not thrown. What is in the air stays theirs.
on("player_died", function(p)
	local s = Core.sessions[p.id]
	if not s or not s.character then
		return
	end
	for weapon in table.clone(throws(s).armed) do
		disarm(s, weapon, LATE_DOWN)
		mark(s.character, weapon, false)
		take_back(p.id, { [weapon] = true })
	end
end)

-- What was armed is forgotten with a restart, so it leaves the hand too.
on("resource_stopping", function()
	for source, s in Core.sessions do
		if s.character and next(throws(s).armed) then
			take_back(source, throws(s).armed)
		end
	end
end)

-- Their pockets changed: the weapons taken out that aren't in them any more.
function Weapons.check(c)
	local drawn = c.metadata.weapons
	if type(drawn) ~= "table" or not c.source then
		return
	end
	local s = Core.sessions[c.source]
	local armed = s and s.character == c and throws(s).armed or {}
	local kept, gone = {}, {}
	for weapon in drawn do
		local arm = armed[weapon]
		local there = if arm then Core.inventory.whereIs(c.inventory, arm.name, arm.slot, arm.metadata) ~= nil else owns(c, weapon)
		local list = there and kept or gone
		list[weapon] = true
		if arm and not there then
			disarm(s, weapon)
		end
	end
	if next(gone) then
		Core.characters.setMeta(c, "weapons", kept)
		take_back(c.source, gone)
	end
end

-- Out of their hands, and still in their pockets.
function Weapons.putAway(source: number, weapon: string)
	local s = Core.sessions[source]
	local c = s and s.character
	if not c or not Weapons.drawn(c, weapon) then
		return
	end
	-- With the weapon wheel on, a gun leaves the hand and stays in the wheel.
	if type(select_weapon) == "function" and type(call) == "function" then
		local asked, kept = pcall(call, "leonidamp_arsenal", "inWheel", source, weapon)
		if asked and kept == true then
			return select_weapon(source, "unarmed")
		end
	end
	disarm(s, weapon)
	mark(c, weapon, false)
	take_back(source, { [weapon] = true })
end

-- The character leaves and the player stays: the next one starts with empty hands.
function Weapons.leave(source: number, c)
	if type(c.metadata.weapons) == "table" then
		take_back(source, c.metadata.weapons)
	end
	local s = Core.sessions[source]
	if s then
		s.throws = nil
		s.issuedAtSpawn = nil
	end
end

-- Sweep after the body has loaded, including a reconnect without a previous logout.
-- A saved drawn flag is not a fresh equip. Keep only items drawn during this spawn.
function Weapons.restore(source: number, s)
	local c = s.character
	if not c or s.weaponsRestored == s.spawnId then
		return
	end
	s.weaponsRestored = s.spawnId
	local issued = s.issuedAtSpawn or {}
	s.issuedAtSpawn = nil
	local gone, kept = {}, {}
	for weapon in Config.weaponHashes do
		if issued[weapon] and Weapons.drawn(c, weapon) then
			kept[weapon] = true
		else
			gone[weapon] = true
		end
	end
	take_back(source, gone)
	if type(c.metadata.weapons) == "table" and not Core.same(c.metadata.weapons, kept) then
		Core.characters.setMeta(c, "weapons", kept)
		Core.inventory.refresh(c.inventory)
	end
end

local told = {} -- attacker -> when they were last told

-- An impact veto does not stop other listeners. Sessions uses this same
-- check so a restrained attack cannot start either player's fight timer.
function Weapons.restrainedHit(from, hit)
	if type(hit) ~= "table" then
		return true
	end
	local s = Core.sessions[from]
	if not (s and s.character and s.character.metadata.cuffed) then
		return false
	end
	if hit.kind == "push" and hit.damage == 0 then
		return false
	end
	-- Build 196 reports a vehicle collision with weapon 0. A label alone
	-- is not enough: check the server's current shared seat as well.
	if hit.weapon == 0 and (hit.kind == "vehicle" or hit.kind == "other") then
		local p = player(from)
		if p and type(p.car) == "table" and p.car.driver == true then
			if hit.kind == "vehicle" then
				return false
			end
			-- Other also covers damage to a shared pedestrian.
			local id = type(hit.target) == "table" and hit.target.object
			local target = type(id) == "number" and object(id)
			return not (target and target.kind == "vehicle")
		end
	end
	return true
end

-- Called by the server for every hit on someone else. Keep it quick.
on("impact", function(from, hit)
	if Weapons.restrainedHit(from, hit) then
		return false
	end
	if type(hit.weapon) ~= "number" or hit.weapon == 0 then
		return
	end
	if hit.kind == "vehicle" or hit.kind == "push" then
		return
	end
	local s = Core.sessions[from]
	local name = by_number[hit.weapon]
	local thrown = name ~= nil and Weapons.thrown(name)
	-- Paid for on a server that refuses nothing, too. Having more of them in the pockets is no throw.
	local window = if thrown then throw_window(hit.weapon) else nil
	if thrown and s and s.character and blast(from, s, name, hit.kind, window) then
		return
	end
	if not Config.weapons.enforce and not window then
		return
	end
	if not name then
		if Config.weapons.blockUnknown and hit.kind == "bullet" then
			return false
		end
		return
	end
	local w = Config.weaponHashes[name]
	if not thrown and (not w.lethal or (s and s.character and owns(s.character, name))) then
		return
	end
	local t = now()
	if not told[from] or t - told[from] > 10 then
		told[from] = t
		Core.tell(from, "weapon.blocked", nil, "warning")
		emit("leonidamp:weaponBlocked", from, hit.target and hit.target.player, string.format("%08x", hit.weapon))
	end
	return false
end)

on("player_left", function(p)
	told[p.id] = nil
end)
