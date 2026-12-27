-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Incidents, and who is asked about them. Everyone's job is looked at again each time something is sent.
local function words() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say = LM.messages(words, Config.text.en)

local incidents = {} -- id -> {id, title, text?, from?, place?, except? = citizenid, jobs, x, y, z, radius, icon, colour, raised, till, going = {source -> player},
-- passed = {citizenid -> true}}
local last = 0
local desks = {} -- source -> {queue = {id}, asked = id?, serial, timer}
local mapped = {} -- source -> true: their map shows something of ours
local unfit = {} -- source -> true: down, cuffed or in jail
local serial = 0
local within = Rules.window(Config.limits.burst, Config.limits.seconds)

local function here(p) return p.source ~= nil and LM.players.getPlayer(p.source) == p end
-- On duty, but without the right from Discord that leonidamp_jobs asks for: no calls.
local function barred(p) return select(2, pcall(call, "leonidamp_jobs", "barred", p.source)) == true end
local function hears(p, incident) return here(p) and p.citizenid ~= incident.except and Rules.hears(p.job, incident) and not barred(p) end
local function able(p) return not p.metadata.isDead and not p.metadata.cuffed and not p.metadata.leonidamp_jail end
-- Someone whose job may get incidents: only their games tell us of menus that close.
local function listens(p)
	return p.job ~= nil and (table.find(Config.jobs, p.job.type) ~= nil or table.find(Config.jobs, p.job.name) ~= nil)
end
local function live(id)
	local incident = incidents[id]
	return incident and incident.till > now() and incident or nil
end

local function sorted()
	local list = {}
	for _, incident in incidents do table.insert(list, incident) end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

-- The newest first: past the map's limit the oldest lose their mark.
local function sendMap(p)
	local list, all = {}, sorted()
	for i = #all, 1, -1 do
		local incident = all[i]
		local left = incident.till - now()
		if left > 0 and hears(p, incident) then
			table.insert(list, {
				id = incident.id, x = incident.x, y = incident.y, z = incident.z, radius = incident.radius,
				label = incident.title, icon = incident.icon, colour = incident.colour,
				flash = math.max(0, incident.raised + Config.pulse - now()),
			})
		end
	end
	if #list == 0 and not mapped[p.source] then return end
	mapped[p.source] = #list > 0 or nil
	LM.network.send(p.source, "leonidamp_incidents:map", list, Config.pulseEvery)
end
-- For phones: the calls, or who goes, are others now.
local function changed() emit("leonidamp:incidents:changed") end
local function sendMaps()
	for _, p in LM.players.getPlayers() do sendMap(p) end
	changed()
end

local function key(name) return string.upper(Config.keys[name]) end
local askNext

local function close(p, desk)
	if desk.asked then
		desk.asked = nil
		clear_timer(desk.timer)
		LM.network.send(p.source, "leonidamp_incidents:ask", false)
	end
end

askNext = function(p)
	local desk = desks[p.source]
	if not desk or desk.asked then return end
	while #desk.queue > 0 do
		local incident = live(table.remove(desk.queue, 1))
		if not incident or not hears(p, incident) or not able(p) or incident.going[p.source] then continue end
		serial += 1
		local mine = serial
		desk.asked, desk.serial = incident.id, mine
		local at = p:position()
		local far = at and math.floor(LM.sdk.distance(at, incident))
		LM.network.send(p.source, "leonidamp_incidents:ask", {
			serial = mine, seconds = Config.answerTime, yes = Config.keys.yes, no = Config.keys.no,
			title = incident.title, text = say("panel", { yes = key("yes"), no = key("no") }),
		})
		p:notify(say("question", {
			title = Rules.headline(incident),
			from = incident.from and say("from", incident.from) or "",
			where = incident.place and say("where", { place = incident.place }) or "",
			far = far and say("far", { metres = far }) or "",
			yes = key("yes"), no = key("no"),
		}), "warning", Config.notice)
		desk.timer = LM.lifecycle.after(Config.answerTime * 1000, function()
			if desks[p.source or 0] == desk and desk.serial == mine and desk.asked then
				close(p, desk)
				askNext(p)
			end
		end)
		return
	end
	desks[p.source] = nil
end

local function offer(p, incident)
	if incident.passed[p.citizenid] then return end -- they said no: not asked twice
	local desk = desks[p.source]
	if not desk then
		desk = { queue = {} }
		desks[p.source] = desk
	end
	if desk.asked == incident.id or table.find(desk.queue, incident.id) then return end
	table.insert(desk.queue, incident.id)
	while #desk.queue > math.max(1, Config.waiting) do table.remove(desk.queue, 1) end
	askNext(p)
end

-- Those who get this incident now, but one.
local function colleagues(incident, but, text)
	for _, p in LM.players.getPlayers() do
		if p ~= but and hears(p, incident) then p:notify(text, "info", Config.notice) end
	end
end

local function forget(id)
	local incident = incidents[id]
	if not incident then return false end
	incidents[id] = nil
	clear_timer(incident.timer)
	for source, desk in table.clone(desks) do
		local p = LM.players.getPlayer(source)
		if p and desk.asked == id then
			close(p, desk)
			askNext(p)
		end
	end
	sendMaps()
	return true
end

-- Somebody who calls or is down in a home of leonidamp_residence they live in or have a key of: its name says where.
-- Not for the rest, such as a crime somebody saw: that would name who lives there.
local function home_of(source)
	local ok, id = pcall(call, "leonidamp_residence", "homeAt", source)
	if not ok or type(id) ~= "number" then return nil end
	local found, list = pcall(call, "leonidamp_residence", "homesOf", source)
	for _, home in if found and type(list) == "table" then list else {} do
		if home.id == id then return Rules.line(home.name, 60) end
	end
	return nil
end
local HELP = { call = true, down = true, medical = true }

-- See README.md for the fields. The number of the incident, or nil and why. Nobody able to go: it isn't kept.
provide("alert", function(def)
	if not LM.ready() then return nil, "not_ready" end
	local incident, why = Rules.incident(def, Config)
	if not incident then return nil, why end
	local subject = def.except and LM.players.getPlayer(def.except)
	incident.except = subject and subject.citizenid or nil
	if not incident.place and HELP[incident.kind] then incident.place = home_of(def.except or (incident.from and incident.from.id)) end
	local reached = {}
	for _, p in LM.players.getPlayers() do
		if hears(p, incident) and able(p) then table.insert(reached, p) end
	end
	if #reached == 0 then return nil, "nobody" end
	-- The game doesn't say which resource calls, so the limits go by kind: a flood of one leaves room for the others.
	local all, own = 0, 0
	for _, other in incidents do
		all += 1
		if other.kind == incident.kind then own += 1 end
	end
	if all >= Config.limits.active or own >= Config.limits.each then return nil, "too_many" end
	if not within(incident.kind, now()) then return nil, "rate_limited" end
	last += 1
	incident.id, incident.going, incident.passed = last, {}, {}
	incident.raised, incident.till = now(), now() + incident.seconds
	incidents[incident.id] = incident
	-- A little late, so that `till` has passed on any clock.
	incident.timer = LM.lifecycle.after(incident.seconds * 1000 + 20, function() forget(incident.id) end)
	sendMaps()
	for _, p in reached do offer(p, incident) end
	return incident.id
end)

provide("clear", function(id)
	return type(id) == "number" and forget(id)
end)

provide("active", function()
	local list = {}
	for _, incident in sorted() do
		local jobs, going = {}, {}
		for job in incident.jobs do table.insert(jobs, job) end
		for source in incident.going do table.insert(going, source) end
		table.sort(jobs)
		table.sort(going)
		table.insert(list, {
			id = incident.id, title = incident.title, text = incident.text, from = incident.from, place = incident.place, kind = incident.kind,
			x = incident.x, y = incident.y, z = incident.z, radius = incident.radius,
			jobs = jobs, going = going, left = math.max(0, math.ceil(incident.till - now())),
		})
	end
	return list
end)

local function drive(p, incident)
	LM.network.send(p.source, "leonidamp_incidents:route",
		{ id = incident.id, x = incident.x, y = incident.y, z = incident.z, fail = say("noRoute") })
end

-- No longer responding: their route goes with it, and the colleagues hear it.
local function step_down(p, source, incident)
	incident.going[source] = nil
	changed()
	if here(p) then LM.network.send(source, "leonidamp_incidents:route", { id = incident.id, off = true }) end
	colleagues(incident, p, say("left", { name = p.fullname, title = incident.title }))
end

-- What keeps them from this call: a key of the texts, or nil.
local function kept_from(p, incident)
	if not incident or not live(incident.id) or not hears(p, incident) then return "gone" end
	return if able(p) then nil else "unable"
end
local function respond(p, incident)
	local why = kept_from(p, incident)
	if why then
		p:notify(say(why), if why == "gone" then "warning" else "error")
	elseif not incident.going[p.source] then
		incident.going[p.source] = p
		changed()
		drive(p, incident)
		p:notify(say("going", { title = incident.title }), "success", Config.notice)
		colleagues(incident, p, say("other", { name = p.fullname, title = incident.title }))
	end
end

-- What comes back is the number of the question and yes or no. Where to drive is ours to say.
LM.network.limit("leonidamp_incidents:answer", 8, 4000)
LM.network.listen("leonidamp_incidents:answer", function(source, number, yes)
	local p, desk = LM.players.getPlayer(source), desks[source]
	if not p or not desk or not desk.asked or desk.serial ~= number or type(yes) ~= "boolean" then return end
	local incident = live(desk.asked)
	desk.asked = nil
	clear_timer(desk.timer)
	if yes then
		respond(p, incident)
	else
		if incident then incident.passed[p.citizenid] = true end
		p:notify(say("passed"), "info", 3000)
	end
	askNext(p)
end)

---------------------------------------------------------------------------
-- The board, as a menu
---------------------------------------------------------------------------

local function goers(incident)
	local names = {}
	for _, p in incident.going do table.insert(names, p.fullname) end
	table.sort(names)
	return #names > 0 and say("goers", { names = table.concat(names, ", ") }) or say("alone")
end

-- They answered it somewhere else than with the keys.
local function answered(p, incident)
	local desk = desks[p.source]
	if desk and desk.asked == incident.id then
		close(p, desk)
		askNext(p)
	end
end

local reading = {} -- source -> player: one board each

local function choose(p, incident)
	local mine = incident.going[p.source] ~= nil
	local pick = LM.ui.menu(p, { title = incident.title, near = false, items = {
		{ value = mine and "stand" or "accept", label = say(mine and "stand" or "accept"),
			description = incident.text or incident.place or goers(incident) },
		{ value = "drive", label = say("drive") },
	} })
	if not pick or not here(p) then return end
	if pick == "drive" then
		if not live(incident.id) or not hears(p, incident) then return p:notify(say("gone"), "warning") end
		if not able(p) then return p:notify(say("unable"), "error") end
		drive(p, incident)
		p:notify(say("routed", { title = incident.title }), "info")
	elseif pick == "stand" then
		if incident.going[p.source] then step_down(p, p.source, incident) end
	else
		respond(p, incident)
		answered(p, incident)
	end
end

local function board(p)
	local rows, at = {}, p:position()
	local all = sorted()
	for i = #all, 1, -1 do
		local incident = all[i]
		if not live(incident.id) or not hears(p, incident) then continue end
		local about = { goers(incident) }
		if incident.text then table.insert(about, 1, incident.text) end
		if incident.from then table.insert(about, 1, `{incident.from.name} (#{incident.from.id})`) end
		table.insert(rows, { value = incident.id, label = incident.title, description = table.concat(about, " - "),
			right = at and `{math.floor(LM.sdk.distance(at, incident))} m` or nil })
	end
	if #rows == 0 then return p:notify(say("none"), "info") end
	local id = LM.ui.menu(p, { title = say("board"), near = false, items = rows })
	if not id or not here(p) then return end
	local incident = incidents[id]
	if not incident then return p:notify(say("gone"), "warning") end
	choose(p, incident)
end

-- Opens the board for a player on duty. true, or false and why; the player has been told.
provide("open", function(source)
	local p = type(source) == "number" and LM.players.getPlayer(source)
	if not p then return false, "no_player" end
	if not p.job or p.job.onDuty ~= true or not listens(p) or barred(p) then
		p:notify(say("offDuty"), "warning")
		return false, "off_duty"
	end
	if not able(p) then
		p:notify(say("unable"), "error")
		return false, "unable"
	end
	if reading[source] == p then return false, "busy" end
	reading[source] = p
	LM.events.thread(function()
		local ok, problem = pcall(board, p)
		if reading[source] == p then reading[source] = nil end
		if not ok then error(problem, 0) end
	end)
	return true
end)

-- A menu the player walks about with, or the pockets, take no focus: another resource's game script sees them open,
-- and only the server hears that they closed. Sent on, so that a key pressed in them is never an answer.
local function closed(what)
	return function(source, id)
		local p = LM.players.getPlayer(source)
		if p and listens(p) then
			LM.network.send(source, "leonidamp_incidents:closed", what or (type(id) == "string" and id:sub(1, 64)) or false)
		end
	end
end
LM.network.listen("leonidamp:ui:result", closed())
LM.network.listen("leonidamp:inv:close", closed("inventory"))

-- They no longer respond to anything they don't get.
local function withdraw(p, source, all)
	for _, incident in incidents do
		if incident.going[source] and (all or not hears(p, incident)) then
			step_down(p, source, incident)
		end
	end
end

-- On or off duty, another job, or just here: what they get now.
local function review(p)
	if not here(p) then return end
	unfit[p.source] = not able(p) or nil
	local desk = desks[p.source]
	if desk and desk.asked and not (live(desk.asked) and hears(p, incidents[desk.asked])) then close(p, desk) end
	withdraw(p, p.source, false)
	if listens(p) then LM.network.send(p.source, "leonidamp_incidents:closed", false) end
	sendMap(p)
	-- What nobody has taken yet is asked of someone who comes on duty.
	for _, incident in sorted() do
		if live(incident.id) and next(incident.going) == nil and hears(p, incident) then offer(p, incident) end
	end
	askNext(p)
end
LM.events.on("playerLoaded", review)
LM.events.on("jobChanged", review)
LM.lifecycle.listen("leonidamp:discord:permissionsChanged", function(source)
	local p = LM.players.getPlayer(source)
	if p then LM.events.thread(review, p) end
end)
-- Down, cuffed or in jail: they go nowhere, and the call is open to the others. Free again: they are asked again.
LM.events.on("playerUpdated", function(p, what)
	if what ~= "metadata" or not here(p) or (unfit[p.source] == true) == not able(p) then return end
	if able(p) then return review(p) end
	unfit[p.source] = true
	withdraw(p, p.source, true)
	local desk = desks[p.source]
	if desk then
		close(p, desk)
		desks[p.source] = nil
	end
end)
LM.events.on("playerUnloaded", function(p, _, source)
	desks[source], mapped[source], reading[source], unfit[source] = nil, nil, nil, nil
	withdraw(p, source, true)
end)

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_incidents","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
local MOST = 30 -- calls in one answer, the newest
function asks.calls(p)
	if not p.job or p.job.onDuty ~= true or not listens(p) or barred(p) then return { duty = false, list = {} } end
	local list, all, at = {}, sorted(), p:position()
	for i = #all, 1, -1 do
		local incident = all[i]
		if #list >= MOST then break end
		if not live(incident.id) or not hears(p, incident) then continue end
		local names = {}
		for _, one in incident.going do table.insert(names, one.fullname) end
		table.sort(names)
		table.insert(list, { id = incident.id, title = incident.title, text = incident.text, place = incident.place, kind = incident.kind, from = incident.from,
			going = names, mine = incident.going[p.source] ~= nil, since = math.floor(now() - incident.raised), left = math.ceil(incident.till - now()),
			away = at and math.floor(LM.sdk.distance(at, incident)) or nil, x = incident.x, y = incident.y, z = incident.z })
	end
	return { duty = true, list = list }
end
-- args {id, act = "go" | "stop" | "route"}
function asks.act(p, args)
	local incident = type(args.id) == "number" and incidents[args.id] or nil
	if args.act == "stop" then
		if incident and incident.going[p.source] then step_down(p, p.source, incident) end
		return true
	end
	local why = kept_from(p, incident)
	if why then return nil, why, say(why) end
	if args.act == "route" then
		drive(p, incident)
	elseif args.act == "go" then
		respond(p, incident)
		answered(p, incident)
	else
		return nil, "invalid"
	end
	return true
end
provide("phoneAsk",function(source,citizenid,what,args,ticket)
	local p=LM.players.getPlayer(source)
	local fn=type(what)=="string" and asks[what]
	if not p or p.citizenid~=citizenid or not fn or type(args)~="table" or type(ticket)~="string" then return nil end
	LM.events.thread(function()
		local ok,value,why,words=pcall(fn,p,args)
		if not ok then print("error: phoneAsk "..what..": "..tostring(value)) value,why,words=nil,"other",nil end
		emit("leonidamp:phone:answer",ticket,{value=value,why=why,words=words})
	end)
	return true
end)
