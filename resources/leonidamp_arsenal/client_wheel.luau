-- The game's own weapon wheel, kept as the server says (wheel.luau): this game knows what it carries, and asks for what
-- it lacks. `weapon.carried` came with the way to hand a weapon over without drawing it. Without it nothing is asked.
if type(weapon) ~= "table" or type(weapon.carried) ~= "function" or type(weapon.current) ~= "function" then
	return
end

local BARE = 0x5595784f
local TRIES = 3 -- the game may refuse one: it takes only so many of a kind

local list = nil -- gun -> {hash, given}: what belongs in the wheel; nil: leave it alone
local falls = {} -- guns and tools that drop to the ground when another weapon comes
local tries = {} -- gun -> how often it was given and didn't come
local lately = {} -- gun -> when it was given
local due = 0

local blocked = false
local function keep_wheel_shut(on: boolean)
	if blocked ~= on and type(input) == "table" and type(input.block) == "function" and pcall(input.block, "wheel", on, "arsenal wheel") then
		blocked = on
	end
end

local function forget()
	table.clear(tries)
	table.clear(lately)
	due = now() + 2
end

LM.network.listen("leonidamp:arsenal:wheel", function(wanted, dropping)
	local before = list
	list = nil
	if type(wanted) ~= "table" then
		return
	end
	list = {}
	for hash, given in wanted do
		local gun = Arsenal.number(hash)
		if gun then
			list[gun] = { hash = hash, given = given == true }
		end
	end
	table.clear(falls)
	for _, hash in type(dropping) == "table" and dropping or {} do
		local gun = Arsenal.number(hash)
		if gun then
			falls[gun] = true
		end
	end
	-- Other pockets: there may be room now for one that was refused.
	for gun in before or {} do
		if not list[gun] then
			return table.clear(tries)
		end
	end
	if not before then
		forget()
	end
end)
LM.network.listen("leonidamp:arsenal:reset", function(down)
	if down ~= true then
		list = nil
	end
	forget()
end)
LM.network.listen("leonidamp:client:placed", forget)
LM.network.listen("leonidamp:arsenal:stowed", function(hash)
	local gun = Arsenal.number(hash)
	if gun then
		tries[gun] = (tries[gun] or 0) + 1
		lately[gun] = now()
		due = now() + 4 -- one at a time, and this one needs up to 3
	end
end)

LM.lifecycle.every(500, function()
	local hand = Arsenal.held()
	keep_wheel_shut(list ~= nil and hand ~= nil and falls[hand] == true)
	if not list or not hand or now() < due then
		return
	end
	local called, carried = pcall(weapon.carried)
	if not called or type(carried) ~= "table" then
		return
	end
	local on = {}
	for _, hash in carried do
		local gun = Arsenal.number(hash)
		if gun then
			on[gun] = true
		end
	end
	-- One that left the pockets while it was still on its way: the core took it back before it came.
	for gun, at in table.clone(lately) do
		if now() - at > 15 then
			lately[gun] = nil
		elseif not list[gun] and on[gun] then
			lately[gun] = nil
			Arsenal.take(string.format("%08x", gun), 0)
		end
	end
	-- Not over something that would fall to the ground, nor while something is about to be thrown.
	if hand ~= BARE and not list[hand] then
		return
	end
	local lacking = {}
	for gun, line in list do
		if (not on[gun] or not line.given) and (tries[gun] or 0) < TRIES then
			table.insert(lacking, line.hash)
		elseif on[gun] then
			tries[gun] = nil
		end
	end
	if #lacking > 0 then
		table.sort(lacking)
		due = now() + 2
		LM.network.send("leonidamp:arsenal:lacking", lacking)
	end
end)
LM.lifecycle.listen("resource_stopping", function()
	keep_wheel_shut(false)
end)
