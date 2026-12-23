-- The services of the city: wallet, bills, market, taxi, jobs, sos, identity, radio. Nothing is decided here: the resource
-- that owns a deed does it, with its own rights, limits and prices. It is asked through its export `phoneAsk`, which answers
-- later, by an event: an export may not wait.

local PATIENCE = 12000 -- ms, less than a game waits for its answer. What takes longer may still happen: nobody asks again

local waiting, serial = {}, 0 -- ticket -> who waits for it
LM.lifecycle.listen("leonidamp:phone:answer", function(ticket, answer)
	local done = waiting[ticket]
	if not done or type(answer) ~= "table" then return end
	waiting[ticket] = nil
	if answer.value ~= nil then done(answer.value) else done(nil, answer.why or "other", answer.words) end
end)
-- Waits. The answer of a partner, or nil, why and its words.
local function partner(name: string, p, what: string, args: any?)
	serial += 1
	local ticket = `city-{serial}-{math.random(1, 999999999)}`
	return LM.events.await(function(done)
		waiting[ticket] = done
		local ok, taken = pcall(call, "leonidamp_" .. name, "phoneAsk", p.source, p.citizenid, what, args or {}, ticket)
		if not ok or taken ~= true then
			waiting[ticket] = nil
			return done(nil, "missing")
		end
		if waiting[ticket] then
			LM.lifecycle.after(PATIENCE, function()
				if not waiting[ticket] then return end
				waiting[ticket] = nil
				done(nil, "timeout")
			end)
		end
		return
	end)
end
-- An `ask` that is one question to a partner; `fields` names what goes along, all else of the page stays here.
local function hand(name: string, what: string, fields: { string }?)
	return function(p, d)
		local args = {}
		for _, key in fields or {} do args[key] = d[key] end
		return partner(name, p, what, args)
	end
end
-- Many changes at once are one word to the phone.
local soon = {}
local function once(key: string, ms: number, fn)
	if soon[key] then return end
	soon[key] = true
	LM.lifecycle.after(ms, function()
		soon[key] = nil
		LM.events.thread(fn)
	end)
end
local function carrier(citizenid: any)
	local p = type(citizenid) == "string" and LM.players.getPlayerByCitizenId(citizenid)
	return p and Phone.carried(p) and p or nil
end

-- Waits. The nearest places of these kinds that are open to them.
local MOST = 12
local function nearest(p, kinds: { string })
	local at = p:position()
	if not at then return nil, "place" end
	local list = {}
	for _, kind in kinds do
		for _, spot in LM.registry.getPlaces(kind) or {} do
			local rule = spot.data or {}
			if rule.gang and rule.gang ~= p.gang.name or rule.job and rule.job ~= p.job.name then continue end
			table.insert(list, { id = spot.id, kind = kind, name = spot.label or spot.name, x = spot.x, y = spot.y, z = spot.z, away = math.floor(LM.sdk.distance(at, spot)) })
		end
	end
	table.sort(list, function(a, b) return a.away < b.away end)
	return { table.unpack(list, 1, math.min(MOST, #list)) }
end

---------------------------------------------------------------------------
-- Wallet
---------------------------------------------------------------------------

local paying = {} -- citizenid -> true: one payment at a time
-- Waits. From bank to bank, by leonidamp_banking: true, or nil, why and words. "timeout" is neither yes nor no: whoever
-- called this must not call it again by itself.
function Phone.pay(p, citizenid: any, amount: any, note: any?)
	local n = type(amount) == "number" and LM.sdk.int(amount, 1, Config.transfer) or nil
	if not n then return nil, "amount" end
	if type(citizenid) ~= "string" then return nil, "not_found" end
	if citizenid == p.citizenid then return nil, "same_person" end
	if not Phone.can(p) then return nil, "no_phone" end
	if paying[p.citizenid] or not LM.events.cooldown(p.source, "phone:pay", 2) then return nil, "slow" end
	local text = if note ~= nil and note ~= "" then Phone.clean(note, 40) else nil
	local me, name = p.citizenid, p.fullname
	paying[me] = true
	local ok, done, why, words = pcall(partner, "banking", p, "transfer", { to = citizenid, amount = n, note = text })
	paying[me] = nil
	if not ok then
		print("error: phone pay: " .. tostring(done))
		return nil, "timeout"
	end
	if not done then return nil, why, words end
	local sum = LM.currency(n)
	Phone.push(me, "wallet", "changed")
	Phone.push(citizenid, "wallet", "changed")
	-- The page has its answer first; the notices are written meanwhile.
	LM.events.thread(function()
		Phone.notify(citizenid, { app = "wallet", titleKey = "n.got", textKey = if text then "n.gotNote" else "n.gotText", fields = { sum = sum, name = name, note = text }, params = { tab = "home" } })
		Phone.notify(me, { app = "wallet", titleKey = "n.sent", textKey = "n.sentText", fields = { sum = sum, name = done.name }, params = { tab = "home" }, quiet = true })
	end)
	return true
end

local function company(p)
	local def = LM.sdk.shared.jobs[p.job.name]
	if not p.job.grade.isBoss or not def or not def.society or not Phone.running("leonidamp_society") then return nil end
	local balance = LM.society.balance(p.job.name)
	return balance and { label = def.label, balance = balance } or nil
end

Phone.app("wallet", {
	needs = "leonidamp_banking",
	limit = { history = 0.5, near = 0.7, who = 0.7, pay = 1, request = 2, people = 0.4 },
	state = function() return { max = Config.transfer, request = Phone.request ~= nil } end,
	ask = {
		history = function(p)
			local data, why, words = partner("banking", p, "history")
			if not data then return nil, why, words end
			-- What one message holds; the page adds up only what it was given, and says when there is more.
			local size = 0
			for i, e in data.list do
				size += 110 + #(e.text or "") + #(e.who or "") + #(e.note or "")
				if size > 26000 then
					data.list, data.more = { table.unpack(data.list, 1, i - 1) }, true
					break
				end
			end
			data.company = company(p)
			return data
		end,
		near = function(p) return nearest(p, { "bank", "atm" }) end,
		-- Their contacts, for whom to send to.
		people = function(p)
			local rows = Phone.all("SELECT peer,alias FROM phone_contacts WHERE owner_id=? ORDER BY alias LIMIT 200", { p.citizenid })
			if not rows then return nil, "storage" end
			Phone.preload(rows, "peer")
			local list = {}
			for _, row in rows do
				local number = Phone.number(row.peer)
				if number and row.peer ~= p.citizenid then table.insert(list, { name = row.alias, number = number }) end
			end
			return list
		end,
		-- Whose number it is, so that nobody pays a stranger by a slip of the finger.
		who = function(p, d)
			local id = Phone.owner(d.number)
			if not id then return nil, "number" end
			local who, why, words = partner("banking", p, "who", { to = id })
			if not who then return nil, why, words end
			-- Enough to notice a wrong number, not a way to learn whose every number is: "Marcus W."
			local first, rest = who.name:match("^(%S+)%s+(.+)$")
			local letter = rest and rest:match("^[%z\1-\127\194-\244][\128-\191]*")
			-- Who has an account chose how others see them.
			local account = nil
			if Phone.account then
				local fine, value = pcall(Phone.account, id)
				-- Hidden ones are only known by their own @name.
				account = if fine and type(value) == "table" and (not value.hidden or tostring(d.number):sub(1, 1) == "@") then value else nil
			end
			return { name = if account and type(account.name) == "string" and account.name ~= "" then account.name elseif letter then `{first} {letter}.` else who.name, number = Phone.number(id),
				handle = account and account.handle or nil, photo = account and account.photo or nil }
		end,
		pay = function(p, d)
			local id = Phone.owner(d.number)
			if not id then return nil, "number" end
			local ok, why, words = Phone.pay(p, id, d.amount, d.note)
			if not ok then return nil, why, words end
			return { bank = p:getMoney("bank") }
		end,
		request = function(p, d)
			if not Phone.request then return nil, "missing" end
			local id = Phone.owner(d.number)
			if not id then return nil, "number" end
			if id == p.citizenid then return nil, "same_person" end
			local n = type(d.amount) == "number" and LM.sdk.int(d.amount, 1, Config.transfer) or nil
			if not n then return nil, "amount" end
			return Phone.request(p, id, n, d.note and Phone.clean(d.note, 40) or nil)
		end,
	},
})

-- The bank tells of what comes and goes, as it happens. A paycheck is said, not kept: there are many.
LM.events.on("moneyChanged", function(p, account, _, delta, reason)
	if account ~= "bank" or not Phone.carried(p) then return end
	once("bank" .. p.citizenid, 400, function() Phone.push(p, "wallet", "changed") end)
	if reason == "salary" and type(delta) == "number" and delta > 0 then
		LM.events.thread(Phone.notify, p.citizenid, { app = "wallet", titleKey = "n.salary", textKey = "n.gotText", fields = { sum = LM.currency(delta) }, params = { tab = "moves" }, brief = true })
	end
end)

---------------------------------------------------------------------------
-- Bills
---------------------------------------------------------------------------

local function unpaid(citizenid: string): number
	local ok, n = pcall(call, "leonidamp_bills", "phoneCount", citizenid)
	return ok and tonumber(n) or 0
end
Phone.app("bills", {
	needs = "leonidamp_bills",
	limit = { list = 0.4, pay = 1, issue = 1, revoke = 0.5, people = 0.5 },
	state = function(p) return nil, unpaid(p.citizenid) end,
	ask = {
		list = hand("bills", "list"),
		pay = hand("bills", "pay", { "id", "account", "expected" }),
		people = hand("bills", "people"),
		issue = hand("bills", "issue", { "to", "amount", "what" }),
		revoke = hand("bills", "revoke", { "id" }),
	},
})
LM.lifecycle.listen("leonidamp:bills:changed", function(citizenid)
	if not carrier(citizenid) then return end
	once("bills" .. citizenid, 150, function()
		Phone.push(citizenid, "bills", "changed")
		Phone.badge(citizenid, "bills", unpaid(citizenid))
	end)
end)

---------------------------------------------------------------------------
-- Market: the ads of the city
---------------------------------------------------------------------------

Phone.app("market", {
	needs = "leonidamp_ads",
	limit = { list = 0.4, post = 1, remove = 0.5 },
	ask = {
		list = function(p)
			local data, why, words = partner("ads", p, "list")
			if not data then return nil, why, words end
			Phone.preload(data.list, "owner")
			for _, ad in data.list do
				-- Only of those who said so when they wrote it in a phone. Whose it is stays here.
				ad.number = ad.owner and Phone.number(ad.owner) or nil
				ad.owner = nil
			end
			return data
		end,
		post = hand("ads", "post", { "text", "company", "open", "expected" }),
		remove = hand("ads", "remove", { "id" }),
	},
})
LM.lifecycle.listen("leonidamp:ads:changed", function()
	once("ads", 200, function()
		for _, p in LM.players.getPlayers() do Phone.push(p, "market", "changed") end
	end)
end)

---------------------------------------------------------------------------
-- Taxi
---------------------------------------------------------------------------

local function fares(status): number return type(status) == "table" and type(status.open) == "table" and #status.open or 0 end
Phone.app("taxi", {
	needs = "leonidamp_taxi",
	limit = { status = 0.5, call = 1, cancel = 0.5, pay = 1, take = 0.5, leave = 0.5, look = 1 },
	-- At once with the phone: a ride goes on in the island.
	state = function(p)
		local status = partner("taxi", p, "status")
		return status, fares(status)
	end,
	ask = {
		status = hand("taxi", "status"),
		call = hand("taxi", "call"),
		cancel = hand("taxi", "cancel", { "id" }),
		pay = hand("taxi", "pay", { "id", "account", "expected" }),
		take = hand("taxi", "take", { "id" }),
		leave = hand("taxi", "leave"),
		look = hand("taxi", "look"),
	},
})
LM.lifecycle.listen("leonidamp:taxi:changed", function(citizenid)
	if not carrier(citizenid) then return end
	once("taxi" .. citizenid, 150, function()
		local p = carrier(citizenid)
		local status = p and partner("taxi", p, "status")
		if not status then return end
		Phone.push(citizenid, "taxi", "status", status)
		Phone.badge(citizenid, "taxi", fares(status))
	end)
end)

---------------------------------------------------------------------------
-- Jobs
---------------------------------------------------------------------------

local function wage(p): number?
	local def = LM.sdk.shared.jobs[p.job.name]
	for _, grade in def and def.grades or {} do
		if grade.level == p.job.grade.level then return grade.salary end
	end
	return nil
end
local function noted(name: string, p, what: string)
	local value = if Phone.running("leonidamp_" .. name) then partner(name, p, what) else nil
	return value or nil
end
Phone.app("jobs", {
	limit = { card = 0.4, duty = 1, list = 0.5, centers = 0.7, company = 0.4, answer = 0.7, set = 0.7 },
	ask = {
		card = function(p)
			local status = noted("jobs", p, "status")
			local mates = 0
			for _, other in LM.players.getPlayersByJob(p.job.name, true) do
				if other ~= p then mates += 1 end
			end
			return { pay = wage(p), duty = status, mates = mates, company = p.job.grade.isBoss and noted("jobcenter", p, "company") or nil }
		end,
		duty = hand("jobs", "duty", { "on" }),
		list = hand("jobcenter", "jobs"),
		centers = function(p) return nearest(p, { "jobcenter" }) end,
		company = hand("jobcenter", "company"),
		answer = hand("jobcenter", "answer", { "id", "yes" }),
		set = hand("jobcenter", "set", { "hiring", "line" }),
	},
})

---------------------------------------------------------------------------
-- SOS
---------------------------------------------------------------------------

-- How many calls of leonidamp_incidents are for this job, on duty.
local function active()
	local ok, list = pcall(call, "leonidamp_incidents", "active")
	return ok and type(list) == "table" and list or {}
end
local function meant(p, list): number
	local job, n = p.job, 0
	if not job.onDuty then return 0 end
	for _, one in list do
		if type(one.jobs) == "table" and (table.find(one.jobs, job.type) or table.find(one.jobs, job.name)) then n += 1 end
	end
	return n
end
Phone.app("sos", {
	limit = { help = 0.3, call = 1, calls = 0.4, act = 0.5 },
	state = function(p) return nil, meant(p, active()) end,
	ask = {
		help = function(p)
			local help, why, words = partner("jobs", p, "help")
			if not help then return nil, why, words end
			-- Whose part here it is to answer: they see the calls first.
			help.desk = (p.job.type == "law" or p.job.type == "medical") and Phone.running("leonidamp_incidents")
			help.open = meant(p, active())
			return help
		end,
		call = hand("jobs", "call", { "to", "text" }),
		calls = function(p)
			local data, why, words = partner("incidents", p, "calls")
			if not data then return nil, why, words end
			for _, one in data.list do
				local caller = one.from and LM.players.getPlayer(one.from.id)
				-- Whoever calls for help can be called back by those who go.
				one.number = caller and caller ~= p and Phone.carried(caller) and Phone.number(caller.citizenid) or nil
				one.from = one.from and one.from.name or nil
			end
			return data
		end,
		act = hand("incidents", "act", { "id", "act" }),
	},
})
local badged = {} -- source -> the number on their badge
LM.lifecycle.listen("leonidamp:incidents:changed", function()
	once("sos", 250, function()
		local list = active()
		for _, p in LM.players.getPlayers() do
			local n = meant(p, list)
			if n == 0 and (badged[p.source] or 0) == 0 then continue end
			badged[p.source] = n
			Phone.push(p, "sos", "changed")
			Phone.badge(p, "sos", n)
		end
	end)
end)
LM.events.on("playerUnloaded", function(_, _, source) badged[source or 0] = nil end)
-- Another job, or on and off duty: other calls and fares are theirs.
LM.events.on("jobChanged", function(p)
	once("job" .. p.citizenid, 300, function()
		if not Phone.present(p) or not Phone.carried(p) then return end
		badged[p.source] = meant(p, active())
		Phone.badge(p, "sos", badged[p.source])
		Phone.push(p, "sos", "changed")
		if Phone.running("leonidamp_bills") then Phone.push(p, "bills", "changed") end
		local status = Phone.running("leonidamp_taxi") and partner("taxi", p, "status")
		if status then
			Phone.push(p, "taxi", "status", status)
			Phone.badge(p, "taxi", fares(status))
		end
	end)
end)

---------------------------------------------------------------------------
-- Their vehicles: towed away, or somebody at the lock
---------------------------------------------------------------------------

Phone.words({
	en = { towed = "Impounded", towedText = "{plate} stands at the impound. Getting it back costs {fee}.", alarm = "Car alarm", alarmText = "Somebody is at your {label}, {plate}." },
	fr = { towed = "À la fourrière", towedText = "{plate} est à la fourrière. La reprendre coûte {fee}.", alarm = "Alarme", alarmText = "Quelqu'un touche à votre {label}, {plate}." },
})
LM.lifecycle.listen("leonidamp:vehicleImpounded", function(citizenid, v)
	if type(citizenid) ~= "string" or type(v) ~= "table" then return end
	LM.events.thread(Phone.notify, citizenid, { app = "cars", title = `{Phone.say("towed")}: {v.label or v.plate}`, text = Phone.say("towedText", { plate = tostring(v.plate), fee = LM.currency(tonumber(v.fee) or 0) }) })
end)
-- leonidamp_keys: the alarm goes off, not at every try.
LM.lifecycle.listen("leonidamp_keys:alarm", function(source, v)
	if type(v) ~= "table" or type(v.citizenid) ~= "string" then return end
	local thief = LM.players.getPlayer(source)
	if thief and thief.citizenid == v.citizenid then return end
	LM.events.thread(Phone.notify, v.citizenid, { app = "cars", title = Phone.say("alarm"), text = Phone.say("alarmText", { label = tostring(v.label), plate = tostring(v.plate) }) })
end)

---------------------------------------------------------------------------
-- Papers and radio
---------------------------------------------------------------------------

Phone.app("identity", {
	needs = "leonidamp_id",
	limit = { card = 0.5, people = 0.5, show = 1 },
	ask = { card = hand("id", "card"), people = hand("id", "people"), show = hand("id", "show", { "to" }) },
})
Phone.app("radio", {
	needs = "leonidamp_radio",
	limit = { status = 0.3, tune = 0.4, say = 0.5 },
	ask = { status = hand("radio", "status"), tune = hand("radio", "tune", { "to" }), say = hand("radio", "say", { "text" }) },
})
