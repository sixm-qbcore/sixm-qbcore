-- Server. The doors of the homes in the game. Of "homes".
--
-- The runtime keeps one rule for a door, for everybody and for those who join later: locked, unlocked, or none. It has room for
-- 256 in all. What a home's doors should be is worked out here from who has it; a game is never asked.

local states = {} -- id of a home -> {tenure, open = {[n] = when it locks by itself}}: the doors somebody unlocked
local forced = {} -- id of a home -> until when police or medics hold it open
local raided = {} -- id of a home -> true: it is the police
local applied = {} -- id of a door -> true locked, false unlocked: the rules we have
local shutting = {} -- id of a door -> "swinging": it swings shut first, "shut": it is locked now
local failing = {} -- id of a door -> {since, told}
local dirty = {} -- id of a home -> true: its doors are to be saved
local able = type(LeonidaMP) == "table" and type(LeonidaMP.SetDoorLocked) == "function"
local swings = able and type(LeonidaMP.SetDoorOpen) == "function"
local pending = false

local function relock(): number return if Config.doors.relock > 0 then now() + Config.doors.relock * 60 else math.huge end
local function state_of(home)
	local state = states[home.id]
	if not state or state.tenure ~= home.tenure then
		state = { tenure = home.tenure, open = {} }
		states[home.id] = state
		for n in home.unlocked or {} do state.open[n] = relock() end -- as it was before a restart
	end
	return state
end
-- The door a leaf belongs to.
function Homes.doorOf(home, n: any): number?
	local door = type(n) == "number" and home.doors[n]
	return if door then door.with or n else nil
end

function Homes.isForced(id: number): boolean return (forced[id] or 0) > now() end
-- Of door `n`: true, false, or nil for as the game has it. Without `n`: whether all of them are locked.
function Homes.isLocked(home, n: number?): boolean?
	if home.owner then
		if Homes.isForced(home.id) then return false end
		local open = state_of(home).open
		if n then return open[Homes.doorOf(home, n)] == nil end
		return next(open) == nil
	end
	if Homes.state(home) ~= "free" or Config.doors.free == "game" then return nil end
	return Config.doors.free == "locked"
end

-- Which homes have rules. Every change of a rule sends the whole table to every player (the runtime's way), so only homes
-- with somebody near have them, and one that has them keeps them until everybody is clearly away.
local ROUND = 2 -- seconds between two looks at everybody
local COME, GO = 50, 100 -- metres from a door at which its home gets rules, and loses them; further ahead of whoever is fast
local DUE = 20 -- metres at which a home has to have them, when there isn't room for all
local AHEAD = 100 -- metres ahead of the fastest
local CELL = GO + AHEAD
local LEAST = 0.4 -- seconds between two looks, however many ask for one
local cells = {} -- square -> {[id of a home] = true}: near which doors a square is
local places = {} -- id of a home -> its squares
local kept = {} -- id of a home -> true: its doors have rules
local again = {} -- id of a home -> true: something of it didn't work yet
local ruled = {} -- id of a door -> id of the home that gave it its rule
local looked, looking = -math.huge, false
local full = false -- there isn't room for all that are near

local function square(x: number, y: number): string return `{x // CELL + 0}:{y // CELL + 0}` end -- + 0: no "-0"
local function indexed(id: number)
	for _, key in places[id] or {} do
		cells[key][id] = nil
		if next(cells[key]) == nil then cells[key] = nil end
	end
	places[id] = nil
	local home = Homes.get(id)
	if not home then return end
	local list, seen = {}, {}
	for _, door in home.doors do
		for x = -1, 1 do
			for y = -1, 1 do
				local key = square(door.x + x * CELL, door.y + y * CELL)
				if seen[key] then continue end
				seen[key] = true
				cells[key] = cells[key] or {}
				cells[key][id] = true
				table.insert(list, key)
			end
		end
	end
	places[id] = list
end
local function apart(home, pos): number
	local least = math.huge
	for _, door in home.doors do least = math.min(least, LM.sdk.distance(pos, door)) end
	return least
end

-- How far they get until the look after the next, by how far they came since the last.
local seen = {} -- player number -> {pos, at, ahead}
local function ahead_of(who, pos): number
	local was = seen[who.id]
	if was and now() - was.at < 1 then return was.ahead end
	local ahead = if was then math.min(AHEAD, LM.sdk.distance(pos, was.pos) / (now() - was.at) * ROUND * 1.5) else 0
	seen[who.id] = { pos = pos, at = now(), ahead = ahead }
	return ahead
end
LM.lifecycle.listen("player_left", function(who) seen[who.id] = nil end)

-- {[id] = true}: those with somebody near or on the way, or as many of them as there is room for. Then one that has rules
-- gives way only to one where somebody is about to be.
local function chosen()
	local near, total, people = {}, 0, {}
	for _, who in players() do
		local pos = who.zone == 0 and who.pos
		if not pos then continue end
		local ahead, here = ahead_of(who, pos), cells[square(pos.x, pos.y)]
		if not here then continue end
		table.insert(people, { pos = pos, here = here, ahead = ahead })
		for id in here do
			if near[id] then continue end
			local home = Homes.get(id)
			if home and Homes.isLocked(home) ~= nil and apart(home, pos) - ahead <= (if kept[id] then GO else COME) then
				near[id] = true
				total += #home.doors
			end
		end
	end
	local most = math.clamp(math.floor(Config.doors.most), 0, 256)
	full = total > most
	if not full then return near end
	local far, list = {}, {}
	for _, one in people do
		for id in one.here do
			if near[id] then far[id] = math.min(far[id] or math.huge, apart(Homes.get(id), one.pos) - one.ahead) end
		end
	end
	for id, away in far do
		table.insert(list, { id = id, far = away, class = if away <= DUE then 1 elseif kept[id] then 2 else 3 })
	end
	table.sort(list, function(a, b)
		if a.class ~= b.class then return a.class < b.class end
		return if a.far ~= b.far then a.far < b.far else a.id < b.id
	end)
	local fit, n = {}, 0
	for _, one in list do
		n += #Homes.get(one.id).doors
		if n > most then break end
		fit[one.id] = true
	end
	return fit
end

local function set(id: string, value: boolean?): boolean
	local ok, problem = pcall(LeonidaMP.SetDoorLocked, id, value)
	if ok then
		applied[id], failing[id] = value, nil
		return true
	end
	-- Right after a restart the copy before this one still has them. Later it is another resource, a full list, or a
	-- server without empty_world.
	local f = failing[id] or { since = now(), told = false }
	failing[id] = f
	if not f.told and now() - f.since > 5 then
		f.told = true
		print(`door {id} can't be {if value then "locked" else "unlocked"}: {problem}`)
	end
	return false
end

-- The rules that homes no longer give go first, so that there is room, then those they do.
local apply
function apply(ids)
	if not able or not Homes.ready() then return end
	local wanted = {}
	for id in ids do
		again[id] = nil
		local home = Homes.get(id)
		wanted[id] = {}
		for n, door in if home and kept[id] then home.doors else {} do wanted[id][door.id] = Homes.isLocked(home, n) end
	end
	for door, id in table.clone(ruled) do
		if ids[id] and wanted[id][door] == nil then
			if set(door, nil) then ruled[door] = nil else again[id] = true end
		end
	end
	for id, doors in wanted do
		for door, locked in doors do
			if applied[door] == locked then
				ruled[door] = id
				continue
			end
			if locked and applied[door] == false and swings then
				-- One that stands open swings shut first. What is wanted a moment later counts, not what was wanted now.
				if not shutting[door] and pcall(LeonidaMP.SetDoorOpen, door, 0) then
					shutting[door] = "swinging"
					LM.lifecycle.after(700, function()
						shutting[door] = "shut"
						apply({ [id] = true })
						shutting[door] = nil
						pcall(LeonidaMP.SetDoorOpen, door, nil)
					end)
				end
				if shutting[door] == "swinging" then continue end
			end
			if set(door, locked) then ruled[door] = id else again[id] = true end
		end
	end
end
local function look()
	if not able or not Homes.ready() then return end
	looked = now()
	local before, changes = kept, {}
	kept = chosen()
	for id in before do changes[id] = not kept[id] or nil end
	for id in kept do
		if not before[id] then changes[id] = true end
	end
	if next(changes) ~= nil then apply(changes) end
end
local function look_soon()
	if looking then return end
	looking = true
	LM.lifecycle.after(math.max(0, math.ceil((looked + LEAST - now()) * 1000)), function()
		looking = false
		look()
	end)
end
-- Somebody is new near this home, `far` metres away. When that is close, by a teleport, it doesn't wait for the next round.
function Homes.doorsNear(id: number, far: number)
	if far <= (if full then DUE else COME) and not kept[id] then look_soon() end
end

-- What changed at one home is looked at there alone. Several changes at one moment are one look. `far`: also where it is, or
-- whether its doors have a rule at all.
local waiting = {} -- id of a home -> true
function Homes.applyDoors(id: number, far: boolean)
	waiting[id] = true
	if far and Homes.ready() then
		indexed(id)
		look_soon()
	elseif not kept[id] then
		look_soon()
	end
	if pending then return end
	pending = true
	LM.lifecycle.after(0, function()
		pending = false
		local ids = waiting
		waiting = {}
		apply(ids)
	end)
end

-- Rights and place are the caller's to check. `n`: one door, nil: all of them.
function Homes.setLocked(id: number, on_: boolean, n: number?)
	local home = Homes.get(id)
	if not home or not home.owner then return end
	local open = state_of(home).open
	for i, door in home.doors do
		if not door.with and (n == nil or Homes.doorOf(home, n) == i) then open[i] = if on_ then nil else relock() end
	end
	dirty[id] = true
	Homes.changed(id, "near")
end
-- Whether the police hold it open: only then may they search.
function Homes.isRaided(id: number): boolean return Homes.isForced(id) and raided[id] == true end
function Homes.force(id: number, seconds: number, raid: boolean)
	forced[id], raided[id] = now() + seconds, raid or nil
	Homes.changed(id, "near")
end

-- Staff look which door it is: it swings open for two seconds. Its rule for the lock comes back after it.
local testing = {}
function Homes.testDoor(p, id: any)
	if not Homes.staff(p) then return nil, "not_allowed" end
	if type(id) ~= "string" or #id ~= 16 or not id:match("^%x+$") or id == "0000000000000000" then return nil, "bad_doors" end
	id = id:lower()
	if not swings then return nil, "no_doors" end
	if testing[id] then return nil, "slow" end
	local before = applied[id]
	if not pcall(LeonidaMP.SetDoorLocked, id, false) or not pcall(LeonidaMP.SetDoorOpen, id, 1) then
		pcall(LeonidaMP.SetDoorLocked, id, before)
		return nil, "no_doors"
	end
	testing[id] = true
	LM.lifecycle.after(2000, function()
		testing[id] = nil
		pcall(LeonidaMP.SetDoorOpen, id, 0)
		LM.lifecycle.after(700, function()
			if testing[id] then return end
			pcall(LeonidaMP.SetDoorOpen, id, nil)
			pcall(LeonidaMP.SetDoorLocked, id, applied[id])
		end)
	end)
	return true
end

local function fresh(id: number)
	states[id], forced[id], dirty[id] = nil, nil, nil
	Homes.changed(id, "near")
end
Homes.hook("released", function(id) fresh(id) end)
Homes.hook("taken", function(home) fresh(home.id) end)
Homes.hook("removed", function(id) fresh(id) end)

LM.lifecycle.every(1000, function()
	for id, state in states do
		for n, till in table.clone(state.open) do
			if now() >= till then
				state.open[n], dirty[id] = nil, true
				Homes.changed(id, "near")
			end
		end
	end
	for id, till in table.clone(forced) do
		if now() >= till then
			forced[id] = nil
			Homes.changed(id, "near")
		end
	end
	-- Saved together, at most once a second for each home.
	for id in table.clone(dirty) do
		dirty[id] = nil
		local home = Homes.get(id)
		if not home or not home.owner then continue end
		local list = {}
		for n in state_of(home).open do table.insert(list, n) end
		LM.events.thread(function()
			if not Homes.keepDoors(id, list) then dirty[id] = true end
		end)
	end
	if now() - looked >= ROUND then look() end
	if next(again) ~= nil then apply(table.clone(again)) end
end)
Homes.hook("ready", function()
	if not able then print("this server has no rules for doors: the doors of homes can't be locked") end
	for id in Homes.all() do indexed(id) end
	look()
end)
