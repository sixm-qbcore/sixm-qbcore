-- What the workbench knows and does. The menu itself is in menu.luau. Nothing here takes a command, a path or code from
-- anybody: a restart is a name of our own list, a test is a number of what a resource registered.

Bench = {}
if not Config.enabled then
	print("off: set enabled = true in config.luau to use it")
	return
end

-- Without leonidamp_lib, which LM.messages needs: this has to work when that one is what doesn't run.
function Bench.say(key: string, values): string
	local own = Config.text[LM.locale(Config.locale)] or Config.text.en
	return ((own[key] or Config.text.en[key] or key):gsub("{(%w+)}", values or {}))
end
local say = Bench.say

-- Asked again before each step: a group can change while a menu is open.
function Bench.may(p): boolean
	return p ~= nil and p.source ~= nil and LM.player(p.source) == p and LM.roles.can(p, Config.permission) == true
end

local function audit(p, what: string)
	print(`audit {os.date("!%Y-%m-%dT%H:%M:%SZ")} {p.fullname} ({p.citizenid}, #{p.source or 0}): {what}`)
end

Bench.began = os.time()
function Bench.clock(at: number?): string
	return os.date("%H:%M", at or os.time())
end

---------------------------------------------------------------------------
-- Errors
---------------------------------------------------------------------------

local rings = { server = {}, game = {} } -- the latest last
local alerted = -math.huge -- when an error of any game was last shown to who watches
local watchers = {} -- the player object -> true

local function add_error(side: string, name: any, text: any)
	if type(name) ~= "string" or #name > 64 or not name:match("^[%w_%-]+$") or type(text) ~= "string" or text == "" then
		return
	end
	text = Redact(text)
	local ring, entry = rings[side], nil
	for i, e in ring do
		if e.name == name and e.text == text then
			entry = table.remove(ring, i)
			break
		end
	end
	entry = entry or { name = name, side = side, text = text, count = 0 }
	entry.count += 1
	entry.last = os.time()
	if #ring >= Config.errors[side] then
		table.remove(ring, 1)
	end
	table.insert(ring, entry)
	-- The text from a game is whatever its player likes: one alert in that time for all games together. The log has the rest.
	local last = if side == "game" then alerted else entry.told
	if next(watchers) and (not last or now() - last >= Config.errors.every) then
		entry.told = now()
		if side == "game" then
			alerted = now()
		end
		for p in table.clone(watchers) do
			if Bench.may(p) then
				LM.ui.notify(p, `{name} ({say(side)}): {Redact(text, 200)}`, "error", 8000)
			else
				watchers[p] = nil
			end
		end
	end
end

LM.lifecycle.listen("leonidamp:bug:error", function(name, text)
	add_error("server", name, text)
end)

-- From a player's game, so it may be anything: only LeonidaMP's names, not too many, and never who sent it.
local sent = {}
LM.network.listen("leonidamp:bug:error", function(source, name, text)
	local s = sent[source]
	if not s or now() - s.since >= 60 then
		s = { since = now(), count = 0 }
		sent[source] = s
	end
	s.count += 1
	if s.count <= Config.errors.perMinute and type(name) == "string" and name:match("^leonidamp_[%w_]+$")
		and type(text) == "string" and #text <= 700 then
		add_error("game", name, text)
	end
end)
LM.lifecycle.listen("player_left", function(p)
	sent[p.id] = nil
end)

function Bench.errors()
	local out = {}
	for _, ring in rings do
		table.move(ring, 1, #ring, #out + 1, out)
	end
	table.sort(out, function(a, b)
		return if a.last == b.last then a.name < b.name else a.last > b.last
	end)
	return out
end

function Bench.forget(entry)
	if not entry then
		rings = { server = {}, game = {} }
		return
	end
	local at = table.find(rings[entry.side], entry)
	if at then
		table.remove(rings[entry.side], at)
	end
end

function Bench.errorsOf(name: string): number
	local n = 0
	for _, ring in rings do
		for _, e in ring do
			n += e.name == name and e.count or 0
		end
	end
	return n
end

function Bench.watches(p): boolean
	return watchers[p] == true
end
function Bench.watch(p, on_: boolean)
	watchers[p] = on_ or nil
end
LM.events.on("playerUnloaded", function(p)
	watchers[p] = nil
end)

---------------------------------------------------------------------------
-- Resources
---------------------------------------------------------------------------

-- A call for something nobody provides: the reason says whether the resource runs.
function Bench.runs(name: string): boolean
	local _, why = call(name, "leonidamp_is_it_there")
	return not (type(why) == "string" and why:find("is not running", 1, true))
end

local seen = {}
for name in Catalog do
	seen[name] = true
end
for _, name in Config.watch do
	seen[name] = true
end

-- Our own foundations, and what leonidamp_staff protects as it comes. That list can't be read from here, and the panel
-- only refuses to stop those: it would restart them.
local NEVER = {
	leonidamp_character = true, leonidamp_chat = true, leonidamp_id = true,
	leonidamp_core = true, leonidamp_lib = true, leonidamp_bridge = true, leonidamp_staff = true,
	leonidamp_workbench = true, leonidamp_testlab = true, [resource] = true,
}
local allowed = {}
for _, name in Config.restart do
	if type(name) == "string" and #name <= 48 and name:match("^leonidamp_[%w_]+$") and not NEVER[name] then
		allowed[name] = true
	else
		print(`"{tostring(name)}" can't be on the restart list: left out`)
	end
end

function Bench.canRestart(name: string): boolean
	return allowed[name] == true
end

-- Every resource we know of: those of the catalogue, those with a command, and those that started since.
function Bench.resources()
	local of = {}
	for _, c in commands() do
		seen[c.resource] = true
		of[c.resource] = of[c.resource] or {}
		table.insert(of[c.resource], "/" .. c.name)
	end
	local up = {}
	for name in seen do
		up[name] = Bench.runs(name)
	end
	local out = {}
	for name in seen do
		local entry, missing = Catalog[name], {}
		for _, need in entry and entry.needs or {} do
			if up[name] and not (if up[need] == nil then Bench.runs(need) else up[need]) then
				table.insert(missing, need)
			end
		end
		table.insert(out, {
			name = name, runs = up[name], version = entry and entry.version, needs = entry and entry.needs or {},
			missing = missing, commands = of[name] or {},
		})
	end
	table.sort(out, function(a, b)
		if (#a.missing > 0) ~= (#b.missing > 0) then
			return #a.missing > 0
		elseif a.runs ~= b.runs then
			return a.runs
		end
		return a.name < b.name
	end)
	return out
end

local restarting, restarted_at = nil, -math.huge
LM.lifecycle.listen("other_resource_started", function(name)
	if type(name) == "string" then
		seen[name] = true
		if restarting and restarting.name == name then
			restarting.up = true
		end
	end
end)

-- Waits. A text for who asked, and its kind.
function Bench.restart(p, name: string): (string, string)
	if not Bench.may(p) or not Bench.canRestart(name) then
		return say("notAllowed"), "error"
	elseif not Bench.runs("leonidamp_staff") then
		return say("noStaff"), "error"
	elseif restarting or now() - restarted_at < Config.restartPause then
		return say("busy"), "warning"
	end
	local job = { name = name, up = false }
	restarting, restarted_at = job, now()
	local before = Bench.errorsOf(name)
	-- The staff panel is the one that restarts: with its own permission, protected names and log.
	local taken, why = call("leonidamp_staff", "run", p.source, "server.resource", { name = name, op = "restart" })
	if taken ~= true then
		restarting = nil
		audit(p, `restart {name}: refused by leonidamp_staff`)
		return type(why) == "string" and why or say("notAllowed"), "error"
	end
	audit(p, "restart " .. name)
	-- The platform says that it started. With a mistake in the new one it keeps the old one, and says nothing.
	for _ = 1, 25 do
		LM.events.wait(200)
		if job.up then
			break
		end
	end
	if job.up then
		LM.events.wait(1000) -- what goes wrong as it starts is told within this
	end
	restarting = nil
	if not job.up then
		audit(p, name .. " did not start again")
		return say("notStarted", { name = name }), "error"
	end
	local bad = Bench.errorsOf(name) - before
	audit(p, name .. " runs again")
	if bad > 0 then
		return say("restartedBad", { name = name, n = bad }), "warning"
	end
	return say("restarted", { name = name }), "success"
end

-- The one other line for the console: always the same. Its answer goes to the server's window, not to a script.
function Bench.printResources(p)
	if Bench.may(p) then
		audit(p, "resources")
		execute("resources")
	end
end

---------------------------------------------------------------------------
-- Measurements: only while somebody asks for them
---------------------------------------------------------------------------

local measuring = false

-- Waits. Nil when somebody is at it already.
function Bench.measure(p)
	if measuring then
		return nil
	end
	measuring = true
	local cfg = Config.perf
	local late, last = {}, now()
	local timer = LM.lifecycle.every(cfg.every, function()
		local t = now()
		table.insert(late, math.max(0, (t - last) * 1000 - cfg.every))
		last = t
	end)
	LM.events.wait(cfg.seconds * 1000)
	clear_timer(timer)

	local t = now()
	for _ = 1, cfg.calls do
		call("leonidamp_core", "version")
	end
	local each = (now() - t) / cfg.calls * 1e6

	t = now()
	local pockets = LM.inventory.getInventory(p)
	local request = pockets and (now() - t) * 1000 or nil
	measuring = false

	table.sort(late)
	local sum = 0
	for _, ms in late do
		sum += ms
	end
	return {
		n = #late, avg = #late > 0 and sum / #late or 0, p95 = late[math.ceil(#late * 0.95)] or 0, max = late[#late] or 0,
		call = each, request = request,
	}
end

---------------------------------------------------------------------------
-- What this server is
---------------------------------------------------------------------------

function Bench.runtime()
	local present, absent = {}, {}
	for name, value in {
		["execute"] = execute, ["commands"] = commands, ["provide"] = provide, ["net.limit"] = net.limit,
		["http.request"] = type(http) == "table" and http.request, ["store"] = type(store) == "table" and store.set,
		["props.attach"] = type(props) == "table" and props.attach,
		["player_data.set"] = type(player_data) == "table" and player_data.set,
		["object"] = object, ["car_model"] = car_model,
	} do
		table.insert(type(value) == "function" and present or absent, name)
	end
	table.sort(present)
	table.sort(absent)
	local senders = 0
	for _ in sent do
		senders += 1
	end
	return {
		senders = senders, core = call("leonidamp_core", "version"), sdk = LM.sdk.version, players = #players(), characters = #LM.players.getPlayers(),
		uptime = math.floor(now()), commands = #commands(), present = present, absent = absent,
	}
end

---------------------------------------------------------------------------
-- Tests that resources register: see leonidamp_testlab
---------------------------------------------------------------------------

local tests, runs, serial = {}, {}, 0 -- resource -> {{id, label, about}}; number of a run -> {p, label, owner, till}

local function short(value: any, most: number): string?
	if type(value) ~= "string" or not value:match("%S") then
		return nil
	end
	return Redact(value, most)
end

-- `call` doesn't say who asks: the owner gives its name, must run, and is the only one whose `runTrial` is called.
provide("addTrials", function(owner, list)
	if type(owner) ~= "string" or #owner > 48 or not owner:match("^[%w_%-]+$") or type(list) ~= "table" then
		return false, "bad_list"
	elseif owner == resource or not Bench.runs(owner) then
		return false, "not_running"
	end
	local good, known = {}, {}
	for _, t in ipairs(list) do
		if #good >= 40 then
			break
		elseif type(t) == "table" and type(t.id) == "string" and #t.id <= 48 and t.id:match("^[%w_%-]+$") and not known[t.id] and short(t.label, 60) then
			known[t.id] = true
			table.insert(good, { id = t.id, label = short(t.label, 60), about = short(t.about, 120), owner = owner })
		end
	end
	if tests[owner] == nil then
		local n = 0
		for _ in tests do n += 1 end
		if n >= 40 then
			return false, "full"
		end
	end
	tests[owner] = #good > 0 and good or nil
	return true, #good
end)

function Bench.tests()
	local out = {}
	for _, list in tests do
		table.move(list, 1, #list, #out + 1, out)
	end
	table.sort(out, function(a, b)
		return if a.owner == b.owner then a.id < b.id else a.owner < b.owner
	end)
	return out
end

local function finish(id: number, ok: boolean, why: string?)
	local run = runs[id]
	runs[id] = nil
	if run and Bench.may(run.p) then
		LM.ui.notify(run.p, say(ok and "testDone" or "testFailed", { name = run.label, why = why or "" }), ok and "success" or "error", 9000)
	end
end

function Bench.runTest(p, test): (string, string)
	if not Bench.may(p) then
		return say("notAllowed"), "error"
	elseif not tests[test.owner] or not table.find(tests[test.owner], test) then
		return say("testGone"), "error"
	end
	for _, run in runs do
		if run.p == p then
			return say("testBusy"), "warning"
		end
	end
	serial += 1
	local id = serial
	runs[id] = { p = p, label = test.label, owner = test.owner, till = now() + Config.testSeconds }
	audit(p, `test {test.owner}/{test.id}`)
	if call(test.owner, "runTrial", test.id, p.source, id) ~= true then
		runs[id] = nil
		return say("testGone"), "error"
	end
	return say("testRun", { name = test.label }), "info"
end

-- Only a resource of this server can send this one. What ended already, or was never begun, is nobody's.
LM.lifecycle.listen("leonidamp:workbench:result", function(owner, id, ok, why)
	if type(id) == "number" and runs[id] and runs[id].owner == owner then
		finish(id, ok == true, short(why, 200))
	end
end)
LM.lifecycle.every(1000, function()
	for id, run in table.clone(runs) do
		if now() > run.till then
			finish(id, false, say("noAnswer"))
		end
	end
end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	tests[name] = nil
	for id, run in table.clone(runs) do
		if run.owner == name then
			finish(id, false, say("stopped"))
		end
	end
end)
LM.lifecycle.listen("resource_started", function()
	emit("leonidamp:workbench:ready") -- who has tests registers them now
end)
