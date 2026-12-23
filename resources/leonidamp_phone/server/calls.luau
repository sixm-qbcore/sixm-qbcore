-- Calls: who talks with whom, how long it rings, the voice channel, what is kept of it (recents) and who is blocked.
-- A page only asks. Two people hear each other through the `voice` resource; without it nobody can call.

Phone.table([[CREATE TABLE IF NOT EXISTS phone_recents(id TEXT PRIMARY KEY, owner TEXT NOT NULL, peer TEXT NOT NULL,
	way INTEGER NOT NULL, state TEXT NOT NULL, seconds INTEGER NOT NULL, seen INTEGER NOT NULL, sent_at BIGINT NOT NULL)]])
Phone.table("CREATE INDEX IF NOT EXISTS phone_recents_owner ON phone_recents(owner, sent_at)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_blocks(owner TEXT NOT NULL, peer TEXT NOT NULL, PRIMARY KEY(owner, peer))")
Phone.hourly(function() Phone.run("DELETE FROM phone_recents WHERE sent_at<?", { Phone.expiry() }) end)

Phone.words({
	en = { noCall = "No incoming call.", noLine = "No current call.", answer = "Answer an incoming phone call", hangup = "End, cancel or decline a phone call" },
	fr = { noCall = "Aucun appel entrant.", noLine = "Aucun appel en cours.", answer = "Répondre à un appel", hangup = "Terminer, annuler ou refuser un appel" },
})

local KEPT = 100 -- calls in the list of a character
local PAUSE = 10 -- seconds between two calls that ring
local TOLD = 120 -- seconds until the same caller makes another notice of a missed call

-- Waits. Whether `owner` doesn't want to hear from `peer`.
function Phone.blocked(owner: string, peer: string): boolean
	return Phone.one("SELECT 1 AS yes FROM phone_blocks WHERE owner=? AND peer=?", { owner, peer }) ~= nil
end

---------------------------------------------------------------------------
-- Recents. way: 0 out, 1 in. state: talked, missed, declined, none (nobody answered)
---------------------------------------------------------------------------

local function missedOf(citizenid: string): number
	local row = Phone.one("SELECT COUNT(*) AS n FROM phone_recents WHERE owner=? AND seen=0 AND sent_at>=?", { citizenid, Phone.expiry() })
	return row and tonumber(row.n) or 0
end
local function record(owner: string, peer: string, way: number, state: string, seconds: number)
	local entry = { id = Phone.id(), way = way, state = state, seconds = seconds, at = os.time(), number = Phone.number(peer) }
	if not Phone.run("INSERT INTO phone_recents(id,owner,peer,way,state,seconds,seen,sent_at) VALUES(?,?,?,?,?,?,?,?)", { entry.id, owner, peer, way, state, seconds, if state == "missed" then 0 else 1, entry.at }) then return end
	Phone.run("DELETE FROM phone_recents WHERE owner=? AND id NOT IN (SELECT id FROM phone_recents WHERE owner=? ORDER BY sent_at DESC,id DESC LIMIT ?)", { owner, owner, KEPT })
	Phone.push(owner, "phone", "recent", entry)
end
local told = {} -- "owner peer" -> when
local function missed(owner: string, peer: string)
	record(owner, peer, 1, "missed", 0)
	Phone.badge(owner, "phone", missedOf(owner))
	local key = owner .. " " .. peer
	if told[key] and now() - told[key] < TOLD then return end
	told[key] = now()
	Phone.notify(owner, { app = "phone", title = Phone.nameFor(owner, peer), textKey = "n.missed", params = { tab = "recents" }, group = "call:" .. (Phone.number(peer) or "") })
end
LM.lifecycle.every(600000, function()
	for key, at in told do
		if now() - at > TOLD then told[key] = nil end
	end
end)

---------------------------------------------------------------------------
-- Lines. One for two people: parties[1] called parties[2].
---------------------------------------------------------------------------

local lines = {} -- source -> line
local serial = math.random(1, 90000000)

-- What a page is told: who, which way, since when.
local function seen(line, i: number)
	return { id = line.id, out = i == 1, number = line.digits[3 - i], active = line.channel ~= nil, since = line.since, till = line.till, muted = line.muted[i] == true }
end
local function connected(line): boolean
	for i, p in line.parties do
		if not Phone.can(p) or p.source ~= line.ids[i] then return false end
	end
	local first, second = player(line.ids[1]), player(line.ids[2])
	return first ~= nil and second ~= nil and first.zone == second.zone
end
-- The core draws this too (a strip on the screen, Answer and Hang up in the quick menu).
local function signal(line, mode: string?)
	for i, id in line.ids do
		LM.network.send(id, "leonidamp:phone:status", mode or (if i == 1 then "dialing" else "incoming"), line.digits[3 - i] or "")
		if mode ~= "idle" then Phone.push(line.parties[i], "phone", "call", seen(line, i)) end
	end
end
-- why: ended, declined, canceled, no_answer, interrupted. `quick`: the resource stops, nothing can wait any more.
local function finish(line, why: string, quick: boolean?)
	if not line or lines[line.ids[1]] ~= line then return end
	for _, id in line.ids do lines[id] = nil end
	signal(line, "idle")
	if line.channel then
		for _, id in line.ids do emit("voice:leave", id, line.channel) end
	end
	for i, p in line.parties do Phone.push(p, "phone", "over", { id = line.id, why = why, number = line.digits[3 - i], out = i == 1 }) end
	if quick then return end
	LM.events.thread(function()
		local caller, called = line.people[1], line.people[2]
		local seconds = if line.since then math.max(0, os.time() - line.since) else 0
		record(caller, called, 0, if line.channel then "talked" elseif why == "declined" then "declined" else "none", seconds)
		if line.channel or why == "declined" then
			record(called, caller, 1, if line.channel then "talked" else "declined", seconds)
		else
			missed(called, caller)
		end
	end)
end

-- Waits.
local function dial(p, number: any)
	if lines[p.source] then return nil, "on_call" end
	local peer = Phone.owner(number)
	if not peer then return nil, "unknown" end
	if peer == p.citizenid then return nil, "self" end
	if not Phone.voice() then return nil, "no_voice" end
	if Phone.blocked(p.citizenid, peer) then return nil, "you_blocked" end
	local shut = Phone.blocked(peer, p.citizenid)
	local digits = { Phone.number(p.citizenid), Phone.number(peer) }
	if not digits[1] or not digits[2] then return nil, "storage" end
	-- Time has gone by with the questions above.
	if not Phone.can(p) then return nil, "no_phone" end
	if lines[p.source] then return nil, "on_call" end
	local target = LM.players.getPlayerByCitizenId(peer)
	local why = nil
	local line
	if shut or not target or not Phone.can(target) then
		why = "away" -- somebody who blocked them is simply away
	elseif lines[target.source] then
		why = "busy"
	else
		line = { id = Phone.id(), parties = { p, target }, people = { p.citizenid, peer }, ids = { p.source, target.source }, digits = digits, muted = {}, untilTime = now() + Config.ring, till = os.time() + Config.ring }
		if not connected(line) then why = "away" end
	end
	if why then
		if not LM.events.cooldown(p.source, "phone:missed", 5) then return nil, "wait" end
		record(p.citizenid, peer, 0, "none", 0)
		if not shut then missed(peer, p.citizenid) end
		return nil, why
	end
	if not LM.events.cooldown(p.source, "ring", PAUSE) then return nil, "wait" end
	for _, src in line.ids do lines[src] = line end
	signal(line)
	return seen(line, 1)
end
local function answer(p, line)
	if not line or line.parties[2] ~= p or lines[p.source] ~= line or line.channel then return nil, "no_call" end
	if line.untilTime <= now() or not Phone.voice() or not connected(line) then
		finish(line, "interrupted")
		return nil, "no_call"
	end
	serial = (serial + 1) % 100000000
	line.channel, line.since = 1000000000 + serial, os.time()
	for _, user in line.parties do emit("voice:join", user.source, line.channel, "phone") end
	signal(line, "active")
	return seen(line, 2)
end
local function hang(p, line)
	if not line then return nil, "no_call" end
	finish(line, if line.channel then "ended" elseif line.parties[1] == p then "canceled" else "declined")
	return true
end
local function inspect(stop: boolean?)
	for src, line in table.clone(lines) do
		if src ~= line.ids[1] then continue end
		if stop then
			finish(line, "ended", true)
		elseif not line.channel and now() >= line.untilTime then
			finish(line, "no_answer")
		elseif not connected(line) then
			finish(line, "interrupted")
		end
	end
end
-- The phone is gone: thrown away, cuffs, death, or they left.
function Phone.lost(p, source: number?)
	local id = source or p and p.source
	if id then finish(lines[id], "interrupted") end
end
LM.lifecycle.listen("player_left", function(actor) finish(lines[actor.id], "interrupted") end)
LM.lifecycle.listen("resource_stopping", function() inspect(true) end)
LM.lifecycle.listen("other_resource_stopping", function(id)
	if id == "voice" then
		for _, line in table.clone(lines) do finish(line, "interrupted") end
	elseif id == "leonidamp_core" then
		inspect(true)
	end
end)
LM.lifecycle.every(1000, function() inspect() end)

LM.events.registerCommand("answer", { playersOnly = true, help = function() return Phone.say("answer") end }, function(ctx)
	if not answer(ctx.player, lines[ctx.source]) and Phone.present(ctx.player) then ctx.player:notify(Phone.say("noCall"), "error") end
end)
LM.events.registerCommand("hangup", { playersOnly = true, help = function() return Phone.say("hangup") end }, function(ctx)
	if not hang(ctx.player, lines[ctx.source]) then ctx.player:notify(Phone.say("noLine"), "error") end
end)

---------------------------------------------------------------------------
-- What a page may ask
---------------------------------------------------------------------------

-- A page that comes back in the middle of a call finds it: OS.state.call.
Phone.app("call", {
	state = function(p)
		local line = lines[p.source]
		return if line then seen(line, if line.parties[1] == p then 1 else 2) else false
	end,
})
-- Not in the state of "phone": that word is the item in their hand.
Phone.app("talk", { state = function(p) return { missed = missedOf(p.citizenid) } end })

Phone.app("phone", {
	limit = { call = 1, list = 0.3, answer = 0.5, decline = 0.5 },
	ask = {
		list = function(p)
			local rows = Phone.all("SELECT id,peer,way,state,seconds,seen,sent_at FROM phone_recents WHERE owner=? AND sent_at>=? ORDER BY sent_at DESC,id DESC LIMIT ?", { p.citizenid, Phone.expiry(), KEPT })
			if not rows then return nil, "storage" end
			Phone.preload(rows, "peer")
			local list = {}
			for _, r in rows do
				table.insert(list, { id = r.id, number = Phone.number(r.peer), way = tonumber(r.way), state = r.state, seconds = tonumber(r.seconds), fresh = tonumber(r.seen) == 0 or nil, at = tonumber(r.sent_at) })
			end
			return { list = list }
		end,
		seen = function(p)
			if not Phone.run("UPDATE phone_recents SET seen=1 WHERE owner=? AND seen=0", { p.citizenid }) then return nil, "storage" end
			Phone.badge(p, "phone", 0)
			return true
		end,
		-- Some calls of the list, or all of them.
		erase = function(p, d)
			if d.all == true then return Phone.run("DELETE FROM phone_recents WHERE owner=?", { p.citizenid }) ~= nil, "storage" end
			if type(d.ids) ~= "table" or #d.ids < 1 or #d.ids > KEPT then return nil, "invalid" end
			local marks, values = {}, { p.citizenid }
			for _, id in d.ids do
				if type(id) ~= "string" or #id > 40 then return nil, "invalid" end
				table.insert(marks, "?")
				table.insert(values, id)
			end
			return Phone.run("DELETE FROM phone_recents WHERE owner=? AND id IN (" .. table.concat(marks, ",") .. ")", values) ~= nil, "storage"
		end,
		call = function(p, d) return dial(p, d.number) end,
		answer = function(p) return answer(p, lines[p.source]) end,
		hang = function(p) return hang(p, lines[p.source]) end,
		-- Declined, with words to the caller if there are some.
		decline = function(p, d)
			local line = lines[p.source]
			if not line or line.channel or line.parties[2] ~= p then return nil, "no_call" end
			local caller = line.people[1]
			finish(line, "declined")
			local text = Phone.clean(d.text, Config.message)
			if text then return Phone.text(p, caller, text) end
			return true
		end,
		-- The other one doesn't hear them any more. Who stands beside them still does.
		mute = function(p, d)
			local line = lines[p.source]
			if not line or not line.channel then return nil, "no_call" end
			local i = if line.parties[1] == p then 1 else 2
			line.muted[i] = d.on == true
			emit("voice:join", p.source, line.channel, if line.muted[i] then "listen" else "phone")
			Phone.push(p, "phone", "call", seen(line, i))
			return seen(line, i)
		end,
	},
})
