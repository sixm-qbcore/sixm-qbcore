-- Contacts, messages (between two and in groups) and mail. The tables of the phone before this one stay the store; what is
-- new about them (read, pinned, reactions, ...) has tables of its own.
--
-- Mail for other resources, to anybody, there or away:
--   call("leonidamp_phone", "mail", citizenid, { from = "Leonida Hall", subject = "Your permit", body = "Several lines.",
--       actions = { { label = "See my papers", app = "identity" }, { label = "Show the way", x = 10, y = 20, z = 3 } } })
--   or without an answer: emit("leonidamp:phone:mail", citizenid, letter)
-- At most three actions: one opens an app (params: a small table), or sets a waypoint. Letters are kept for Config.days.

local BASE = "phone_threads" -- its row ('*','*') says since when this phone runs: what is older counts as read
local SMS, CHAT = "phone_sms", "phone_chat"
for _, statement in {
	"CREATE TABLE IF NOT EXISTS phone_contacts (owner_id TEXT NOT NULL, peer TEXT NOT NULL, alias TEXT NOT NULL, PRIMARY KEY(owner_id, peer))",
	"CREATE TABLE IF NOT EXISTS phone_sms (sender TEXT NOT NULL, recipient TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_incoming ON phone_sms(recipient, sent_at)",
	"CREATE INDEX IF NOT EXISTS phone_outgoing ON phone_sms(sender, sent_at)",
	"CREATE INDEX IF NOT EXISTS phone_expiry ON phone_sms(sent_at)",
	"CREATE TABLE IF NOT EXISTS phone_groups(group_id TEXT PRIMARY KEY, owner TEXT NOT NULL, title TEXT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_group_owner ON phone_groups(owner)",
	"CREATE TABLE IF NOT EXISTS phone_members(group_id TEXT NOT NULL, member TEXT NOT NULL, accepted INTEGER NOT NULL, PRIMARY KEY(group_id,member))",
	"CREATE INDEX IF NOT EXISTS phone_memberships ON phone_members(member,group_id)",
	"CREATE TABLE IF NOT EXISTS phone_chat(group_id TEXT NOT NULL, post_id TEXT PRIMARY KEY, sender TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_thread ON phone_chat(group_id,sent_at,post_id)",
	"CREATE INDEX IF NOT EXISTS phone_chat_expiry ON phone_chat(sent_at)",
	-- New with LeonidaOS. thread: the other's character, a group, or '*' (when they last had a phone on).
	"CREATE TABLE IF NOT EXISTS phone_threads(owner TEXT NOT NULL, thread TEXT NOT NULL, read_at BIGINT NOT NULL, cleared_at BIGINT NOT NULL, pinned INTEGER NOT NULL, muted INTEGER NOT NULL, PRIMARY KEY(owner,thread))",
	"CREATE INDEX IF NOT EXISTS phone_threads_thread ON phone_threads(thread)",
	-- msg: "<sender>:<sent_at>" of a message between two, the post_id in a group.
	"CREATE TABLE IF NOT EXISTS phone_hidden(owner TEXT NOT NULL, msg TEXT NOT NULL, sent_at BIGINT NOT NULL, PRIMARY KEY(owner,msg))",
	"CREATE TABLE IF NOT EXISTS phone_marks(msg TEXT NOT NULL, who TEXT NOT NULL, mark TEXT NOT NULL, sent_at BIGINT NOT NULL, PRIMARY KEY(msg,who))",
	-- Money somebody asked for. state: 0 open, 1 paid, 2 refused or taken back
	"CREATE TABLE IF NOT EXISTS phone_asks(id TEXT PRIMARY KEY, sender TEXT NOT NULL, payer TEXT NOT NULL, amount BIGINT NOT NULL, state INTEGER NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE TABLE IF NOT EXISTS phone_people(owner TEXT NOT NULL, peer TEXT NOT NULL, favourite INTEGER NOT NULL, note TEXT NOT NULL, photo TEXT NOT NULL, hue INTEGER NOT NULL, PRIMARY KEY(owner,peer))",
	"CREATE TABLE IF NOT EXISTS phone_mail(id TEXT PRIMARY KEY, owner TEXT NOT NULL, sender TEXT NOT NULL, subject TEXT NOT NULL, body TEXT NOT NULL, actions TEXT NOT NULL, seen INTEGER NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_mail_owner ON phone_mail(owner, sent_at)",
	-- Letters between people: who wrote one that lies in phone_mail, and what somebody sent.
	"CREATE TABLE IF NOT EXISTS phone_mail_from(id TEXT PRIMARY KEY, owner TEXT NOT NULL, author TEXT NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_mail_from_owner ON phone_mail_from(owner, sent_at)",
	"CREATE TABLE IF NOT EXISTS phone_mail_sent(id TEXT PRIMARY KEY, owner TEXT NOT NULL, recipient TEXT NOT NULL, subject TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)",
	"CREATE INDEX IF NOT EXISTS phone_mail_sent_owner ON phone_mail_sent(owner, sent_at)",
} do
	Phone.table(statement)
end
Phone.hourly(function()
	for _, name in { SMS, CHAT, "phone_hidden", "phone_marks", "phone_asks", "phone_mail", "phone_mail_from", "phone_mail_sent" } do
		Phone.run("DELETE FROM " .. name .. " WHERE sent_at<?", { Phone.expiry() })
	end
end)

local LETTERS = 100 -- of a character, from the city; and as many each from people and sent
local JOINED = 30 -- groups somebody may be in or invited to
local PAGE = 30 -- messages in one answer, and no more than
local ROOM = 21000 -- bytes
local MARKS = { heart = true, up = true, laugh = true, wow = true, sad = true, fire = true }

local function int(row, field: string): number return row and tonumber(row[field]) or 0 end
local function marksFor(list): string return string.rep("?,", #list - 1) .. "?" end
local function cut(text: string, max: number): string
	if (utf8.len(text) or 0) <= max then return text end
	return text:sub(1, utf8.offset(text, max + 1) - 1) .. "…"
end

---------------------------------------------------------------------------
-- Contacts
---------------------------------------------------------------------------

-- Waits. What somebody shows of their Leonida ID to people who don't know them: {handle, name, photo}, or nil. What may be
-- seen is up to server/apps/account.luau, which leaves out the rest.
local function cardOf(citizenid: string)
	local a = Phone.account and Phone.account(citizenid)
	if type(a) ~= "table" or a.hidden == true or a.private == true or not (a.handle or a.name) then return nil end
	return { handle = a.handle, name = a.name and cut(a.name, 40) or nil, photo = a.photo }
end
-- Waits. Many accounts in one question.
local function know(ids) if Phone.accounts then Phone.accounts(ids) end end
-- Waits. What `owner` calls them; what a stranger shows of their account, or the number.
function Phone.nameFor(owner: string, peer: string): string
	local row = Phone.one("SELECT alias FROM phone_contacts WHERE owner_id=? AND peer=?", { owner, peer })
	if row then return row.alias end
	local card = cardOf(peer)
	return card and (card.name or "@" .. card.handle) or Phone.number(peer) or "?"
end

local function save(owner: string, peer: string, name: string)
	local count = Phone.run([[INSERT INTO phone_contacts(owner_id,peer,alias)
		SELECT ?,?,? WHERE (SELECT COUNT(*) FROM phone_contacts WHERE owner_id=?) < ?
		OR EXISTS(SELECT 1 FROM phone_contacts WHERE owner_id=? AND peer=?)
		ON CONFLICT(owner_id,peer) DO UPDATE SET alias = excluded.alias]], { owner, peer, name, owner, Config.contacts, owner, peer })
	if not count then return nil, "storage" end
	if count == 0 then return nil, "contacts_full" end
	return true
end
-- Waits. The person behind a number or @handle a page sent; nobody can be their own peer.
local function peerOf(p, number: any)
	local peer = Phone.owner(number)
	if not peer then return nil, "unknown" end
	if peer == p.citizenid then return nil, "self" end
	return peer
end

local offers = {} -- id -> {from, to, till}: numbers that wait for a yes
Phone.app("contacts", {
	limit = { save = 0.5, share = 2, near = 0.5, find = 0.7, cards = 0.4 },
	ask = {
		-- Everything a list needs; notes come with `card`.
		list = function(p)
			local me = p.citizenid
			local rows = Phone.all([[SELECT c.peer,c.alias,e.favourite,e.photo,e.hue FROM phone_contacts c
				LEFT JOIN phone_people e ON e.owner=c.owner_id AND e.peer=c.peer WHERE c.owner_id=? ORDER BY c.alias LIMIT ?]], { me, Config.contacts })
			local blocks = rows and Phone.all("SELECT peer FROM phone_blocks WHERE owner=? LIMIT 200", { me })
			if not blocks then return nil, "storage" end
			Phone.preload(rows, "peer")
			Phone.preload(blocks, "peer")
			local list, blocked = {}, {}
			for _, r in rows do
				table.insert(list, { number = Phone.number(r.peer), name = r.alias, favourite = int(r, "favourite") == 1, photo = r.photo ~= "" and r.photo or nil, hue = r.hue and int(r, "hue") >= 0 and int(r, "hue") or nil })
			end
			for _, r in blocks do table.insert(blocked, Phone.number(r.peer)) end
			return { list = list, blocked = blocked, most = Config.contacts }
		end,
		card = function(p, d)
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			local row = Phone.one("SELECT note FROM phone_people WHERE owner=? AND peer=?", { p.citizenid, peer })
			return { note = row and row.note or "" }
		end,
		-- Whether somebody has this number or @handle, before it is saved or written to.
		find = function(p, d)
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			local card = cardOf(peer) or {}
			card.number = Phone.number(peer)
			return card
		end,
		-- Strangers in a list: what their accounts show. {number, handle, name, photo} of those that show something.
		cards = function(p, d)
			if type(d.numbers) ~= "table" or #d.numbers > 40 then return nil, "invalid" end
			local ids, list = {}, {}
			for _, number in d.numbers do
				local id = type(number) == "string" and number:match("^%d%d%d%d%d%d$") and Phone.owner(number)
				if id then ids[number] = id end
			end
			know(ids)
			for number, id in ids do
				local card = cardOf(id)
				if card then
					card.number = number
					table.insert(list, card)
				end
			end
			return { list = list }
		end,
		-- New, or changed: only what is sent changes.
		save = function(p, d)
			local me = p.citizenid
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			local name = Phone.clean(d.name, 24)
			if not name then return nil, "name" end
			local note = if type(d.note) == "string" and #d.note > 0 then Phone.clean(d.note, 200, true) else ""
			local hue = if d.hue == nil then -1 else LM.sdk.int(d.hue, 0, 359)
			local photo = if d.photo == nil then "" elseif type(d.photo) == "string" and #d.photo <= 40 and d.photo:match("^[%w%-_]+$") then d.photo else nil
			if not note or not hue or not photo then return nil, "invalid" end
			if not Phone.can(p) then return nil, "no_phone" end
			local ok, no = save(me, peer, name)
			if not ok then return nil, no end
			if not Phone.run([[INSERT INTO phone_people(owner,peer,favourite,note,photo,hue) VALUES(?,?,0,?,?,?)
				ON CONFLICT(owner,peer) DO UPDATE SET note=excluded.note, photo=excluded.photo, hue=excluded.hue]], { me, peer, note, photo, hue }) then return nil, "storage" end
			return { number = Phone.number(peer), name = name }
		end,
		remove = function(p, d)
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			if not Phone.run("DELETE FROM phone_contacts WHERE owner_id=? AND peer=?", { p.citizenid, peer }) then return nil, "storage" end
			Phone.run("DELETE FROM phone_people WHERE owner=? AND peer=?", { p.citizenid, peer })
			return true
		end,
		favourite = function(p, d)
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			if not Phone.one("SELECT 1 AS yes FROM phone_contacts WHERE owner_id=? AND peer=?", { p.citizenid, peer }) then return nil, "not_found" end
			return Phone.run([[INSERT INTO phone_people(owner,peer,favourite,note,photo,hue) VALUES(?,?,?,'','',-1)
				ON CONFLICT(owner,peer) DO UPDATE SET favourite=excluded.favourite]], { p.citizenid, peer, d.on == true and 1 or 0 }) ~= nil, "storage"
		end,
		-- No calls and no messages from them; they aren't told.
		block = function(p, d)
			local peer, why = peerOf(p, d.number)
			if not peer then return nil, why end
			if d.on == true then
				local ok = Phone.run([[INSERT INTO phone_blocks(owner,peer) SELECT ?,? WHERE (SELECT COUNT(*) FROM phone_blocks WHERE owner=?) < 200
					ON CONFLICT DO NOTHING]], { p.citizenid, peer, p.citizenid })
				return ok ~= nil, "storage"
			end
			return Phone.run("DELETE FROM phone_blocks WHERE owner=? AND peer=?", { p.citizenid, peer }) ~= nil, "storage"
		end,
		-- Who stands beside them and has a phone.
		near = function(p)
			local list = {}
			for _, them in LM.players.nearbyPlayers(p.source, Config.share) do
				if #list < 12 and Phone.can(them) then table.insert(list, { source = them.source, name = them.fullname }) end
			end
			return { list = list }
		end,
		share = function(p, d)
			local them = type(d.source) == "number" and LM.players.getPlayer(d.source)
			if not them or them == p or not Phone.can(them) then return nil, "gone" end
			if not p:isNear(them, Config.share + 1) or Phone.blocked(them.citizenid, p.citizenid) then return nil, "gone" end
			local number = Phone.number(p.citizenid)
			if not number then return nil, "storage" end
			local id = Phone.id()
			offers[id] = { from = p.citizenid, to = them.citizenid, name = cut(p.fullname, 23), till = now() + 90 }
			Phone.push(them, "contacts", "offer", { id = id, name = p.fullname, number = number })
			return true
		end,
		-- Their yes or no to a number.
		take = function(p, d)
			local offer = type(d.id) == "string" and offers[d.id]
			if not offer or offer.to ~= p.citizenid or offer.till < now() then return nil, "gone" end
			offers[d.id] = nil
			if d.yes ~= true then return true end
			local name = Phone.clean(offer.name, 24) or Phone.number(offer.from)
			local ok, why = save(p.citizenid, offer.from, name)
			if not ok then return nil, why end
			Phone.push(offer.from, "contacts", "taken", { name = p.fullname })
			return { number = Phone.number(offer.from), name = name }
		end,
	},
})
LM.lifecycle.every(60000, function()
	for id, offer in offers do
		if offer.till < now() then offers[id] = nil end
	end
end)

---------------------------------------------------------------------------
-- What is in a message. Attachments are "[[kind:{...}]]" before the text, and only the server writes them (Phone.clean).
-- re: an answer to another one. photo, place, contact, paid, ask; sys: what happened in a group.
---------------------------------------------------------------------------

local since = 0 -- when this phone began: before it "[[" was just text
local function tag(kind: string, data): string
	return "[[" .. kind .. ":" .. (json.encode(data):gsub("%]%]", "]\\u005d")) .. "]]"
end
local function untag(body: string, kinds: string)
	local kind, inner, rest = body:match("^%[%[(" .. kinds .. "):(.-)%]%](.*)$")
	if not kind then return nil end
	local ok, data = pcall(json.decode, inner)
	if not ok or type(data) ~= "table" then return nil end
	return data, rest, kind
end
-- body -> text, kind, data, answered
local function open(body: string, at: number)
	local x, y, z = body:match("^Location: X (%-?[%d%.]+), Y (%-?[%d%.]+), Z (%-?[%d%.]+)$")
	if x then return "", "place", { x = tonumber(x), y = tonumber(y), z = tonumber(z) }, nil end
	if at < since then return body, nil, nil, nil end
	local re, rest = untag(body, "re")
	if re then body = rest end
	local data, text, kind = untag(body, "%l+")
	if data then return text, kind, data, re end
	return body, nil, nil, re
end

-- One message as the page of `me` gets it. `m`: {id, sender, body, sent_at}
local function item(me: string, m)
	local at = int(m, "sent_at")
	local text, kind, data, re = open(m.body, at)
	local one = { id = m.id, at = at, out = m.sender == me, number = if m.sender ~= me then Phone.number(m.sender) else nil, text = text, kind = kind, data = data }
	if re then
		one.re = { id = if re.at then (if re.s == me then "o" else "i") .. ("%d"):format(re.at) else re.id, out = re.s == me, number = if re.s ~= me then Phone.number(re.s) else nil, text = re.t, kind = re.k }
	end
	return one
end
-- The name a message has in the tables.
local function keyOf(me: string, peer: string?, id: string): string?
	if not peer then return id end
	local way, at = id:match("^([oi])(%d+)$")
	return way and (if way == "o" then me else peer) .. ":" .. at
end
local HIDDEN = "NOT EXISTS(SELECT 1 FROM phone_hidden h WHERE h.owner=? AND h.msg="
local SMS_ID, CHAT_ID = "s.sender||':'||s.sent_at)", "c.post_id)"

---------------------------------------------------------------------------
-- Threads: what is read, pinned, quiet, thrown away
---------------------------------------------------------------------------

local FIELDS = { read_at = 3, cleared_at = 4, pinned = 5, muted = 6 }
local function set(owner: string, thread: string, field: string, value: number)
	local values = { owner, thread, 0, 0, 0, 0 }
	values[FIELDS[field]] = value
	-- Reading only goes forward.
	local later = if field == "read_at" then " WHERE phone_threads.read_at<excluded.read_at" else ""
	return Phone.run(`INSERT INTO phone_threads(owner,thread,read_at,cleared_at,pinned,muted) VALUES(?,?,?,?,?,?) ON CONFLICT(owner,thread) DO UPDATE SET {field}=excluded.{field}{later}`, values)
end
Phone.hourly(function()
	if since > 0 then return end
	set("*", "*", "read_at", 1)
	Phone.run("UPDATE " .. BASE .. " SET read_at=? WHERE owner='*' AND thread='*' AND read_at=1", { os.time() })
	since = int(Phone.one("SELECT read_at FROM " .. BASE .. " WHERE owner='*' AND thread='*'"), "read_at")
end)

local MINE = "(SELECT group_id FROM phone_groups WHERE owner=? UNION ALL SELECT group_id FROM phone_members WHERE member=? AND accepted=1)"
-- Waits. thread -> how many they haven't read, and all together (not the quiet ones).
local function unread(me: string)
	local from, out, all = math.max(since, Phone.expiry()), {}, 0
	local rows = Phone.all([[SELECT s.sender AS thread, COALESCE(MAX(t.muted),0) AS muted, COUNT(*) AS n FROM phone_sms s
		LEFT JOIN phone_threads t ON t.owner=s.recipient AND t.thread=s.sender
		WHERE s.recipient=? AND s.sender<>? AND s.sent_at>=? AND s.sent_at>COALESCE(t.read_at,0) AND s.sent_at>COALESCE(t.cleared_at,0) AND ]] .. HIDDEN .. SMS_ID .. " GROUP BY s.sender", { me, me, from, me }) or {}
	for _, r in Phone.all([[SELECT c.group_id AS thread, COALESCE(MAX(t.muted),0) AS muted, COUNT(*) AS n FROM phone_chat c
		LEFT JOIN phone_threads t ON t.owner=? AND t.thread=c.group_id
		WHERE c.group_id IN ]] .. MINE .. " AND c.sender<>? AND c.sent_at>=? AND c.sent_at>COALESCE(t.read_at,0) AND c.sent_at>COALESCE(t.cleared_at,0) AND " .. HIDDEN .. CHAT_ID .. " GROUP BY c.group_id", { me, me, me, me, from, me }) or {} do
		table.insert(rows, r)
	end
	for _, r in rows do
		out[r.thread] = int(r, "n")
		if int(r, "muted") == 0 then all += int(r, "n") end
	end
	return out, all + int(Phone.one("SELECT COUNT(*) AS n FROM phone_members WHERE member=? AND accepted=0", { me }), "n")
end

local watching = {} -- source -> the thread they look at now: no notice for that one
local reached = {} -- citizenid -> until when everything has got to their phone
LM.events.on("playerUnloaded", function(p, _, source)
	watching[source or p.source or 0] = nil
	reached[p.citizenid] = os.time()
	if Phone.ready then set(p.citizenid, "*", "read_at", os.time()) end
end)
-- Waits.
local function reachedAt(citizenid: string): number
	local p = LM.players.getPlayerByCitizenId(citizenid)
	if p and Phone.can(p) then return os.time() + 60 end
	if not reached[citizenid] then reached[citizenid] = int(Phone.one("SELECT read_at FROM phone_threads WHERE owner=? AND thread='*'", { citizenid }), "read_at") end
	return reached[citizenid]
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

-- Sender or group -> time of the newest. No two messages of a sender have the same time (it is their name), and no two of a
-- group: "read up to" is exact then.
local last = {}
local function stamp(sender: string, gid: string?): number
	local at = math.max(os.time(), (last[sender] or 0) + 1, (gid and last[gid] or 0) + 1)
	last[sender] = at
	if gid then last[gid] = at end
	return at
end
LM.lifecycle.every(600000, function()
	for id, at in last do
		if at < os.time() - 60 then last[id] = nil end
	end
end)

-- What a notice says about it: words, or a key of the page.
local function brief(body: string, at: number)
	local text, kind = open(body, at)
	if kind and text == "" then return nil, "p." .. kind end
	return cut(text:gsub("\n", " "), 120), nil
end

-- Waits. From p to another character. Gives the message as p's page shows it.
local function direct(p, peer: string, body: string, silent: boolean?)
	local me = p.citizenid
	if not LM.players.getPlayerByCitizenId(peer) and not LM.players.getCharacter(peer) then return nil, "unknown" end
	if Phone.blocked(me, peer) then return nil, "you_blocked" end
	local shut = Phone.blocked(peer, me)
	if not Phone.present(p) then return nil, "no_phone" end
	local at = stamp(me)
	-- Somebody who blocked them never sees it, and isn't given away: it just doesn't arrive.
	if shut and not Phone.run("INSERT INTO phone_hidden(owner,msg,sent_at) VALUES(?,?,?) ON CONFLICT DO NOTHING", { peer, `{me}:{at}`, at }) then return nil, "storage" end
	if Phone.run("INSERT INTO phone_sms(sender,recipient,body,sent_at) VALUES(?,?,?,?)", { me, peer, body, at }) ~= 1 then return nil, "storage" end
	local mine = item(me, { id = "o" .. at, sender = me, body = body, sent_at = at })
	if shut then return mine end
	local number = Phone.number(me)
	local row = Phone.one("SELECT muted FROM phone_threads WHERE owner=? AND thread=?", { peer, me })
	local muted = int(row, "muted") == 1
	local them = LM.players.getPlayerByCitizenId(peer)
	mine.got = them ~= nil and Phone.can(them)
	if them then Phone.push(them, "messages", "new", { number = number, muted = muted, item = item(peer, { id = "i" .. at, sender = me, body = body, sent_at = at }) }) end
	if not muted and not silent and not (them and watching[them.source] == me) then
		local text, textKey = brief(body, at)
		Phone.notify(peer, { app = "messages", title = Phone.nameFor(peer, me), text = text, textKey = textKey, params = { number = number }, group = "sms:" .. (number or "") })
	end
	return mine
end

local function groupOf(me: string, gid: any)
	if type(gid) ~= "string" or #gid > 40 then return nil end
	return Phone.one([[SELECT g.group_id,g.owner,g.title,1 AS accepted FROM phone_groups g WHERE g.group_id=? AND (g.owner=?
		OR EXISTS(SELECT 1 FROM phone_members m WHERE m.group_id=g.group_id AND m.member=? AND m.accepted=1))]], { gid, me, me })
end
-- Waits. Everybody in it, the owner first: {id, joined}
local function membersOf(g)
	local list = { { id = g.owner, joined = true } }
	for _, m in Phone.all("SELECT member,accepted FROM phone_members WHERE group_id=? ORDER BY member LIMIT ?", { g.group_id, Config.members }) or {} do
		if m.member ~= g.owner then table.insert(list, { id = m.member, joined = int(m, "accepted") == 1 }) end
	end
	Phone.preload(list, "id")
	return list
end
-- Waits. Into a group; `g` as groupOf gave it. The rows decide again whether they are still in it.
local function post(p, g, body: string, silent: boolean?)
	local me, gid, id = p.citizenid, g.group_id, Phone.id()
	local at = stamp(me, gid)
	local count = Phone.run([[INSERT INTO phone_chat(group_id,post_id,sender,body,sent_at)
		SELECT ?,?,?,?,? WHERE EXISTS(SELECT 1 FROM phone_groups WHERE group_id=? AND owner=?)
		OR EXISTS(SELECT 1 FROM phone_members WHERE group_id=? AND member=? AND accepted=1)]], { gid, id, me, body, at, gid, me, gid, me })
	if count ~= 1 then return nil, if count then "not_in" else "storage" end
	local m = { id = id, sender = me, body = body, sent_at = at }
	Phone.number(me)
	local here, marks, values = {}, {}, {}
	for _, one in membersOf(g) do
		local them = one.joined and one.id ~= me and LM.players.getPlayerByCitizenId(one.id)
		if them then
			table.insert(here, them)
			table.insert(values, one.id)
		end
	end
	if #here == 0 then return item(me, m) end
	marks = marksFor(values)
	local names, quiet = {}, {}
	for _, r in Phone.all("SELECT owner,muted FROM phone_threads WHERE thread=? AND owner IN (" .. marks .. ")", { gid, table.unpack(values) }) or {} do quiet[r.owner] = int(r, "muted") == 1 end
	if not silent then
		for _, r in Phone.all("SELECT owner_id,alias FROM phone_contacts WHERE peer=? AND owner_id IN (" .. marks .. ")", { me, table.unpack(values) }) or {} do names[r.owner_id] = r.alias end
	end
	local text, textKey = brief(body, at)
	local card = not silent and cardOf(me)
	local shown = card and (card.name or "@" .. card.handle) or Phone.number(me)
	for _, them in here do
		local who = them.citizenid
		Phone.push(them, "messages", "new", { group = gid, title = g.title, muted = quiet[who] == true, item = item(who, m) })
		if not silent and not quiet[who] and watching[them.source] ~= gid then
			local name = names[who] or shown
			Phone.notify(who, { brief = true, app = "messages", title = g.title, text = if text then `{name}: {text}` else name, textKey = if text then nil else textKey, params = { group = gid }, group = "chat:" .. gid })
		end
	end
	return item(me, m)
end
local function told(g, event: string, data, more: string?)
	for _, one in membersOf(g) do Phone.push(one.id, "messages", event, data) end
	if more then Phone.push(more, "messages", event, data) end
end

-- For the other apps, and for "decline with a message". Both wait.
function Phone.text(p, citizenid: string, text: string) return direct(p, citizenid, text) end
-- kind: photo {id}, place {x, y, z}, contact {n, a}, paid {amount, note}
function Phone.attach(p, citizenid: string, kind: string, data, silent: boolean?) return direct(p, citizenid, tag(kind, data), silent) end

-- Where a page wants to write: the other character, or a group.
local function target(p, d)
	if d.group ~= nil then
		local g = groupOf(p.citizenid, d.group)
		if not g then return nil, nil, "not_in" end
		return nil, g, nil
	end
	local peer, why = peerOf(p, d.number)
	return peer, nil, why
end
local function deliver(p, peer: string?, g, body: string, silent: boolean?)
	if not Phone.can(p) then return nil, "no_phone" end
	if g then return post(p, g, body, silent) end
	return direct(p, peer :: string, body, silent)
end
-- The message a page means, out of this conversation.
local function find(p, peer: string?, g, id: any)
	if type(id) ~= "string" or #id > 40 then return nil end
	if g then return Phone.one("SELECT post_id AS id,sender,body,sent_at FROM phone_chat WHERE post_id=? AND group_id=?", { id, g.group_id }) end
	local way, at = id:match("^([oi])(%d+)$")
	if not way or #at > 12 then return nil end
	local from, to = p.citizenid, peer
	if way == "i" then from, to = peer, p.citizenid end
	local row = Phone.one("SELECT sender,body,sent_at FROM phone_sms WHERE sender=? AND recipient=? AND sent_at=?", { from, to, tonumber(at) })
	if row then row.id = id end
	return row
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

local function preview(me: string, m, into)
	local text, kind, data = open(m.body, int(m, "sent_at"))
	into.at, into.out, into.text, into.kind = int(m, "sent_at"), m.sender == me, cut(text:gsub("\n", " "), 80), kind
	into.what = kind == "sys" and data.w or nil
	if m.sender ~= me and into.group then into.from = Phone.number(m.sender) end
end
local function conversations(p)
	local me, from = p.citizenid, Phone.expiry()
	local peers = Phone.all([[SELECT s.peer, MAX(s.sent_at) AS last_at FROM (
			SELECT sender AS peer, sender, sent_at FROM phone_sms WHERE recipient=? AND sender<>recipient AND sent_at>=?
			UNION ALL SELECT recipient AS peer, sender, sent_at FROM phone_sms WHERE sender=? AND sender<>recipient AND sent_at>=?) AS s
		WHERE ]] .. HIDDEN .. SMS_ID .. " GROUP BY s.peer ORDER BY last_at DESC LIMIT 60", { me, from, me, from, me })
	local groups = peers and Phone.all([[SELECT group_id,owner,title,1 AS accepted FROM phone_groups WHERE owner=?
		UNION ALL SELECT g.group_id,g.owner,g.title,m.accepted FROM phone_members m
		JOIN phone_groups g ON g.group_id=m.group_id WHERE m.member=? ORDER BY title LIMIT 40]], { me, me })
	local own = groups and Phone.all("SELECT thread,cleared_at,pinned,muted FROM phone_threads WHERE owner=?", { me })
	if not own then return nil, "storage" end
	Phone.preload(peers, "peer")
	Phone.preload(groups, "owner")
	local kept, new, list = {}, unread(me), {}
	for _, r in own do kept[r.thread] = r end
	local function entry(thread: string, one)
		local k = kept[thread]
		one.pinned, one.muted, one.unread = int(k, "pinned") == 1 or nil, int(k, "muted") == 1 or nil, new[thread]
		return one, int(k, "cleared_at")
	end
	if #peers > 0 then
		-- The last message of each, in one question.
		local values, by = {}, {}
		for _, r in peers do
			table.insert(values, int(r, "last_at"))
			by[r.peer] = int(r, "last_at")
		end
		local marks = marksFor(values)
		local rows = Phone.all(`SELECT sender,recipient,body,sent_at FROM phone_sms WHERE recipient=? AND sent_at IN ({marks})`, { me, table.unpack(values) }) or {}
		for _, r in Phone.all(`SELECT sender,recipient,body,sent_at FROM phone_sms WHERE sender=? AND sent_at IN ({marks})`, { me, table.unpack(values) }) or {} do table.insert(rows, r) end
		for _, m in rows do
			local peer = if m.sender == me then m.recipient else m.sender
			if by[peer] ~= int(m, "sent_at") then continue end
			local one, cleared = entry(peer, { number = Phone.number(peer) })
			if int(m, "sent_at") <= cleared then continue end
			by[peer] = nil
			preview(me, m, one)
			table.insert(list, one)
		end
	end
	local ids, rooms = {}, {}
	for _, g in groups do
		local one, cleared = entry(g.group_id, { group = g.group_id, title = g.title, own = g.owner == me or nil, invite = g.owner ~= me and int(g, "accepted") ~= 1 or nil, at = 0 })
		if one.invite then
			one.from = Phone.number(g.owner)
		else
			table.insert(ids, g.group_id)
			rooms[g.group_id] = { one, cleared }
		end
		table.insert(list, one)
	end
	if #ids > 0 then
		local rows = Phone.all(`SELECT c.group_id,c.sender,c.body,c.sent_at FROM phone_chat c JOIN (SELECT group_id, MAX(sent_at) AS last_at FROM phone_chat WHERE sent_at>=? AND group_id IN ({marksFor(ids)}) GROUP BY group_id) l ON l.group_id=c.group_id AND l.last_at=c.sent_at`, { from, table.unpack(ids) }) or {}
		Phone.preload(rows, "sender")
		for _, m in rows do
			local one, cleared = rooms[m.group_id][1], rooms[m.group_id][2]
			if int(m, "sent_at") > cleared then preview(me, m, one) end
		end
	end
	table.sort(list, function(a, b)
		if a.invite ~= b.invite then return a.invite == true end
		if a.pinned ~= b.pinned then return a.pinned == true end
		return a.at > b.at
	end)
	local size = 0
	for i, one in list do
		size += #json.encode(one) + 1
		if size > ROOM then
			for n = #list, i, -1 do list[n] = nil end
			break
		end
	end
	return { list = list }
end

-- Reactions for messages of a page: msg -> {{m, n, mine}}
local function reactions(me: string, keys)
	local out = {}
	if #keys == 0 then return out end
	for _, r in Phone.all("SELECT msg,mark,COUNT(*) AS n,MAX(CASE WHEN who=? THEN 1 ELSE 0 END) AS mine FROM phone_marks WHERE msg IN (" .. marksFor(keys) .. ") GROUP BY msg,mark ORDER BY mark", { me, table.unpack(keys) }) or {} do
		out[r.msg] = out[r.msg] or {}
		table.insert(out[r.msg], { m = r.mark, n = int(r, "n"), mine = int(r, "mine") == 1 or nil })
	end
	return out
end
-- before: the oldest the page has, "<at>" or "<at> <post_id>" in a group.
local function thread(p, d)
	local me = p.citizenid
	local peer, g, why = target(p, d)
	if not peer and not g then return nil, why end
	local key = if g then g.group_id else peer :: string
	local kept = Phone.one("SELECT cleared_at,pinned,muted FROM phone_threads WHERE owner=? AND thread=?", { me, key })
	local from = math.max(Phone.expiry(), int(kept, "cleared_at") + 1)
	local before = LM.sdk.int(d.before, 1) or 9999999999
	local rows
	if g then
		local post_id = if type(d.id) == "string" and #d.id <= 40 then d.id else ""
		rows = Phone.all("SELECT c.post_id AS id,c.sender,c.body,c.sent_at FROM phone_chat c WHERE c.group_id=? AND c.sent_at>=? AND (c.sent_at<? OR (c.sent_at=? AND c.post_id<?)) AND " .. HIDDEN .. CHAT_ID .. " ORDER BY c.sent_at DESC,c.post_id DESC LIMIT ?", { key, from, before, before, post_id, me, PAGE + 1 })
	else
		rows = Phone.all([[SELECT s.sender,s.body,s.sent_at FROM phone_sms s WHERE s.sent_at>=? AND s.sent_at<? AND
			((s.sender=? AND s.recipient=?) OR (s.sender=? AND s.recipient=?)) AND ]] .. HIDDEN .. SMS_ID .. " ORDER BY s.sent_at DESC LIMIT ?", { from, before, me, peer, peer, me, me, PAGE + 1 })
	end
	if not rows then return nil, "storage" end
	Phone.preload(rows, "sender")
	local out = { list = {}, more = #rows > PAGE }
	local size, keys, asks = 0, {}, {}
	for i, m in rows do
		if i > PAGE then break end
		if peer then m.id = (if m.sender == me then "o" else "i") .. int(m, "sent_at") end
		local one = item(me, m)
		size += #json.encode(one) + 60
		if size > ROOM then
			out.more = true
			break
		end
		table.insert(out.list, one)
		table.insert(keys, keyOf(me, peer, m.id))
		if one.kind == "ask" and type(one.data.id) == "string" then asks[one.data.id] = one end
	end
	local marks = reactions(me, keys)
	for i, one in out.list do one.marks = marks[keys[i]] end
	local ids = {}
	for id in asks do table.insert(ids, id) end
	if #ids > 0 then
		for _, r in Phone.all("SELECT id,state FROM phone_asks WHERE id IN (" .. marksFor(ids) .. ")", ids) or {} do asks[r.id].data.state = int(r, "state") end
	end
	if d.before ~= nil then return out end
	-- With the first page: what stands above and below the messages.
	out.pinned, out.muted = int(kept, "pinned") == 1, int(kept, "muted") == 1
	if g then
		out.title, out.own, out.members = g.title, g.owner == me, {}
		local reads = {}
		for _, r in Phone.all("SELECT owner,read_at FROM phone_threads WHERE thread=?", { key }) or {} do reads[r.owner] = int(r, "read_at") end
		for i, one in membersOf(g) do
			table.insert(out.members, { number = Phone.number(one.id), me = one.id == me or nil, owner = i == 1 or nil, invited = not one.joined or nil, read = one.id ~= me and reads[one.id] or nil })
		end
	else
		out.read = int(Phone.one("SELECT read_at FROM phone_threads WHERE owner=? AND thread=?", { peer, me }), "read_at")
		out.reached = reachedAt(peer :: string)
		-- Nothing arrives there any more: say no more than "sent".
		if Phone.blocked(peer :: string, me) then out.reached = math.min(out.reached, out.read) end
		out.blocked = Phone.blocked(me, peer :: string)
	end
	return out
end

---------------------------------------------------------------------------
-- Groups
---------------------------------------------------------------------------

local groups = {}
local function changed(g, extra: string?) told(g, "group", { group = g.group_id }, extra) end
local function note(p, g, what: string, about: string?) post(p, g, tag("sys", { w = what, n = about }), true) end
-- Waits. Only the owner. true, or nil and why
local function invite(p, g, number: any)
	local id, why = peerOf(p, number)
	if not id then return nil, why end
	if Phone.blocked(id, p.citizenid) then return nil, "cant_invite" end
	local count = Phone.run([[INSERT INTO phone_members(group_id,member,accepted)
		SELECT ?,?,0 WHERE (SELECT COUNT(*) FROM phone_members WHERE group_id=?)<?
		AND (SELECT COUNT(*) FROM phone_members WHERE member=?)<? ON CONFLICT DO NOTHING]], { g.group_id, id, g.group_id, Config.members, id, JOINED })
	if count ~= 1 then return nil, "cant_invite" end
	Phone.notify(id, { app = "messages", title = g.title, textKey = "n.invite", fields = { name = Phone.nameFor(id, p.citizenid) }, params = { invite = g.group_id }, group = "chat:" .. g.group_id })
	Phone.push(id, "messages", "invite", { group = g.group_id })
	return true
end
local function owned(p, d)
	local g = groupOf(p.citizenid, d.group)
	if not g then return nil, "not_in" end
	if g.owner ~= p.citizenid then return nil, "not_allowed" end
	return g
end
function groups.make(p, d)
	local me, title = p.citizenid, Phone.clean(d.title, 28)
	if not title then return nil, "name" end
	if type(d.numbers) ~= "table" or #d.numbers > Config.members then return nil, "invalid" end
	local gid = Phone.id()
	local count = Phone.run([[INSERT INTO phone_groups(group_id,owner,title)
		SELECT ?,?,? WHERE (SELECT COUNT(*) FROM phone_groups WHERE owner=?)<?]], { gid, me, title, me, Config.groups })
	if count ~= 1 then return nil, if count then "groups_full" else "storage" end
	local g, missing = { group_id = gid, owner = me, title = title }, 0
	note(p, g, "made")
	for _, number in d.numbers do
		if not invite(p, g, number) then missing += 1 end
	end
	return { group = gid, title = title, missing = missing }
end
function groups.invite(p, d)
	local g, why = owned(p, d)
	if not g then return nil, why end
	local ok, no = invite(p, g, d.number)
	if not ok then return nil, no end
	changed(g)
	return true
end
function groups.join(p, d)
	local me = p.citizenid
	if type(d.group) ~= "string" or #d.group > 40 then return nil, "invalid" end
	if Phone.run("UPDATE phone_members SET accepted=1 WHERE group_id=? AND member=? AND accepted=0", { d.group, me }) ~= 1 then return nil, "gone" end
	local g = groupOf(me, d.group)
	if not g then return nil, "gone" end
	-- What was said before is there to read, but doesn't call for it.
	local newest = Phone.one("SELECT MAX(sent_at) AS at_ FROM phone_chat WHERE group_id=?", { g.group_id })
	set(me, g.group_id, "read_at", int(newest, "at_"))
	note(p, g, "joined")
	changed(g)
	return { group = g.group_id, title = g.title }
end
function groups.refuse(p, d)
	if type(d.group) ~= "string" or #d.group > 40 then return nil, "invalid" end
	return Phone.run("DELETE FROM phone_members WHERE group_id=? AND member=? AND accepted=0", { d.group, p.citizenid }) ~= nil, "storage"
end
function groups.leave(p, d)
	local g = groupOf(p.citizenid, d.group)
	if not g then return nil, "not_in" end
	if g.owner == p.citizenid then return nil, "not_allowed" end
	note(p, g, "left")
	if not Phone.run("DELETE FROM phone_members WHERE group_id=? AND member=?", { g.group_id, p.citizenid }) then return nil, "storage" end
	changed(g)
	return true
end
function groups.kick(p, d)
	local g, why = owned(p, d)
	if not g then return nil, why end
	local id, no = peerOf(p, d.number)
	if not id then return nil, no end
	local was = Phone.one("SELECT accepted FROM phone_members WHERE group_id=? AND member=?", { g.group_id, id })
	if not was or Phone.run("DELETE FROM phone_members WHERE group_id=? AND member=?", { g.group_id, id }) ~= 1 then return nil, "not_found" end
	if int(was, "accepted") == 1 then note(p, g, "removed", Phone.number(id)) end
	changed(g, id)
	return true
end
function groups.rename(p, d)
	local g, why = owned(p, d)
	local title = Phone.clean(d.title, 28)
	if not g then return nil, why end
	if not title then return nil, "name" end
	if not Phone.run("UPDATE phone_groups SET title=? WHERE group_id=?", { title, g.group_id }) then return nil, "storage" end
	g.title = title
	note(p, g, "renamed", title)
	changed(g)
	return true
end
function groups.drop(p, d)
	local g, why = owned(p, d)
	if not g then return nil, why end
	local people = membersOf(g)
	if not Phone.run("DELETE FROM phone_groups WHERE group_id=? AND owner=?", { g.group_id, p.citizenid }) then return nil, "storage" end
	Phone.run("DELETE FROM phone_members WHERE group_id=?", { g.group_id })
	Phone.run("DELETE FROM phone_chat WHERE group_id=?", { g.group_id })
	Phone.run("DELETE FROM phone_threads WHERE thread=?", { g.group_id })
	for _, one in people do Phone.push(one.id, "messages", "group", { group = g.group_id, gone = true }) end
	return true
end

---------------------------------------------------------------------------
-- Attachments: what the page may add. The server fills in what is true.
---------------------------------------------------------------------------

local attach = {}
function attach.place(p)
	local pos = p:position()
	if not pos then return nil, "no_place" end
	local function round(n: number): number return math.floor(n * 10 + 0.5) / 10 end
	return "place", { x = round(pos.x), y = round(pos.y), z = round(pos.z) }
end
-- A place of the map, not theirs: what they marked, with its name.
function attach.spot(_, d)
	local at = {}
	for _, axis in { "x", "y", "z" } do
		local n = d[axis]
		if n == nil and axis == "z" then n = 0 end
		if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return nil, "invalid" end
		at[axis] = math.floor(n * 10 + 0.5) / 10
	end
	at.name = Phone.clean(d.name, 60)
	at.spot = true
	return "place", at
end
function attach.photo(p, d, peer: string?, g)
	if type(d.id) ~= "string" or #d.id > 40 or not d.id:match("^[%w%-_]+$") or not Phone.sharePhoto then return nil, "no_photo" end
	local people = {}
	if g then
		for _, one in membersOf(g) do table.insert(people, one.id) end
	else
		people[1] = peer
	end
	-- The photos app knows whose it is, and lets these people see it from now on.
	local id = Phone.sharePhoto(p, d.id, people)
	if not id then return nil, "no_photo" end
	return "photo", { id = id }
end
function attach.contact(p, d)
	local id = Phone.owner(d.contact)
	if not id then return nil, "unknown" end
	local name = p.fullname
	if id ~= p.citizenid then
		local row = Phone.one("SELECT alias FROM phone_contacts WHERE owner_id=? AND peer=?", { p.citizenid, id })
		if not row then return nil, "not_found" end
		name = row.alias
	end
	return "contact", { n = Phone.number(id), a = cut(name, 40) }
end
function attach.ask(p, d, peer: string?)
	local amount = LM.sdk.int(d.amount, 1, Config.transfer)
	if not peer or type(d.amount) ~= "number" or not amount then return nil, "amount" end
	local id = Phone.id()
	if Phone.run("INSERT INTO phone_asks(id,sender,payer,amount,state,sent_at) VALUES(?,?,?,?,0,?)", { id, p.citizenid, peer, amount, os.time() }) ~= 1 then return nil, "storage" end
	return "ask", { id = id, amount = amount, note = Phone.clean(d.note, 40) }
end

local function pay(p, peer: string, amount: number, about: string?)
	if not Phone.pay then return nil, "missing" end
	return Phone.pay(p, peer, amount, about)
end
-- Waits. For the wallet: asks another character for money, as a message they can pay from.
function Phone.request(p, citizenid: string, amount: number, about: string?)
	if Phone.blocked(p.citizenid, citizenid) then return nil, "you_blocked" end
	local kind, data = attach.ask(p, { amount = amount, note = about }, citizenid)
	if not kind then return nil, data end
	if not Phone.can(p) then return nil, "no_phone" end
	return direct(p, citizenid, tag(kind, data))
end
local function flag(field: string)
	return function(p, d)
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		return set(p.citizenid, if g then g.group_id else peer :: string, field, d.on == true and 1 or 0) ~= nil, "storage"
	end
end

local ask = {
	list = conversations,
	thread = thread,
	send = function(p, d)
		local text = Phone.clean(d.text, Config.message, true)
		if not text then return nil, "text" end
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		if d.re ~= nil then
			local m = find(p, peer, g, d.re)
			if m then
				local words, kind = open(m.body, int(m, "sent_at"))
				Phone.number(m.sender)
				text = tag("re", { s = m.sender, id = g and m.id or nil, at = not g and int(m, "sent_at") or nil, t = cut(words:gsub("\n", " "), 60), k = kind }) .. text
			end
		end
		return deliver(p, peer, g, text)
	end,
	attach = function(p, d)
		local fn = type(d.kind) == "string" and attach[d.kind]
		if not fn then return nil, "invalid" end
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		if peer and Phone.blocked(p.citizenid, peer) then return nil, "you_blocked" end
		local kind, data = fn(p, d, peer, g)
		if not kind then return nil, data end
		return deliver(p, peer, g, tag(kind, data))
	end,
	-- Money to them, now. What may go wrong with it is up to Phone.pay (server/apps/city.luau).
	pay = function(p, d)
		local amount = LM.sdk.int(d.amount, 1, Config.transfer)
		if type(d.amount) ~= "number" or not amount then return nil, "amount" end
		local peer, why = peerOf(p, d.number)
		if not peer then return nil, why end
		local about = if d.note ~= nil then Phone.clean(d.note, 40) else nil
		if not Phone.can(p) then return nil, "no_phone" end
		local ok, no, words = pay(p, peer, amount, about)
		if not ok then return nil, no, words end
		-- It is paid even if this line can't be written.
		return direct(p, peer, tag("paid", { amount = amount, note = about }), true) or true
	end,
	-- An asked sum: paid once, by the one who was asked.
	settle = function(p, d)
		local row = type(d.id) == "string" and #d.id <= 40 and Phone.one("SELECT id,sender,payer,amount FROM phone_asks WHERE id=? AND state=0", { d.id })
		if not row or row.payer ~= p.citizenid and row.sender ~= p.citizenid then return nil, "gone" end
		local other = if row.payer == p.citizenid then row.sender else row.payer
		local yes = d.yes == true
		if yes and row.payer ~= p.citizenid then return nil, "not_allowed" end
		if yes and d.expected ~= int(row, "amount") then return nil, "amount" end
		if not Phone.can(p) then return nil, "no_phone" end
		-- First the row, then the money: pressed twice it is paid once.
		if Phone.run("UPDATE phone_asks SET state=? WHERE id=? AND state=0", { if yes then 1 else 2, row.id }) ~= 1 then return nil, "gone" end
		if yes then
			local ok, no, words = pay(p, other, int(row, "amount"), nil)
			if not ok then
				-- "timeout" may still have been paid: that one stays closed rather than be paid twice.
				if no ~= "timeout" then Phone.run("UPDATE phone_asks SET state=0 WHERE id=?", { row.id }) end
				return nil, no, words
			end
		end
		local state = if yes then 1 else 2
		Phone.push(other, "messages", "ask", { id = row.id, state = state, number = Phone.number(p.citizenid) })
		return { state = state }
	end,
	-- They have read up to `at`.
	read = function(p, d)
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		local at = LM.sdk.int(d.at, 1)
		if not at then return nil, "invalid" end
		at = math.min(at, os.time() + 60)
		if not set(p.citizenid, if g then g.group_id else peer :: string, "read_at", at) then return nil, "storage" end
		if peer then Phone.push(peer, "messages", "read", { number = Phone.number(p.citizenid), at = at }) end
		local _, all = unread(p.citizenid)
		return { unread = all }
	end,
	-- The chat in front of them, or none: that one makes no notice.
	at = function(p, d)
		if d.number == nil and d.group == nil then
			watching[p.source] = nil
			return true
		end
		local key = if d.group then d.group else Phone.owner(d.number)
		if type(key) ~= "string" or #key > 40 then return nil, "invalid" end
		watching[p.source] = key
		return true
	end,
	-- A reaction, one for each; the same again takes it back.
	mark = function(p, d)
		if type(d.mark) ~= "string" or not MARKS[d.mark] then return nil, "invalid" end
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		local m = find(p, peer, g, d.id)
		local key = m and keyOf(p.citizenid, peer, m.id)
		if not key or peer and Phone.blocked(peer, p.citizenid) then return nil, "not_found" end
		local was = Phone.one("SELECT mark FROM phone_marks WHERE msg=? AND who=?", { key, p.citizenid })
		local ok
		if was and was.mark == d.mark then
			ok = Phone.run("DELETE FROM phone_marks WHERE msg=? AND who=?", { key, p.citizenid })
		else
			ok = Phone.run("INSERT INTO phone_marks(msg,who,mark,sent_at) VALUES(?,?,?,?) ON CONFLICT(msg,who) DO UPDATE SET mark=excluded.mark", { key, p.citizenid, d.mark, int(m, "sent_at") })
		end
		if not ok then return nil, "storage" end
		if g then
			for _, one in membersOf(g) do
				if one.joined and one.id ~= p.citizenid and LM.players.getPlayerByCitizenId(one.id) then Phone.push(one.id, "messages", "mark", { group = g.group_id, id = m.id, marks = reactions(one.id, { key })[key] or {} }) end
			end
		else
			Phone.push(peer, "messages", "mark", { number = Phone.number(p.citizenid), id = (if m.sender == p.citizenid then "i" else "o") .. int(m, "sent_at"), marks = reactions(peer :: string, { key })[key] or {} })
		end
		return { marks = reactions(p.citizenid, { key })[key] or {} }
	end,
	pin = flag("pinned"),
	mute = flag("muted"),
	-- For them only: a whole conversation, or one message.
	clear = function(p, d)
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		local at = math.max(os.time(), math.min(LM.sdk.int(d.at, 1) or 0, os.time() + 60))
		return set(p.citizenid, if g then g.group_id else peer :: string, "cleared_at", at) ~= nil, "storage"
	end,
	hide = function(p, d)
		local peer, g, why = target(p, d)
		if not peer and not g then return nil, why end
		local m = find(p, peer, g, d.id)
		if not m then return nil, "not_found" end
		return Phone.run("INSERT INTO phone_hidden(owner,msg,sent_at) VALUES(?,?,?) ON CONFLICT DO NOTHING", { p.citizenid, keyOf(p.citizenid, peer, m.id), int(m, "sent_at") }) ~= nil, "storage"
	end,
	-- In what was written, newest first.
	search = function(p, d)
		local me, text = p.citizenid, Phone.clean(d.text, 60)
		if not text or utf8.len(text) < 2 then return { list = {} } end
		text = text:lower()
		local like, from, list = "%" .. text:gsub("[!%%_]", "!%0") .. "%", Phone.expiry(), {}
		local rows = Phone.all([[SELECT s.sender,s.recipient,s.body,s.sent_at,COALESCE(t.cleared_at,0) AS cleared FROM phone_sms s
			LEFT JOIN phone_threads t ON t.owner=? AND t.thread=CASE WHEN s.sender=? THEN s.recipient ELSE s.sender END
			WHERE (s.sender=? OR s.recipient=?) AND s.sent_at>=? AND LOWER(s.body) LIKE ? ESCAPE '!' AND ]] .. HIDDEN .. SMS_ID .. " ORDER BY s.sent_at DESC LIMIT 40", { me, me, me, me, from, like, me })
		if not rows then return nil, "storage" end
		for _, r in Phone.all([[SELECT c.group_id,c.sender,c.body,c.sent_at,COALESCE(t.cleared_at,0) AS cleared,g.title FROM phone_chat c JOIN phone_groups g ON g.group_id=c.group_id
			LEFT JOIN phone_threads t ON t.owner=? AND t.thread=c.group_id
			WHERE c.group_id IN ]] .. MINE .. " AND c.sent_at>=? AND LOWER(c.body) LIKE ? ESCAPE '!' AND " .. HIDDEN .. CHAT_ID .. " ORDER BY c.sent_at DESC LIMIT 40", { me, me, me, from, like, me }) or {} do
			table.insert(rows, r)
		end
		table.sort(rows, function(a, b) return int(a, "sent_at") > int(b, "sent_at") end)
		for _, r in rows do
			local words, kind = open(r.body, int(r, "sent_at"))
			-- Not what stands in an attachment, nor what they threw away.
			if kind == "sys" or not words:lower():find(text, 1, true) or int(r, "sent_at") <= int(r, "cleared") then continue end
			local peer = if r.sender == me then r.recipient else r.sender
			table.insert(list, { group = r.group_id, title = r.title, number = if r.group_id then nil else Phone.number(peer), at = int(r, "sent_at"), out = r.sender == me, text = cut(words:gsub("\n", " "), 90) })
			if #list == 25 then break end
		end
		return { list = list }
	end,
}
for name, fn in groups do ask[name] = fn end
Phone.app("messages", {
	ask = ask,
	limit = { list = 0.3, send = 0.7, attach = 1, pay = 1, settle = 1, mark = 0.3, search = 0.3, make = 2, invite = 1, join = 1, leave = 1, rename = 1, drop = 1 },
	state = function(p)
		local _, all = unread(p.citizenid)
		return { unread = all }, all
	end,
})

---------------------------------------------------------------------------
-- Mail: letters from the city
---------------------------------------------------------------------------

local function unopened(citizenid: string): number
	return int(Phone.one("SELECT COUNT(*) AS n FROM phone_mail WHERE owner=? AND seen=0 AND sent_at>=?", { citizenid, Phone.expiry() }), "n")
end
-- Waits. true when it is kept. author: the character who wrote it; nil for the city.
function Phone.mail(citizenid: any, letter: any, author: string?): boolean
	if type(citizenid) ~= "string" or type(letter) ~= "table" or not Phone.ready then return false end
	local from, subject, body = Phone.clean(letter.from, 40), Phone.clean(letter.subject, 90), Phone.clean(letter.body, 4000, true)
	if not from or not subject or not body then return false end
	local actions = {}
	for _, a in if type(letter.actions) == "table" then letter.actions else {} do
		local label = type(a) == "table" and Phone.clean(a.label, 30)
		if not label or #actions == 3 then continue end
		if type(a.app) == "string" and #a.app <= 24 then
			table.insert(actions, { label = label, app = a.app, params = if type(a.params) == "table" then a.params else nil })
		elseif type(a.x) == "number" and type(a.y) == "number" then
			table.insert(actions, { label = label, x = a.x, y = a.y, z = tonumber(a.z) or 0 })
		end
	end
	local ok, packed = pcall(json.encode, actions)
	if not ok or #packed > 2000 then return false end
	local id = Phone.id()
	if Phone.run("INSERT INTO phone_mail(id,owner,sender,subject,body,actions,seen,sent_at) VALUES(?,?,?,?,?,?,0,?)", { id, citizenid, from, subject, body, packed, os.time() }) ~= 1 then return false end
	-- Letters of people never push out those of the city.
	if author then
		if not Phone.run("INSERT INTO phone_mail_from(id,owner,author,sent_at) VALUES(?,?,?,?)", { id, citizenid, author, os.time() }) then
			Phone.run("DELETE FROM phone_mail WHERE id=?", { id })
			return false
		end
		Phone.run("DELETE FROM phone_mail WHERE id IN (SELECT id FROM phone_mail_from WHERE owner=?) AND id NOT IN (SELECT id FROM phone_mail_from WHERE owner=? ORDER BY sent_at DESC,id DESC LIMIT ?)", { citizenid, citizenid, LETTERS })
	else
		Phone.run("DELETE FROM phone_mail WHERE owner=? AND id NOT IN (SELECT id FROM phone_mail_from WHERE owner=?) AND id NOT IN (SELECT m.id FROM phone_mail m WHERE m.owner=? AND m.id NOT IN (SELECT id FROM phone_mail_from WHERE owner=?) ORDER BY m.sent_at DESC,m.id DESC LIMIT ?)", { citizenid, citizenid, citizenid, citizenid, LETTERS })
	end
	Phone.notify(citizenid, { app = "mail", title = from, text = subject, params = { id = id }, group = "mail:" .. id })
	Phone.push(citizenid, "mail", "new", { id = id })
	Phone.badge(citizenid, "mail", unopened(citizenid))
	return true
end
provide("mail", function(citizenid, letter)
	if type(citizenid) ~= "string" or type(letter) ~= "table" then return false end
	LM.events.thread(function() Phone.mail(citizenid, letter) end)
	return true
end)
LM.lifecycle.listen("leonidamp:phone:mail", function(citizenid, letter) LM.events.thread(function() Phone.mail(citizenid, letter) end) end)

-- Who a letter is from or to, as `me` knows them: {name, handle, photo, number}. The number only of a contact.
local function person(me: string, id: string)
	local row = Phone.one("SELECT alias FROM phone_contacts WHERE owner_id=? AND peer=?", { me, id })
	local card = cardOf(id) or {}
	return { name = row and row.alias or card.name, handle = card.handle, photo = card.photo, number = row and Phone.number(id) or nil }
end
local HOUR = 20 -- letters somebody may send in an hour
local wrote = {} -- citizenid -> {since, n}
local function mayWrite(citizenid: string): boolean
	local w = wrote[citizenid]
	if not w or now() - w.since > 3600 then
		w = { since = now(), n = 0 }
		wrote[citizenid] = w
	end
	w.n += 1
	return w.n <= HOUR
end
LM.lifecycle.every(600000, function()
	for id, w in wrote do
		if now() - w.since > 3600 then wrote[id] = nil end
	end
end)
local function letterId(d) return type(d.id) == "string" and #d.id <= 40 and d.id or nil end

Phone.app("mail", {
	limit = { list = 0.3, sent = 0.3, send = 3 },
	state = function(p)
		local n = unopened(p.citizenid)
		return { unread = n }, n
	end,
	ask = {
		list = function(p)
			local me = p.citizenid
			local rows = Phone.all([[SELECT m.id,m.sender,m.subject,m.body,m.seen,m.sent_at,f.author FROM phone_mail m
				LEFT JOIN phone_mail_from f ON f.id=m.id WHERE m.owner=? AND m.sent_at>=? ORDER BY m.sent_at DESC,m.id DESC LIMIT ?]], { me, Phone.expiry(), LETTERS * 2 })
			if not rows then return nil, "storage" end
			local list, size, known, authors = {}, 0, {}, {}
			for _, r in rows do table.insert(authors, r.author) end
			know(authors)
			for _, r in rows do
				local one = { id = r.id, from = r.sender, subject = r.subject, text = cut(r.body:gsub("\n", " "), 70), new = int(r, "seen") == 0 or nil, at = int(r, "sent_at") }
				if r.author then
					known[r.author] = known[r.author] or person(me, r.author)
					one.who = known[r.author]
				end
				size += #json.encode(one) + 1
				if size > ROOM then break end
				table.insert(list, one)
			end
			return { list = list }
		end,
		-- A letter; it is read with that.
		get = function(p, d)
			local id = letterId(d)
			local r = id and Phone.one("SELECT m.id,m.sender,m.subject,m.body,m.actions,m.sent_at,f.author FROM phone_mail m LEFT JOIN phone_mail_from f ON f.id=m.id WHERE m.owner=? AND m.id=?", { p.citizenid, id })
			if not r then return nil, "not_found" end
			Phone.run("UPDATE phone_mail SET seen=1 WHERE owner=? AND id=?", { p.citizenid, r.id })
			Phone.badge(p, "mail", unopened(p.citizenid))
			local ok, actions = pcall(json.decode, r.actions)
			return { id = r.id, from = r.sender, who = r.author and person(p.citizenid, r.author) or nil, subject = r.subject, body = r.body, actions = ok and actions or {}, at = int(r, "sent_at") }
		end,
		-- To a @handle or a number, or in answer to a letter (`re`: its id; the writer needn't be known by anything else).
		send = function(p, d)
			local me = p.citizenid
			local mine = Phone.account and Phone.account(me)
			if not mine or not mine.handle then return nil, "no_account" end
			local subject, body = Phone.clean(d.subject, 90), Phone.clean(d.body, 2000, true)
			if not subject then return nil, "subject" end
			if not body then return nil, "text" end
			local peer, why
			if d.re ~= nil then
				local r = type(d.re) == "string" and #d.re <= 40 and Phone.one("SELECT author FROM phone_mail_from WHERE owner=? AND id=?", { me, d.re })
				if not r then return nil, "not_found" end
				peer = r.author
			else
				if type(d.to) == "string" and d.to:match("^%s*@") then
					-- A letter says nobody's number: a @name that doesn't lead to one is enough, unless it is hidden.
					peer = Phone.byHandle and Phone.byHandle(d.to, true)
					if peer == me then return nil, "self" end
					if not peer or not cardOf(peer) then return nil, "no_handle" end
				else
					peer, why = peerOf(p, d.to)
					if not peer then return nil, why end
				end
			end
			if not LM.players.getPlayerByCitizenId(peer) and not LM.players.getCharacter(peer) then return nil, "not_found" end
			if Phone.blocked(me, peer) then return nil, "you_blocked" end
			local shut = Phone.blocked(peer, me)
			if not Phone.can(p) then return nil, "no_phone" end
			if not mayWrite(me) then return nil, "enough" end
			-- Somebody who blocked them doesn't get it, and isn't given away.
			if not shut and not Phone.mail(peer, { from = mine.name or "@" .. mine.handle, subject = subject, body = body }, me) then return nil, "storage" end
			local id, at = Phone.id(), os.time()
			Phone.run("INSERT INTO phone_mail_sent(id,owner,recipient,subject,body,sent_at) VALUES(?,?,?,?,?,?)", { id, me, peer, subject, body, at })
			Phone.run("DELETE FROM phone_mail_sent WHERE owner=? AND id NOT IN (SELECT id FROM phone_mail_sent WHERE owner=? ORDER BY sent_at DESC,id DESC LIMIT ?)", { me, me, LETTERS })
			return { id = id, who = person(me, peer), subject = subject, text = cut(body:gsub("\n", " "), 70), at = at }
		end,
		sent = function(p, d)
			local me, id = p.citizenid, letterId(d)
			if id then
				local r = Phone.one("SELECT id,recipient,subject,body,sent_at FROM phone_mail_sent WHERE owner=? AND id=?", { me, id })
				if not r then return nil, "not_found" end
				return { id = r.id, who = person(me, r.recipient), subject = r.subject, body = r.body, at = int(r, "sent_at") }
			end
			local rows = Phone.all("SELECT id,recipient,subject,body,sent_at FROM phone_mail_sent WHERE owner=? AND sent_at>=? ORDER BY sent_at DESC,id DESC LIMIT ?", { me, Phone.expiry(), LETTERS })
			if not rows then return nil, "storage" end
			local list, size, known, people = {}, 0, {}, {}
			for _, r in rows do table.insert(people, r.recipient) end
			know(people)
			for _, r in rows do
				known[r.recipient] = known[r.recipient] or person(me, r.recipient)
				local one = { id = r.id, who = known[r.recipient], subject = r.subject, text = cut(r.body:gsub("\n", " "), 70), at = int(r, "sent_at") }
				size += #json.encode(one) + 1
				if size > ROOM then break end
				table.insert(list, one)
			end
			return { list = list }
		end,
		unread = function(p, d)
			local id = letterId(d)
			if not id then return nil, "invalid" end
			if not Phone.run("UPDATE phone_mail SET seen=0 WHERE owner=? AND id=?", { p.citizenid, id }) then return nil, "storage" end
			Phone.badge(p, "mail", unopened(p.citizenid))
			return true
		end,
		remove = function(p, d)
			local id = letterId(d)
			if not id then return nil, "invalid" end
			local from = if d.sent == true then "phone_mail_sent" else "phone_mail"
			if not Phone.run("DELETE FROM " .. from .. " WHERE owner=? AND id=?", { p.citizenid, id }) then return nil, "storage" end
			if d.sent ~= true then Phone.run("DELETE FROM phone_mail_from WHERE owner=? AND id=?", { p.citizenid, id }) end
			Phone.badge(p, "mail", unopened(p.citizenid))
			return true
		end,
	},
})
