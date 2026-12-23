-- The server's part of LeonidaOS: who has which number, what is kept, how apps are asked, notices, and what other resources
-- may use. Apps are in server/apps. A phone is asked by its page; everything that comes from there is checked here again.

Phone = { apps = {}, ready = false }

---------------------------------------------------------------------------
-- The database. The tables of the phone before this one stay as they are; what is new has tables of its own.
---------------------------------------------------------------------------

local schema = {
	"CREATE TABLE IF NOT EXISTS phone_numbers(owner TEXT PRIMARY KEY, digits TEXT NOT NULL UNIQUE)",
	"CREATE TABLE IF NOT EXISTS phone_kept(owner TEXT NOT NULL, app TEXT NOT NULL, data TEXT NOT NULL, PRIMARY KEY(owner, app))",
	"CREATE TABLE IF NOT EXISTS phone_notices(id TEXT PRIMARY KEY, owner TEXT NOT NULL, data TEXT NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_notices_owner ON phone_notices(owner, sent_at)",
}
local hourly = {}
-- Waits. For apps: at load, a table or an index of their own. All must be able to run again.
function Phone.table(statement: string) table.insert(schema, statement) end
-- Runs when the tables are there and then once an hour.
function Phone.hourly(fn) table.insert(hourly, fn) end

-- Waits. Rows of a query, or the number of changed rows; nil when the database didn't answer (the console says why).
function Phone.sql(kind: string, statement: string, values)
	local rows, err = LM.events.await(function(done)
		local ok, why = pcall(db[kind], statement, values or {}, done)
		if not ok then done(nil, why) end
	end)
	if err then
		print("phone database: " .. tostring(err))
		return nil
	end
	return rows
end
function Phone.all(statement, values) return Phone.sql("all", statement, values) end
function Phone.run(statement, values) return Phone.sql("run", statement, values) end
function Phone.one(statement, values)
	local rows = Phone.sql("all", statement, values)
	return rows and rows[1], rows ~= nil
end
function Phone.expiry(): number return os.time() - Config.days * 86400 end
function Phone.id(): string return ("%d-%09d-%09d"):format(os.time(), math.random(1, 999999999), math.random(1, 999999999)) end

---------------------------------------------------------------------------
-- Words: what a player typed, and what the server says by itself
---------------------------------------------------------------------------

-- One line of at most `max` characters, or nil. "[[" is ours: only the server writes attachments.
function Phone.clean(text: any, max: number, long: boolean?): string?
	if type(text) ~= "string" or #text > max * 4 or not utf8.len(text) then return nil end
	text = text:gsub("\r\n?", "\n")
	text = if long then text:gsub("[%z\1-\9\11-\31\127]", " ") else text:gsub("%c", " ")
	text = LM.lib.trim((text:gsub("%[+", function(run) return table.concat(string.split(run, ""), " ") end)))
	return if text and #text > 0 and utf8.len(text) <= max then text else nil
end
local texts = { en = {}, fr = {} }
function Phone.words(sets)
	for lang, set in sets do
		for key, value in set do texts[lang][key] = value end
	end
end
Phone.say = LM.messages(function() return texts[LM.locale(Config.locale)] or texts.en end, texts.en)
Phone.words({
	en = { needPhone = "You need a phone and must be free to use it.", storage = "Phone storage unavailable.", help = "Open your phone" },
	fr = { needPhone = "Il vous faut un téléphone et les mains libres.", storage = "La mémoire du téléphone ne répond pas.", help = "Ouvrir votre téléphone" },
})

---------------------------------------------------------------------------
-- Who may use it. Any of these is a phone; the number and everything on it belong to the character.
---------------------------------------------------------------------------

local MODELS = {
	leonida_phone_tide = { label = "Tide S", weight = 165, description = "Small, pale blue, light on battery." },
	leonida_phone_palmetto = { label = "Palmetto 2", weight = 185, description = "Green back with a leaf pressed into it." },
	leonida_phone_mangrove = { label = "Mangrove Tough", weight = 260, description = "Thick rubber edges. Has been in the swamp." },
	leonida_phone_neon = { label = "Neon Strip", weight = 190, description = "Its frame glows pink when it rings." },
	leonida_phone_marlin = { label = "Marlin Max", weight = 225, description = "The big one, in brushed steel." },
}
local chosen = {} -- source -> the item they opened
function Phone.carried(p)
	local wish = chosen[p.source]
	if wish and p:hasItem(wish) then return wish end
	for id in MODELS do
		if p:hasItem(id) then return id end
	end
	return if p:hasItem("phone") then "phone" else nil
end
function Phone.present(p): boolean return p ~= nil and p.source ~= nil and LM.players.getPlayer(p.source) == p end
-- Has one on them, and free hands.
function Phone.can(p): boolean
	return Phone.present(p) and Phone.carried(p) ~= nil and not (p:getMeta("isDead") or p:getMeta("cuffed"))
end

---------------------------------------------------------------------------
-- Numbers: six digits, for good. Persistent addresses survive reconnects and concurrent first opens.
---------------------------------------------------------------------------

local numbers, owners = {}, {}
-- Waits the first time.
function Phone.number(citizenid: string): string?
	if numbers[citizenid] then return numbers[citizenid] end
	for attempt = 1, 9 do
		local row, ok = Phone.one("SELECT digits FROM phone_numbers WHERE owner=?", { citizenid })
		if not ok then break end
		if row then
			numbers[citizenid], owners[row.digits] = row.digits, citizenid
			return row.digits
		end
		if attempt == 9 or not Phone.run("INSERT INTO phone_numbers(owner,digits) VALUES(?,?) ON CONFLICT DO NOTHING", { citizenid, tostring(math.random(100000, 999999)) }) then break end
	end
	return nil
end
-- Waits. Whose number it is. An eight letter character code works too, as it always did.
function Phone.owner(text: any): string?
	if type(text) ~= "string" and type(text) ~= "number" then return nil end
	-- "@rosa": the handle of a Leonida ID (server/apps/account.luau).
	if type(text) == "string" and text:match("^%s*@") then return Phone.byHandle and Phone.byHandle((text:gsub("[%s@]", ""):lower())) or nil end
	text = tostring(text):gsub("[%s%-]", ""):upper()
	if owners[text] then return owners[text] end
	if text:match("^%d%d%d%d%d%d$") then
		local row = Phone.one("SELECT owner FROM phone_numbers WHERE digits=?", { text })
		if row then numbers[row.owner], owners[text] = text, row.owner end
		return row and row.owner
	end
	if #text == 8 and not text:match("[^A-Z0-9]") and LM.players.getCharacter(text) and Phone.number(text) then return text end
	return nil
end
-- Waits. Many at once: reads what isn't known in one go, so that a list doesn't ask row by row.
function Phone.preload(rows, field: string)
	local ids, marks, seen = {}, {}, {}
	for _, v in rows do
		local id = v[field]
		if id and not numbers[id] and not seen[id] then
			seen[id] = true
			table.insert(ids, id)
			table.insert(marks, "?")
		end
	end
	if #ids == 0 then return end
	for _, v in Phone.all("SELECT owner,digits FROM phone_numbers WHERE owner IN (" .. table.concat(marks, ",") .. ")", ids) or {} do
		numbers[v.owner], owners[v.digits] = v.digits, v.owner
	end
end

---------------------------------------------------------------------------
-- Apps
---------------------------------------------------------------------------

-- Phone.app(id, {
--   needs = "leonidamp_bills",                -- shown to players only while that resource runs
--   ask = { op = function(p, data) return value end },   -- waits if it likes. nil, reason, words: it didn't work
--   limit = { op = seconds },                 -- how soon again; 0.15 when left out
--   state = function(p) return {...}, badge end,  -- small, sent when the phone opens: OS.state[id]
-- })
function Phone.app(id: string, spec)
	spec.id, spec.ask, spec.limit = id, spec.ask or {}, spec.limit or {}
	Phone.apps[id] = spec
end
local asked_at, answers = {}, {}
-- A resource of the platform's own kind has no function that tells who runs: a question it can't answer does.
function Phone.running(name: string): boolean
	if asked_at[name] and now() - asked_at[name] < 3 then return answers[name] end
	local _, why = call(name, "running?")
	asked_at[name], answers[name] = now(), not (type(why) == "string" and why:find("is not running", 1, true) ~= nil)
	return answers[name]
end
-- To the page of somebody who has a phone: ctx.on(event, fn) there. Nothing when they aren't here.
function Phone.push(to: any, app: string, event: string, data: any)
	local p = if type(to) == "string" then LM.players.getPlayerByCitizenId(to) elseif type(to) == "table" then to else LM.players.getPlayer(to)
	if p and p.source and Phone.carried(p) then
		LM.network.send(p.source, "leonidamp:phone:page", "push", { app = app, event = event, data = data })
	end
end
function Phone.island(source: number, id: string, spec: any) LM.network.send(source, "leonidamp:phone:page", "island", { id = id, spec = spec }) end
function Phone.badge(to: any, app: string, n: number) Phone.push(to, "os", "badge", { app = app, n = n }) end

local BIG = 24000
-- A long text to the page in pieces: OS.picture() puts it together again.
function Phone.big(source: number, key: string, text: string)
	local n = math.max(1, math.ceil(#text / BIG))
	for i = 1, n do
		LM.network.send(source, "leonidamp:phone:page", "part", { key = key, i = i, n = n, s = text:sub((i - 1) * BIG + 1, i * BIG) })
	end
end

LM.events.registerCallback("ask", function(p, app, op, data)
	if type(app) ~= "string" or type(op) ~= "string" or #app > 24 or #op > 24 then return { ok = false, why = "invalid" } end
	if not Phone.ready then return { ok = false, why = "storage" } end
	if not Phone.can(p) then return { ok = false, why = "no_phone" } end
	local spec = Phone.apps[app]
	local fn = spec and spec.ask[op]
	if not fn then return { ok = false, why = "missing" } end
	if table.find(Config.off, app) or spec.needs and not Phone.running(spec.needs) then return { ok = false, why = "missing" } end
	if not LM.events.cooldown(p.source, `phone:{app}:{op}`, spec.limit[op] or 0.15) then return { ok = false, why = "slow" } end
	local ok, value, why, words = pcall(fn, p, if type(data) == "table" then data else {})
	if not ok then
		print(`error: phone {app}.{op}: {value}`)
		return { ok = false, why = "other" }
	end
	if value == nil or value == false then return { ok = false, why = why or "other", text = words } end
	-- More than a page can take would never arrive.
	local fits, whole = pcall(json.encode, value)
	if not fits or #whole > 30000 then
		print(`error: phone {app}.{op}: the answer is too big`)
		return { ok = false, why = "other" }
	end
	return { ok = true, data = value }
end)
if type(net.limit) == "function" then LM.network.limit("leonidamp:cb:" .. resource, 80, 5000) end

---------------------------------------------------------------------------
-- Notices: kept for who is away, fifty at most
---------------------------------------------------------------------------

local MOST = 50
local function cut(text: any, n: number): string?
	if type(text) ~= "string" or not utf8.len(text) then return nil end
	local at = utf8.offset(text, n + 1)
	return if at then text:sub(1, at - 1) else text
end
-- Waits. spec: {app, title, text, params, group} in plain words, or {titleKey, textKey, fields} in the words of the app's page.
-- quiet: only in the list, without a banner. brief: only the banner, not kept.
function Phone.notify(citizenid: string, spec): boolean
	if type(citizenid) ~= "string" or type(spec) ~= "table" then return false end
	local note = { app = tostring(spec.app or "os"):sub(1, 24), params = spec.params, group = spec.group, titleKey = spec.titleKey, textKey = spec.textKey, fields = spec.fields, quiet = spec.quiet == true or nil,
		title = cut(spec.title, 120), text = cut(spec.text, 400), id = Phone.id(), at = os.time() }
	if not note.title and not note.titleKey then return false end
	local ok, whole = pcall(json.encode, note)
	if not ok or #whole > 2400 then return false end
	if not spec.brief then
		if not Phone.ready or not Phone.run("INSERT INTO phone_notices(id,owner,data,sent_at) VALUES(?,?,?,?)", { note.id, citizenid, whole, note.at }) then return false end
		Phone.run("DELETE FROM phone_notices WHERE owner=? AND id NOT IN (SELECT id FROM phone_notices WHERE owner=? ORDER BY sent_at DESC,id DESC LIMIT ?)", { citizenid, citizenid, MOST })
	end
	local p = LM.players.getPlayerByCitizenId(citizenid)
	if p and Phone.can(p) then LM.network.send(p.source, "leonidamp:phone:page", "notice", note) end
	return true
end
local function noticesOf(citizenid: string)
	local list = {}
	-- As much as one message holds.
	local size = 0
	for _, row in Phone.all("SELECT data FROM phone_notices WHERE owner=? ORDER BY sent_at DESC,id DESC LIMIT ?", { citizenid, MOST }) or {} do
		size += #row.data
		if size > 14000 then break end
		local ok, note = pcall(json.decode, row.data)
		if ok then table.insert(list, note) end
	end
	return list
end

---------------------------------------------------------------------------
-- What the phone shows when it comes out
---------------------------------------------------------------------------

local KEEP = 4000 -- bytes of settings for each app
-- How big the phone and its icons are and where it lies: least and most. The page keeps these with the settings of "os".
local LOOK = { size = { 0.75, 1.35 }, tile = { 0.8, 1.25 }, x = { 0, 1 }, y = { 0, 1 } }
local function within(value: any, range): number? return if type(value) == "number" and math.abs(value) < math.huge then math.clamp(value, range[1], range[2]) else nil end
-- Sizes and places that can't be are gone, or as near as they may be: an older phone knew 0.7, and an owner may write anything.
local function bounded(kept)
	for key, range in LOOK do kept[key] = within(kept[key], range) end
	return kept
end
local SIDES = { left = true, middle = true, right = true }
local function keptOf(citizenid: string)
	local kept = {}
	for _, row in Phone.all("SELECT app,data FROM phone_kept WHERE owner=?", { citizenid }) or {} do
		local ok, value = pcall(json.decode, row.data)
		if ok and type(value) == "table" then kept[row.app] = if row.app == "os" then bounded(value) else value end
	end
	return kept
end
local PARTNERS = { "banking", "garage", "keys", "taxi", "jobs", "jobcenter", "bills", "ads", "id", "incidents", "residence", "bodycare", "radio", "society", "quickmenu", "stocks" }
local extra = {} -- id -> an app of another resource
-- Waits.
function Phone.state(p)
	local item = Phone.carried(p)
	local has, badges = { voice = Phone.voice() }, {}
	for _, name in PARTNERS do has[name] = Phone.running("leonidamp_" .. name) or nil end
	local job, gang = p.job, p.gang
	local sky, w = pcall(function() return world.get() end)
	local state = {
		world = sky and type(w) == "table" and { hour = w.hour, minute = w.minute, minute_ms = w.minute_ms, weather = w.weather } or nil,
		me = { name = p.fullname, citizenid = p.citizenid, number = Phone.number(p.citizenid) },
		money = { cash = p:getMoney("cash"), bank = p:getMoney("bank") },
		job = { name = job.name, label = job.label, type = job.type, grade = job.grade.label or job.grade.name, level = job.grade.level, boss = job.grade.isBoss == true, duty = job.onDuty == true },
		gang = gang and gang.name ~= "none" and { name = gang.name, label = gang.label } or false,
		phone = { item = item, label = MODELS[item] and MODELS[item].label or "Leonida One" },
		has = has, badges = badges, notices = noticesOf(p.citizenid), now = os.time(),
		lang = LM.locale(Config.locale), currency = LM.sdk.shared.config.currency or "$",
		config = { theme = Config.look.theme, wall = Config.look.wall, side = if SIDES[Config.look.side] then Config.look.side else "right", size = within(Config.look.size, LOOK.size) or 1, tile = within(Config.look.tile, LOOK.tile) or 1, message = Config.message, transfer = Config.transfer, contacts = Config.contacts, off = Config.off, show = Config.show },
	}
	for id, spec in Phone.apps do
		if spec.state and not (spec.needs and not Phone.running(spec.needs)) then
			local ok, value, n = pcall(spec.state, p)
			if ok then
				if value ~= nil and state[id] ~= nil then print(`error: phone {id}.state: the name is taken`) else state[id] = value end
				badges[id] = n
			else
				print(`error: phone {id}.state: {value}`)
			end
		end
	end
	return state
end
function Phone.voice(): boolean
	for _, entry in commands() do
		if entry.resource == "voice" then return true end
	end
	return false
end
-- Waits. The page gets everything anew; `open`: and the phone comes out, at an app or at home.
function Phone.refresh(p, open: any)
	if not Phone.ready or not Phone.present(p) then return end
	local who, source = p.citizenid, p.source
	local state, kept = Phone.state(p), keptOf(who)
	if p.source ~= source or p.citizenid ~= who then return end
	for app, value in kept do LM.network.send(source, "leonidamp:phone:page", "kept", { app = app, data = value }) end
	LM.network.send(source, "leonidamp:phone:page", "state", state)
	for id, app in extra do
		LM.network.send(source, "leonidamp:phone:page", "extra", app.public)
	end
	if open then LM.network.send(source, "leonidamp:phone:open", open) end
end

Phone.app("os", {
	limit = { keep = 0.3, seen = 0.2, refresh = 1 },
	ask = {
		keep = function(p, d)
			if type(d.app) ~= "string" or not d.app:match("^[%w_%-]+$") or #d.app > 24 or type(d.data) ~= "string" then return nil, "invalid" end
			if #d.data > KEEP then return nil, "full" end
			local ok, value = pcall(json.decode, d.data)
			if not ok or type(value) ~= "table" then return nil, "invalid" end
			if not Phone.apps[d.app] and not extra[d.app] and not d.app:match("^%l+$") then return nil, "invalid" end
			local data = d.data
			if d.app == "os" then
				local changed = false
				for key, range in LOOK do
					local was = value[key]
					if was ~= nil and not within(was, range) then return nil, "invalid" end
					changed = changed or was ~= within(was, range)
				end
				if changed then data = json.encode(bounded(value)) end
			end
			local rows = Phone.one("SELECT COUNT(*) AS n FROM phone_kept WHERE owner=? AND app<>?", { p.citizenid, d.app })
			if not rows or tonumber(rows.n) >= 60 then return nil, "full" end
			if not Phone.run("INSERT INTO phone_kept(owner,app,data) VALUES(?,?,?) ON CONFLICT(owner,app) DO UPDATE SET data=excluded.data", { p.citizenid, d.app, data }) then return nil, "storage" end
			return true
		end,
		-- One notice, some of them, or all are gone.
		seen = function(p, d)
			if d.ids ~= nil then
				if type(d.ids) ~= "table" or #d.ids == 0 or #d.ids > MOST then return nil, "invalid" end
				local marks, values = {}, { p.citizenid }
				for i = 1, #d.ids do
					if type(d.ids[i]) ~= "string" or #d.ids[i] > 40 then return nil, "invalid" end
					table.insert(marks, "?")
					table.insert(values, d.ids[i])
				end
				return Phone.run("DELETE FROM phone_notices WHERE owner=? AND id IN (" .. table.concat(marks, ",") .. ")", values) ~= nil, "storage"
			end
			if d.id then
				if type(d.id) ~= "string" or #d.id > 40 then return nil, "invalid" end
				return Phone.run("DELETE FROM phone_notices WHERE owner=? AND id=?", { p.citizenid, d.id }) ~= nil, "storage"
			end
			return Phone.run("DELETE FROM phone_notices WHERE owner=?", { p.citizenid }) ~= nil, "storage"
		end,
		refresh = function(p)
			Phone.refresh(p)
			return true
		end,
	},
})

---------------------------------------------------------------------------
-- Coming and going
---------------------------------------------------------------------------

-- `app`: where it opens. `params`: what that app is told.
function Phone.open(p, app: string?, params: any)
	if not Phone.can(p) then return p and p:notify(Phone.say("needPhone"), "error") end
	if not Phone.ready or not Phone.number(p.citizenid) then return p:notify(Phone.say("storage"), "error") end
	if not LM.events.cooldown(p.source, "phone:open", 0.4) then return end
	Phone.refresh(p, { app = app, params = params })
end
function Phone.close(p) if p and p.source then LM.network.send(p.source, "leonidamp:phone:close") end end

LM.registry.registerUsableItem("phone", function(p)
	chosen[p.source] = "phone"
	Phone.open(p)
end)
for id, def in MODELS do
	LM.registry.registerItem(id, { label = def.label, weight = def.weight, description = def.description, stack = false })
	LM.registry.registerUsableItem(id, function(p)
		chosen[p.source] = id
		Phone.open(p)
	end)
end
-- The names of before, and of the screens they are now.
local SHORT = { tweets = "chirps", groups = "messages", camera = "camera", gallery = "photos", bank = "wallet", garage = "cars", jobs = "jobs", dispatch = "sos", ads = "market", contacts = "contacts", messages = "messages", homes = "homes", cars = "cars", bills = "bills", taxi = "taxi", id = "identity" }
LM.events.registerCommand("phone", { playersOnly = true, help = function() return Phone.say("help") end, args = { { name = "app", type = "string", optional = true } } }, function(ctx, args)
	local app = args.app and (SHORT[args.app] or args.app)
	if app and (#app > 20 or not app:match("^[a-z_]+$")) then app = nil end -- the name of an app, never just any word
	Phone.open(ctx.player, app, args.app == "groups" and { tab = "groups" } or nil)
end)

-- Items that go, cuffs, death: the phone goes away by itself.
local had = {}
local function look_at(p)
	if not p.source then return end
	local may = Phone.can(p)
	if had[p.source] ~= may then
		had[p.source] = may
		LM.network.send(p.source, "leonidamp:phone:may", may)
		if not may and Phone.lost then Phone.lost(p) end
	end
end
LM.events.on("playerUpdated", function(p, key)
	if key == "items" or key == "metadata" then look_at(p) end
	if key == "money" or key == "job" then
		Phone.push(p, "os", "patch", { money = { cash = p:getMoney("cash"), bank = p:getMoney("bank") }, job = { name = p.job.name, label = p.job.label, type = p.job.type, grade = p.job.grade.label or p.job.grade.name, level = p.job.grade.level, boss = p.job.grade.isBoss == true, duty = p.job.onDuty == true } })
	end
end)
LM.events.on("playerLoaded", function(p)
	had[p.source] = nil
	look_at(p)
	while not Phone.ready do
		LM.events.wait(500)
		if not Phone.present(p) then return end
	end
	Phone.refresh(p)
end)
LM.events.on("playerUnloaded", function(p, _, source)
	local id = source or p.source
	if not id then return end
	had[id], chosen[id] = nil, nil
	LM.network.send(id, "leonidamp:phone:may", false)
	if Phone.lost then Phone.lost(p, id) end
end)
-- Its game asks when the page is there (again).
LM.network.limit("leonidamp:phone:hello", 6, 20000)
LM.network.listen("leonidamp:phone:hello", function(source)
	local p = LM.players.getPlayer(source)
	if p then
		LM.events.thread(function()
			had[source] = nil
			look_at(p)
			Phone.refresh(p)
		end)
	end
end)

---------------------------------------------------------------------------
-- For other resources. docs/APPS.md says how.
---------------------------------------------------------------------------

provide("hasPhone", function(source)
	local p = type(source) == "number" and LM.players.getPlayer(source)
	return p and Phone.carried(p) ~= nil or false
end)
-- What is known at once; nil for somebody who never had a phone in hand.
provide("number", function(citizenid) return type(citizenid) == "string" and numbers[citizenid] or nil end)
provide("owner", function(digits) return owners[tostring(digits)] end)
provide("notify", function(citizenid, spec)
	if type(citizenid) ~= "string" or type(spec) ~= "table" then return false end
	LM.events.thread(Phone.notify, citizenid, spec)
	return true
end)
provide("open", function(source, app, params)
	local p = type(source) == "number" and LM.players.getPlayer(source) or nil
	if p then LM.events.thread(Phone.open, p, type(app) == "string" and app or nil, params) end
	return p ~= nil
end)
provide("island", function(source, id, spec)
	if type(source) ~= "number" or type(id) ~= "string" then return false end
	Phone.island(source, id, type(spec) == "table" and spec or nil)
	return true
end)
-- An app of another resource: a tile, and screens that its handler draws with words and rows.
-- addApp({id, resource, handler, label, icon, tint}). The handler is an export: handler(source, event, data) -> screen
-- screen {title, text, rows = {{title, sub, right, icon, action}}, buttons = {{label, action, main}}, input = {placeholder, action}}
provide("addApp", function(def)
	if type(def) ~= "table" or type(def.id) ~= "string" or not def.id:match("^[%w_]+$") or #def.id > 20 then return false, "id" end
	if type(def.resource) ~= "string" or type(def.handler) ~= "string" or Phone.apps[def.id] and not extra[def.id] then return false, "handler" end
	local tint = type(def.tint) == "string" and def.tint:match("^#%x%x%x%x%x%x$") or "#5b5f6a"
	local app = { public = { id = def.id, label = tostring(def.label or def.id):sub(1, 18), icon = tostring(def.icon or "app"):sub(1, 24), tint = tint }, resource = def.resource, handler = def.handler }
	extra[def.id] = app
	local function asked(event)
		return function(p, d)
			local action = type(d.action) == "string" and d.action:sub(1, 120) or nil
			local ok, screen = pcall(call, app.resource, app.handler, p.source, event, { action = action, value = type(d.value) == "string" and Phone.clean(d.value, 500) or nil })
			if not ok or type(screen) ~= "table" then return nil, "missing" end
			return screen
		end
	end
	Phone.app(def.id, { ask = { open = asked("open"), action = asked("action") }, limit = { action = 0.3 } })
	for _, p in LM.players.getPlayers() do LM.network.send(p.source, "leonidamp:phone:page", "extra", app.public) end
	return true
end)
local function removeApp(id)
	if not extra[id] then return false end
	extra[id], Phone.apps[id] = nil, nil
	for _, p in LM.players.getPlayers() do LM.network.send(p.source, "leonidamp:phone:page", "extra", { id = id, gone = true }) end
	return true
end
provide("removeApp", removeApp)
provide("hasApp", function(id) return extra[id] ~= nil end)
LM.lifecycle.listen("other_resource_stopping", function(name)
	for id, app in table.clone(extra) do
		if app.resource == name then removeApp(id) end
	end
end)

-- Last: every file has named its tables by the time the server starts its scripts' first thread.
LM.lifecycle.listen("resource_started", function()
	LM.events.thread(function()
		for _, statement in schema do
			if not Phone.run(statement) then return end
		end
		Phone.ready = true
		emit("leonidamp:phone:ready")
		while true do
			for _, fn in hourly do
				local ok, err = pcall(fn)
				if not ok then print("error: phone: " .. tostring(err)) end
			end
			LM.events.wait(3600000)
		end
	end)
end)
