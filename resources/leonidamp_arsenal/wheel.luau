-- The guns in the pockets in the game's own weapon wheel (Config.wheel). The server says which ones belong there; the
-- player's game says which of them it lacks, and gets them one at a time from the core, which tracks them like any
-- weapon taken out. A game that claims to lack one gets nothing that isn't in the pockets already.
-- Server and game both need what came after build 196: weapons handed over without coming to the hand.

if Config.wheel ~= true then
	return
elseif type(select_weapon) ~= "function" then
	return print("the weapon wheel needs a newer LeonidaMP server: weapons come to the hand from the pockets only")
end

local GIVING = 3.5 -- seconds: their game takes one request at a time, and settles it within 3
local hands = Arsenal.hands

-- An updated server may still run the `weapons` resource it was installed with, whose players' games would draw every gun
-- they are handed. The one that knows better answers each `set_ammo`, also about nobody: with that nothing is changed.
local knows, asked = false, 0
LM.lifecycle.listen("weapons:ammo", function(id, hash)
	knows = knows or (id == 0 and hash == "1")
end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	if name == "weapons" then
		knows, asked = false, 0
	end
end)
local function probe()
	if not knows and type(set_ammo) == "function" then
		asked += 1
		set_ammo(0, "1", 0)
		if asked == 4 then
			print("the weapon wheel waits for a newer `weapons` resource: replace this server's folder with the one of the server's release")
		end
	end
end
LM.lifecycle.listen("resource_started", probe)

local held = {} -- what falls to the ground when another weapon comes
for _, hash in Config.handheld do
	table.insert(held, hash)
end

-- hash -> whether the core has given it already. False: hands off, whatever is on the body (in jail, or not possible).
local function belongs(s)
	local p = s.p
	if not knows or p:getMeta("leonidamp_jail") then
		return false
	end
	local out, given = {}, p:getMeta("weapons")
	for _, gun in Arsenal.order do
		if Arsenal.onPlatform(gun.weapon) and Arsenal.pocketed(p, gun.weapon) then
			out[gun.hash] = type(given) == "table" and given[gun.weapon] == true
		end
	end
	return out
end

local function tell(s)
	local list = belongs(s)
	local lines = {}
	for hash, given in list or {} do
		table.insert(lines, hash .. tostring(given))
	end
	table.sort(lines)
	local key = list and "=" .. table.concat(lines, ",") or "off"
	s.wheel = list
	if key ~= s.wheelTold then
		s.wheelTold = key
		LM.network.send(s.p.source, "leonidamp:arsenal:wheel", list, held)
	end
end

local function tell_player(p)
	local s = p.source and hands[p.source]
	if s and s.p == p then
		tell(s)
	end
end
LM.events.on("playerLoaded", tell_player)
LM.events.on("playerUpdated", tell_player)
-- The platform's list of weapons may change, and a game whose scripts started again asks with `joined`.
LM.lifecycle.every(5000, function()
	probe()
	for _, s in hands do
		tell(s)
	end
end)
LM.network.listen("leonidamp:arsenal:joined", function(source)
	local s = hands[source]
	if s then
		s.wheelTold = nil
		tell(s)
	end
end)

local function free(p): boolean
	local who = p.source and player(p.source)
	return who ~= nil and who.pos ~= nil and type(who.car) ~= "table" and not p:getMeta("isDead") and not p:getMeta("cuffed")
end

if type(net.limit) == "function" then
	LM.network.limit("leonidamp:arsenal:lacking", 4, 2000)
end
-- Every gun their game lacks, or has without our knowing. The first of them is given now.
LM.network.listen("leonidamp:arsenal:lacking", function(source, list)
	local s = hands[source]
	if not s or type(list) ~= "table" then
		return
	end
	s.wheelAble = true
	if now() < (s.giving or 0) or s.deal or s.busy or not free(s.p) then
		return
	end
	tell(s)
	local lacking, first = {}, nil
	for i = 1, math.min(#list, 60) do
		local gun = type(list[i]) == "string" and #list[i] == 8 and Arsenal.byHash[tonumber(list[i], 16)]
		if gun and s.wheel and s.wheel[gun.hash] ~= nil then
			lacking[gun] = true
			first = first or gun
		end
	end
	if not first then
		return
	end
	if LM.core.stowWeapon(source, first.weapon) ~= true then
		return
	end
	s.giving = now() + GIVING
	LM.network.send(source, "leonidamp:arsenal:stowed", first.hash)
	local kind = first.ammo
	if kind then
		-- Guns of one kind share their rounds. With another of them on the body the rounds are there and counted;
		-- with none, the game starts from its own number and what was saved goes back in.
		local shared = false
		for _, other in Arsenal.order do
			if other ~= first and other.ammo == kind and s.wheel[other.hash] == true and not lacking[other] then
				shared = true
			end
		end
		if not shared then
			s.seen[kind] = nil
		end
		Arsenal.count(s, first, true)
	end
end)

-- For the core: whether this weapon only leaves the hand when it is put away.
provide("inWheel", function(source, weapon)
	local s, gun = hands[source], type(weapon) == "string" and Arsenal.byWeapon[weapon]
	return s ~= nil and s.wheelAble == true and gun ~= nil and gun ~= false and type(s.wheel) == "table" and s.wheel[gun.hash] == true
end)
