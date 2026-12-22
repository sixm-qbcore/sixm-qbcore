-- Looks for resources that must not run beside LeonidaMP, and for commands two resources share. It writes in the server's
-- log and changes nothing, unless Config.stop names the resource.

local PREFIX = "leonidamp_"

-- The other roleplay framework, on the same server. What runs can't be listed, so the resources we know of are asked for
-- one by one when this starts. Later ones say their name themselves.
local FRAMEWORKS = {
	{ start = "sixm_", why = "it is from the other roleplay framework, with characters, money and items of its own",
		names = "academy angler bank billboard bugtracker business character chat clothing comms core courier emergency emotes fuel garage helpdesk homes hud id interiors inventory keys luck motors repair shops spots ui weapons" },
	{ start = "qb-", why = "it is from the other roleplay framework, with characters, money and items of its own", names = "core" },
}

local ignored, stops = {}, {}
for _, name in Config.ignore do
	ignored[name] = true
end
for _, name in Config.stop do
	stops[name] = true
end

local found, count = {}, 0 -- key -> {kind, name, why}: what is wrong now, each said once

-- One that runs answers a call to an export it doesn't have in another way than one that doesn't.
local function running(name: string): boolean
	if type(call) ~= "function" then
		return false
	end
	local _, why = call(name, "leonidamp_is_it_there")
	return not (type(why) == "string" and why:find("is not running", 1, true))
end

-- Why this resource must not run here, or nil. `partner`: LeonidaMP's own of the same kind, if it runs.
local function judge(name: string): (string?, string?)
	if name == resource or name:sub(1, #PREFIX) == PREFIX or ignored[name] then
		return nil
	end
	local stock = Config.stock[name]
	if stock then
		if stock.beside and not running(stock.beside) then
			return nil
		end
		return stock.why, stock.beside
	end
	for _, f in FRAMEWORKS do
		if name:sub(1, #f.start) == f.start then
			local ours = PREFIX .. name:sub(#f.start + 1)
			return f.why, running(ours) and ours or nil
		end
	end
	return nil
end

local function note(key: string, entry, line: string)
	if not found[key] then
		found[key] = entry
		count += 1
		print(line)
	end
end

local function forget(key: string)
	if found[key] then
		found[key] = nil
		count -= 1
	end
end

local function look_at(name: string)
	local why, partner = judge(name)
	if not why then
		return forget("resource/" .. name)
	end
	local does = partner and ` {partner} does this here.` or ""
	if stops[name] and name:match("^[%w_%-]+$") then
		forget("resource/" .. name)
		print(`stopped {name}: {why}.{does} It starts again with the server: put autostart = false in its resource.toml.`)
		execute("stop " .. name)
		return
	end
	note("resource/" .. name, { kind = "resource", name = name, why = why, partner = partner },
		`WARNING: {name} runs beside LeonidaMP: {why}.{does} Put autostart = false in its resource.toml and type: stop {name}`)
end

-- The platform gives a command to the first resource that has it, in the order of their names. The others wait in vain.
local function look_at_commands(list)
	local owners, now_shared = {}, {}
	for _, c in list do
		if type(c.name) == "string" and type(c.resource) == "string" then
			local name = c.name:lower()
			owners[name] = owners[name] or {}
			owners[name][c.resource] = true
		end
	end
	for name, by in owners do
		local who = {}
		for r in by do
			table.insert(who, r)
		end
		table.sort(who)
		local names = table.concat(who, ", ")
		if #who > 1 and not ignored[name] and Config.settled[name] ~= names then
			local key = `command/{name}/{names}`
			now_shared[key] = true
			note(key, { kind = "command", name = name, why = names },
				`WARNING: /{name} belongs to more than one resource: {names}. Only {who[1]} gets it. Rename it in one, or stop one`)
		end
	end
	for key, entry in table.clone(found) do
		if entry.kind == "command" and not now_shared[key] then
			forget(key)
		end
	end
end

-- `first`: also ask for the names we know of the other framework. Once is enough: what starts later is announced.
local function look(first: boolean?)
	local ok, list = pcall(commands)
	list = ok and type(list) == "table" and list or {}
	local here, ask = {}, {}
	-- Who has a command runs. One we don't know by name shows this way.
	for _, c in list do
		if type(c.resource) == "string" then
			here[c.resource] = true
		end
	end
	for name in Config.stock do
		ask[name] = true
	end
	for _, entry in found do
		if entry.kind == "resource" then
			ask[entry.name] = true
		end
	end
	for _, f in first and FRAMEWORKS or {} do
		for _, short in f.names:split(" ") do
			ask[f.start .. short] = true
		end
	end
	for name in ask do
		if not here[name] and running(name) then
			here[name] = true
		end
	end
	for name in ask do
		if not here[name] then
			forget("resource/" .. name)
		end
	end
	for name in here do
		look_at(name)
	end
	look_at_commands(list)
end

local ready = false
local due = false
-- Not for each of forty resources that start together.
local function look_soon()
	if due then
		return
	end
	due = true
	LM.lifecycle.after(1000, function()
		due = false
		look()
	end)
end

LM.lifecycle.listen("resource_started", function()
	-- By then the others of the same start run as well.
	LM.lifecycle.after(3000, function()
		ready = true
		look(true)
		if count == 0 then
			print("nothing here works against LeonidaMP")
		end
	end)
end)
LM.lifecycle.listen("other_resource_started", function(name)
	if ready then
		if type(name) == "string" then
			look_at(name)
		end
		look_soon()
	end
end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	if ready and type(name) == "string" then
		forget("resource/" .. name)
		look_soon()
	end
end)
LM.lifecycle.every(1000 * math.max(10, Config.every), function()
	if ready then
		look()
	end
end)

-- For other resources: what is wrong now, {{kind = "resource" or "command", name, why, partner?}, ...}. Reads only.
provide("clashes", function()
	local list = {}
	for _, entry in found do
		table.insert(list, table.clone(entry))
	end
	table.sort(list, function(a, b)
		return if a.kind == b.kind then a.name < b.name else a.kind > b.kind
	end)
	return list
end)
