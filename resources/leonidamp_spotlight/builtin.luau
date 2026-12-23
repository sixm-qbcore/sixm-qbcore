-- What comes with Focus: the places, vehicles and people other resources of ours already serve. A line is there only
-- while its owner runs, and does what its owner's own prompt or command does, with the owner's own checks.

local word = Focus.word
local gone = {} -- resources that are stopping: they still answer at that moment

local function running(name: string): boolean
	local _, why = call(name, "leonidamp_is_it_there")
	return not gone[name] and not (type(why) == "string" and why:find("is not running", 1, true))
end

local function run(source: number, ...)
	LM.network.send(source, "leonidamp_spotlight:run", ...)
end

local mine = {} -- id -> what it was added as
-- Adds, changes or takes away one of our own things, and does nothing when it is there as it should be.
local function settle(id: string, mark: string?, make)
	if mine[id] == mark then
		return
	end
	mine[id] = mark
	if not mark then
		Register.remove(resource, id)
		return
	end
	local spec = make()
	spec.id = id
	local ok, why = Register.add(resource, spec)
	if not ok then
		mine[id] = nil
		print(`{id}: {why}`)
	end
end

---------------------------------------------------------------------------
-- Places
---------------------------------------------------------------------------

-- Every place with a key has a line: the words of its prompt, a picture by what its type and its mark on the map are
-- called. The first that fits; a resource of anybody's needs nothing for it.
local PICTURES = {
	{ "atm", "cash" }, { "bank", "bank" }, { "impound", "lock" }, { "garage", "car" }, { "fleet", "car" }, { "taxi", "car" }, { "dealer", "car" },
	{ "vehicle", "car" }, { "heist", "mask" }, { "buyer", "ring" }, { "collector", "ring" }, { "peddler", "leaf" }, { "farm", "leaf" }, { "cloth", "shirt" }, { "barber", "person" },
	{ "fuel", "fuel" }, { "gas", "fuel" }, { "fish", "fish" }, { "repair", "tool" }, { "mechanic", "tool" }, { "craft", "toolbox" }, { "school", "id" },
	{ "armoury", "bag" }, { "deliver", "parcel" }, { "hospital", "medkit" }, { "medical", "medkit" }, { "casino", "star" }, { "home", "home" }, { "jail", "lock" },
	{ "duty", "clock" }, { "job", "work" }, { "office", "work" }, { "food", "food" }, { "shop", "shop" }, { "store", "shop" }, { "market", "shop" },
}
local function picture(place): string
	-- What it is called counts before what stands on the map.
	for _, name in { place.type, place.kind.icon or "" } do
		for _, one in PICTURES do
			if name:lower():find(one[1], 1, true) then
				return one[2]
			end
		end
	end
	return "pin"
end

local function place_spec(place)
	local data, kind = place.data or {}, place.kind
	local stand = Focus.point(data.pedAt) -- a clerk an admin put behind the counter
	local radius = math.clamp(tonumber(data.radius) or kind.radius, 0.5, 50)
	local function may(source: number): boolean
		local p, who = LM.player(source), player(source)
		return p ~= nil and who ~= nil and who.pos ~= nil and (not data.job or data.job == p.job.name)
			and (not data.gang or data.gang == p.gang.name) and Focus.gap(who.pos, place) <= radius + 3
	end
	return {
		kind = "zone", at = stand or place, radius = 1.2, distance = math.clamp(radius + 1, 2, 6), title = Focus.short(place.label, 40),
		bucket = 0, -- the core serves its places there only
		options = { { id = "use", label = Focus.short(kind.prompt, 60) or Focus.short(place.label, 60) or word("thing"), icon = picture(place),
			when = if data.job or data.gang or stand then may else nil } },
		-- As if they had pressed the key there: the core checks the rest.
		handler = function(source)
			run(source, "place", place.id)
		end,
	}
end

local function places()
	local wanted, runs, own = {}, {}, {}
	for _, place in LM.core.getPlaces(nil, true) or {} do
		local kind = place.kind
		if not kind or kind.hidden or kind.mapOnly or Config.hide[place.type] then
			continue
		end
		local owner = kind.resource
		if runs[owner] == nil then
			runs[owner], own[owner] = running(owner), Register.spots(owner)
		end
		local taken = not runs[owner]
		for _, at in own[owner] do
			taken = taken or Focus.gap(at, place) < 1 -- its owner has a line there by itself
		end
		if taken then
			continue
		end
		local id, data = "place:" .. place.id, place.data or {}
		local at = data.pedAt or place
		wanted[id] = true
		settle(id, table.concat({ place.type, tostring(kind.prompt), tostring(kind.icon), tostring(kind.radius), tostring(place.label), place.x, place.y, place.z,
			tostring(at.x), tostring(at.y), tostring(at.z), tostring(data.radius), tostring(data.job), tostring(data.gang) }, "|"), function()
			return place_spec(place)
		end)
	end
	for id in table.clone(mine) do
		if id:sub(1, 6) == "place:" and not wanted[id] then
			settle(id, nil)
		end
	end
end

---------------------------------------------------------------------------
-- Cash machines of the game, vehicles
---------------------------------------------------------------------------

local function offered(owner: string, export: string): boolean
	local _, why = call(owner, export, -1) -- nobody has that number: nothing happens
	return not gone[owner] and not (type(why) == "string" and (why:find("is not running", 1, true) or why:find(" provides no ", 1, true)))
end

local function machines()
	local on = not Config.hide.machine and offered("leonidamp_banking", "useMachine")
	for i, model in Config.machines do
		settle("machine:" .. i, if on then word("machine") else nil, function()
			return {
				kind = "model", model = model, distance = 2, title = word("machine"), bucket = 0,
				options = { { id = "use", label = word("useMachine"), icon = "cash" } },
				handler = function(source, e)
					call("leonidamp_banking", "useMachine", source, e.what.x, e.what.y, e.what.z)
				end,
			}
		end)
	end
end

local function vehicles()
	settle("rear", if not Config.hide.rear and offered("leonidamp_carstorage", "openRear") then word("rear") else nil, function()
		return {
			kind = "vehicle", distance = 3, title = word("vehicle"), options = { { id = "open", label = word("rear"), icon = "car" } },
			handler = function(source, e)
				call("leonidamp_carstorage", "openRear", source, e.what.vehicle)
			end,
		}
	end)
	settle("keys", if not Config.hide.keys and offered("leonidamp_keys", "manage") then word("keys") else nil, function()
		return {
			kind = "vehicle", distance = 3, title = word("vehicle"),
			options = { { id = "manage", label = word("keys"), icon = "key", when = function(source, e)
				local p = LM.player(source)
				local has, _, owner = call("leonidamp_keys", "hasKey", source, e.what.vehicle)
				return p ~= nil and has == true and owner == p.citizenid
			end } },
			handler = function(source, e)
				call("leonidamp_keys", "manage", source, e.what.vehicle)
			end,
		}
	end)
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

-- What quickmenu and the radial menu do with whoever is nearest, here with whom the player looks at. `type`: only for
-- people on duty in a job of that type. `fits`: whether it makes sense for them now.
local function cuffed(t) return t.metadata.cuffed and t.metadata.cuffed ~= "rope" end
local PEOPLE = {
	{ id = "givecash", owner = "leonidamp_core", icon = "cash", amount = true },
	{ id = "untie", owner = "leonidamp_rope", icon = "split", fits = function(t) return t.metadata.cuffed == "rope" end },
	{ id = "cuff", owner = "leonidamp_jobs", icon = "cuffs", type = "law", fits = function(t) return not t.metadata.cuffed end },
	{ id = "uncuff", owner = "leonidamp_jobs", icon = "key", type = "law", fits = cuffed },
	{ id = "lead", owner = "leonidamp_jobs", icon = "person", type = "law", fits = cuffed },
	{ id = "putin", owner = "leonidamp_jobs", icon = "car", type = "law", fits = cuffed },
	{ id = "takeout", owner = "leonidamp_jobs", icon = "person", type = "law", fits = function(t)
		local who = player(t.source)
		return who ~= nil and type(who.car) == "table"
	end },
	{ id = "search", owner = "leonidamp_jobs", icon = "search", type = "law" },
	{ id = "fine", owner = "leonidamp_jobs", icon = "paper", type = "law", amount = true },
	{ id = "licence", owner = "leonidamp_jobs", icon = "id", type = "law", minGrade = 1, licence = true },
	{ id = "rescue", owner = "leonidamp_jobs", icon = "heart", type = "medical", fits = function(t) return t.metadata.isDead == true end },
	{ id = "treat", owner = "leonidamp_jobs", icon = "bandage", type = "medical", fits = function(t) return not t.metadata.isDead end },
}

local function allowed(line, p, t): boolean
	return p ~= nil and t ~= nil and t.source ~= nil and Focus.blocked(p.metadata) == nil
		and (line.type == nil or (p.job.onDuty == true and p.job.type == line.type and p.job.grade.level >= (line.minGrade or 0)))
		and (line.fits == nil or line.fits(t) == true)
end

-- What has to be asked first: more words of the command, or nil when they change their mind.
local function details(line, p, t): (any, any)
	if line.amount then
		local most = if line.id == "givecash" then p:getMoney("cash") else 1000000
		local form = most >= 1 and LM.ui.input(p, { title = word(line.id), fields = {
			{ name = "amount", type = "number", label = word("amount"), required = true, min = 1, max = most },
		} })
		if form and LM.ui.confirm(p, word(line.id), word("sure", { what = t.fullname, amount = LM.currency(form.amount) })) then
			return form.amount
		end
		return nil
	end
	local way = LM.ui.menu(p, { title = word("licence"), items = { { label = word("give"), value = "give" }, { label = word("revoke"), value = "remove" } } })
	local list = {}
	for i, kind in { "driver", "bike", "truck", "weapon" } do
		list[i] = { label = word(kind), value = kind }
	end
	local kind = way and LM.ui.menu(p, { title = word("which"), items = list })
	if kind then
		return way, kind
	end
	return nil
end

local function start(line, source: number, target: number)
	local p, t = LM.player(source), LM.player(target)
	local first, second = nil, nil
	if line.amount or line.licence then
		first, second = details(line, p, t)
		-- That took a while: the same two, still close and still allowed.
		if not first or LM.player(source) ~= p or LM.player(target) ~= t or not allowed(line, p, t) or not LM.character.isNear(p, t, 5) then
			return
		end
	end
	run(source, "person", line.id, t.citizenid, first, second)
end

local function people()
	local there = {}
	for _, c in commands() do
		there[c.resource .. "/" .. c.name] = true
	end
	for _, line in PEOPLE do
		-- Not when its owner's config calls the command something else.
		local on = not Config.hide[line.id] and not gone[line.owner] and there[line.owner .. "/" .. Focus.COMMANDS[line.id]]
		settle(line.id, if on then word(line.id) else nil, function()
			return {
				kind = "player", distance = 2.5, title = word("person"),
				options = { { id = line.id, label = word(line.id), icon = line.icon, when = if line.type or line.fits then function(source, e)
					return allowed(line, LM.player(source), LM.player(e.what.player))
				end else nil } },
				handler = function(source, e)
					LM.events.thread(start, line, source, e.what.player)
				end,
			}
		end)
	end
end

---------------------------------------------------------------------------
-- Homes: medics at a locked door
---------------------------------------------------------------------------

-- All other lines of a home are its own game script's. That somebody lies behind the door only the servers know, so this
-- one comes from here: at the first door, while it is locked and they are down inside. The home checks it all again.
local HOMES = "leonidamp_residence"
local function rescues()
	local wanted = {}
	for _, p in if Config.hide.homerescue or gone[HOMES] then {} else LM.players.getPlayers() do
		local id = if p.metadata.isDead then call(HOMES, "homeAt", p.source) else nil
		local home = if type(id) == "number" and not wanted["rescue:" .. id] then call(HOMES, "homeInfo", id) else nil
		if type(home) ~= "table" or home.locked ~= true or (home.state ~= "owned" and home.state ~= "rented") then
			continue
		end
		wanted["rescue:" .. id] = true
		settle("rescue:" .. id, table.concat({ tostring(home.name), home.x, home.y, home.z }, "|"), function()
			return {
				kind = "zone", at = { x = home.x, y = home.y, z = home.z }, radius = 1, distance = 2.5, title = Focus.short(home.name, 40), bucket = 0,
				options = { { id = "open", label = word("homerescue"), icon = "heart", when = function(source)
					local who = LM.player(source)
					return who ~= nil and who.job.onDuty == true and who.job.type == "medical" and call(HOMES, "mayEnter", source, id) ~= true
				end } },
				handler = function(source)
					local who = LM.player(source)
					local taken = who and call(HOMES, "phoneAsk", source, who.citizenid, "act", { action = "rescue", id = id, args = {} }, function(ok, _, words)
						if ok == nil and LM.player(source) == who then
							LM.ui.notify(who, Focus.short(words, 200) or word("failed"), "warning")
						end
					end)
					if who and taken ~= true then
						LM.ui.notify(who, word("failed"), "warning")
					end
				end,
			}
		end)
	end
	for id in table.clone(mine) do
		if id:sub(1, 7) == "rescue:" and not wanted[id] then
			settle(id, nil)
		end
	end
end
LM.lifecycle.every(2000, function()
	if LM.ready() then
		rescues()
	end
end)

---------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------

local planned = false
local function again()
	if planned then
		return
	end
	planned = true
	LM.lifecycle.after(300, function()
		planned = false
		if LM.ready() then
			places() machines() vehicles() people() rescues()
		end
	end)
end

LM.events.on("ready", again)
LM.lifecycle.listen("leonidamp:placesChanged", again)
Register.spotsChanged = again
LM.lifecycle.listen("other_resource_started", function(name)
	gone[name] = nil
	again()
end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	gone[name] = true
	if LM.ready() then
		places() machines() vehicles() people() rescues()
	end
end)
