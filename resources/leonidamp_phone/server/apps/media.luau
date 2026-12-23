-- Photos and Chirps. A picture is made a JPEG by the taker's page and comes up in pieces; it is looked at here (size, kind,
-- measures) before it is kept, since other players' pages will draw it. Chirps are the public tweets of the phone before, in
-- the same table; what is new about them (pictures, replies, re-chirps, likes, names) has tables of its own.
-- The way of a photo from the game to here follows HEADKNOCKA Phone Lite by HEADKNOCKA Scripts, used with permission.

local PIECE, FULL, THUMB = 24000, 400000, 20000 -- letters of base64: a piece, a photo, its small picture
local MOST = math.clamp(math.floor(tonumber(Config.photos) or 40), 1, 200)
local EVER = 4102444800 -- a share without an end

Phone.table("CREATE TABLE IF NOT EXISTS phone_photos(id TEXT PRIMARY KEY, owner TEXT NOT NULL, at BIGINT NOT NULL, thumb TEXT NOT NULL, full_jpeg TEXT NOT NULL, fav INTEGER NOT NULL DEFAULT 0, album TEXT NOT NULL DEFAULT '', kept INTEGER NOT NULL DEFAULT 1)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_photos_owner ON phone_photos(owner, kept, at)")
-- who: a character, 'chirps' (everybody, while the chirp is there) or 'avatar' (everybody, somebody's face in Chirps)
Phone.table("CREATE TABLE IF NOT EXISTS phone_shared(photo TEXT NOT NULL, who TEXT NOT NULL, at BIGINT NOT NULL, PRIMARY KEY(photo, who))")
Phone.table("CREATE TABLE IF NOT EXISTS phone_tweets(post_id TEXT PRIMARY KEY, sender TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_feed ON phone_tweets(sent_at,post_id)")
-- parent: a reply to it. again: a re-chirp of it, without words of its own.
Phone.table("CREATE TABLE IF NOT EXISTS phone_tweet_more(post_id TEXT PRIMARY KEY, photo TEXT NOT NULL DEFAULT '', parent TEXT NOT NULL DEFAULT '', again TEXT NOT NULL DEFAULT '')")
Phone.table("CREATE INDEX IF NOT EXISTS phone_tweet_parent ON phone_tweet_more(parent)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_tweet_again ON phone_tweet_more(again)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_tweet_likes(post_id TEXT NOT NULL, who TEXT NOT NULL, at BIGINT NOT NULL, PRIMARY KEY(post_id, who))")
Phone.table("CREATE TABLE IF NOT EXISTS phone_tweet_people(who TEXT PRIMARY KEY, name TEXT NOT NULL DEFAULT '', bio TEXT NOT NULL DEFAULT '', photo TEXT NOT NULL DEFAULT '')")

Phone.words({
	en = { chirpReport = "Chirp by @{number} ({who}): {text}" },
	fr = { chirpReport = "Chirp de @{number} ({who}) : {text}" },
})

local function idOf(v: any): string? return type(v) == "string" and #v <= 40 and v:match("^%d[%d%-]*$") or nil end
local function many(what: string, n: number): string return string.rep(what .. ",", n):sub(1, -2) end
local function marks(n: number): string return many("?", n) end

---------------------------------------------------------------------------
-- Photos
---------------------------------------------------------------------------

local VALUE = {}
for i, c in string.split("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", "") do VALUE[c:byte()] = i - 1 end
-- A plain JPEG in base64 of at most `side` pixels each way. The measures are read from the file itself: a small file that
-- unfolds to a giant picture would stop the game of everybody who sees it.
local function jpeg(s: any, most: number, side: number): boolean
	if type(s) ~= "string" or #s < 200 or #s > most or #s % 4 ~= 0 or s:sub(1, 4) ~= "/9j/" or not s:match("^[%w%+/]+=?=?$") then return false end
	local size = #s // 4 * 3
	local function byte(i: number): number
		if i >= size then return 0 end
		local at = i // 3 * 4
		local a, b, c, d = s:byte(at + 1, at + 4)
		local n = (VALUE[a] or 0) * 262144 + (VALUE[b] or 0) * 4096 + (VALUE[c] or 0) * 64 + (VALUE[d] or 0)
		return bit32.extract(n, 16 - i % 3 * 8, 8)
	end
	local at = 2
	for _ = 1, 40 do
		if byte(at) ~= 0xFF then return false end
		local kind = byte(at + 1)
		if kind == 0xC0 then
			local h, w = byte(at + 5) * 256 + byte(at + 6), byte(at + 7) * 256 + byte(at + 8)
			return h > 0 and w > 0 and h <= side and w <= side
		end
		-- Another way of coding than the page's, or the picture itself before its measures.
		if kind >= 0xC1 and kind <= 0xCF and kind ~= 0xC4 or kind == 0xDA or kind == 0xD9 then return false end
		at += 2 + byte(at + 2) * 256 + byte(at + 3)
		if at >= size then return false end
	end
	return false
end

-- Waits. Photos nobody has any more go; what was shared stays for those who got it, up to twice what somebody may keep.
local function tidy(owner: string)
	Phone.run("DELETE FROM phone_photos WHERE owner=? AND kept=0 AND id NOT IN (SELECT photo FROM phone_shared)", { owner })
	Phone.run("DELETE FROM phone_photos WHERE owner=? AND kept=0 AND id NOT IN (SELECT id FROM phone_photos WHERE owner=? AND kept=0 ORDER BY at DESC,id DESC LIMIT ?)", { owner, owner, MOST * 2 })
end

local coming = {} -- source -> {key, n, got, size, parts, thumb, who}
local function saved(source: number, up)
	local p = LM.players.getPlayer(source)
	if not p or p.citizenid ~= up.who or not Phone.ready then return end
	local function no(why: string) Phone.push(p, "photos", "failed", { key = up.key, why = why }) end
	if not Phone.can(p) then return no("no_phone") end
	local full = table.concat(up.parts)
	if not jpeg(full, FULL, 1280) or not jpeg(up.thumb, THUMB, 320) then return no("invalid") end
	-- Room first: the oldest without a heart go.
	Phone.run("UPDATE phone_photos SET kept=0 WHERE owner=? AND kept=1 AND id NOT IN (SELECT id FROM phone_photos WHERE owner=? AND kept=1 ORDER BY fav DESC,at DESC,id DESC LIMIT ?)", { up.who, up.who, MOST - 1 })
	local photo = { id = Phone.id(), at = os.time(), fav = false, album = "" }
	if not Phone.run("INSERT INTO phone_photos(id,owner,at,thumb,full_jpeg) VALUES(?,?,?,?,?)", { photo.id, up.who, photo.at, up.thumb, full }) then return no("storage") end
	tidy(up.who)
	Phone.push(up.who, "photos", "saved", { key = up.key, photo = photo })
end
LM.network.limit("leonidamp:phone:photo", 60, 15000)
-- i = 0 is the small picture and says how many pieces come; 1 to n are the photo.
LM.network.listen("leonidamp:phone:photo", function(source, key, i, n, s)
	if type(key) ~= "string" or #key > 24 or not key:match("^[%w%-]+$") or type(i) ~= "number" or type(n) ~= "number" or type(s) ~= "string" or #s > PIECE then return end
	if n % 1 ~= 0 or i % 1 ~= 0 or n < 1 or n > math.ceil(FULL / PIECE) or i < 0 or i > n then return end
	local p = LM.players.getPlayer(source)
	if not p then return end
	if i == 0 then
		coming[source] = nil
		if table.find(Config.off, "photos") or not Phone.can(p) or #s > THUMB then return Phone.push(p, "photos", "failed", { key = key, why = "invalid" }) end
		if not LM.events.cooldown(source, "phone:photo", 1.5) then return Phone.push(p, "photos", "failed", { key = key, why = "slow" }) end
		coming[source] = { key = key, n = n, got = 0, parts = {}, thumb = s, who = p.citizenid }
		return
	end
	local up = coming[source]
	if not up or up.key ~= key or up.n ~= n or up.parts[i] then return end
	up.parts[i] = s
	up.got += 1
	if up.got < n then return end
	coming[source] = nil
	LM.events.thread(saved, source, up)
end)

-- Waits. Lets others see a photo of the player's own: `to` is a citizenid, a list of them, or 'chirps'. Gives the id to
-- keep in the message (OS.picture(id) shows it there), or nil when it isn't theirs.
function Phone.sharePhoto(p, id: any, to: any): string?
	local ref = idOf(id)
	if not ref or not Phone.one("SELECT id FROM phone_photos WHERE id=? AND owner=? AND kept=1", { ref, p.citizenid }) then return nil end
	local list = if type(to) == "table" then to else { to }
	local at = if to == "avatar" then EVER else os.time()
	local values, n = {}, 0
	for _, who in list do
		if type(who) ~= "string" or #who > 40 or n >= 60 then continue end
		n += 1
		table.insert(values, ref)
		table.insert(values, who)
		table.insert(values, at)
	end
	if n == 0 then return nil end
	if not Phone.run("INSERT INTO phone_shared(photo,who,at) VALUES " .. many("(?,?,?)", n) .. " ON CONFLICT(photo,who) DO UPDATE SET at=excluded.at", values) then return nil end
	return ref
end
-- Waits. Takes it back, as when a message or chirp is deleted.
function Phone.unsharePhoto(id: any, who: string)
	local ref = idOf(id)
	if not ref then return end
	Phone.run("DELETE FROM phone_shared WHERE photo=? AND who=?", { ref, who })
	Phone.run("DELETE FROM phone_photos WHERE id=? AND kept=0 AND id NOT IN (SELECT photo FROM phone_shared)", { ref })
end

-- Whole photos are heavy: sixteen in five seconds for each player.
local spent = {}
local function affordable(source: number): boolean
	local t = os.clock()
	local s = spent[source]
	if not s or t - s.at > 5 then
		s = { at = t, n = 0 }
		spent[source] = s
	end
	s.n += 1
	return s.n <= 16
end
-- Ids from the page: at most fifty, each once.
local function idsOf(v: any)
	if type(v) ~= "table" then return nil end
	local out, seen = {}, {}
	for _, x in v do
		local id = idOf(x)
		if not id or #out >= 50 then return nil end
		if not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return if #out > 0 then out else nil
end

Phone.app("photos", {
	limit = { get = 0, list = 0.2, delete = 0.3 },
	state = function(p)
		local row = Phone.one("SELECT id FROM phone_photos WHERE owner=? AND kept=1 ORDER BY at DESC,id DESC LIMIT 1", { p.citizenid })
		return { last = row and row.id or nil, max = MOST }
	end,
	ask = {
		-- The phone before this one kept its pictures on the player's PC, in the core's page. Only that page can show them.
		old = function(p)
			local digits = Phone.number(p.citizenid)
			Phone.close(p)
			LM.events.thread(function()
				LM.events.wait(300)
				if Phone.can(p) then p:menu({ hold = true, title = "Phone / Gallery", subtitle = digits, items = { { label = "Local photos", disabled = true } } }) end
			end)
			return true
		end,
		list = function(p)
			local rows = Phone.all("SELECT id,at,fav,album FROM phone_photos WHERE owner=? AND kept=1 ORDER BY at DESC,id DESC LIMIT 200", { p.citizenid })
			if not rows then return nil, "storage" end
			local out = {}
			for _, r in rows do table.insert(out, { id = r.id, at = tonumber(r.at), fav = tonumber(r.fav) == 1, album = r.album }) end
			return { photos = out, max = MOST }
		end,
		get = function(p, d)
			local id = idOf(d.id)
			if not id or d.size ~= "thumb" and d.size ~= "full" then return nil, "invalid" end
			if d.size == "full" and not affordable(p.source) then return nil, "slow" end
			local source, who = p.source, p.citizenid
			local row = Phone.one("SELECT " .. (if d.size == "full" then "full_jpeg" else "thumb") .. " AS pic FROM phone_photos WHERE id=? AND (owner=? AND kept=1 OR EXISTS (SELECT 1 FROM phone_shared WHERE photo=? AND who IN (?,'chirps','avatar')))", { id, who, id, who })
			if not row then return nil, "not_found" end
			if p.source ~= source or p.citizenid ~= who then return nil, "other" end
			Phone.big(source, d.size .. ":" .. id, "data:image/jpeg;base64," .. row.pic)
			return true
		end,
		delete = function(p, d)
			local ids = idsOf(d.ids)
			if not ids then return nil, "invalid" end
			local ok = Phone.run("UPDATE phone_photos SET kept=0 WHERE owner=? AND id IN (" .. marks(#ids) .. ")", { p.citizenid, table.unpack(ids) })
			if not ok then return nil, "storage" end
			tidy(p.citizenid)
			return true
		end,
		fav = function(p, d)
			local id = idOf(d.id)
			if not id or type(d.on) ~= "boolean" then return nil, "invalid" end
			local n = Phone.run("UPDATE phone_photos SET fav=? WHERE owner=? AND id=? AND kept=1", { if d.on then 1 else 0, p.citizenid, id })
			if not n then return nil, "storage" end
			return n == 1, "not_found"
		end,
		-- An album is a word on the photo: it is there while a photo has it.
		album = function(p, d)
			local ids = idsOf(d.ids)
			local name = if d.album == "" then "" else Phone.clean(d.album, 24)
			if not ids or not name then return nil, "invalid" end
			if not Phone.run("UPDATE phone_photos SET album=? WHERE owner=? AND kept=1 AND id IN (" .. marks(#ids) .. ")", { name, p.citizenid, table.unpack(ids) }) then return nil, "storage" end
			return { album = name }
		end,
	},
})
Phone.app("camera", {})

---------------------------------------------------------------------------
-- Chirps
---------------------------------------------------------------------------

local PAGE = 12 -- chirps in one answer: twelve of the longest still fit in a message
local FROM = "SELECT t.post_id,t.sender,t.body,t.sent_at,COALESCE(m.photo,'') AS photo,COALESCE(m.parent,'') AS parent,COALESCE(m.again,'') AS again FROM phone_tweets t LEFT JOIN phone_tweet_more m ON m.post_id=t.post_id "
local watching = {} -- source -> when they last read the feed: they hear of new ones
local newest: any = nil -- the last chirp for the widget; nil: look, false: there is none

local function cut(text: string, max: number): string
	local at = utf8.offset(text, max + 1)
	return if at and at <= #text then text:sub(1, at - 1) .. "…" else text
end
-- Waits. One that is there, with all its columns.
local function chirp(id: any)
	local ref = idOf(id)
	return ref and Phone.one(FROM .. "WHERE t.post_id=? AND t.sent_at>=?", { ref, Phone.expiry() }) or nil
end
-- Waits. The Leonida ID somebody shows here (server/apps/account.luau): {handle, name, photo, open}. `open`: strangers may see
-- the number too. nil: has none, or doesn't want to be found with it; then they are here by their number, as always.
local function account(who: string)
	local a = Phone.account and Phone.account(who)
	if type(a) ~= "table" or a.hidden or not a.handle then return nil end
	return { handle = a.handle, name = a.name, photo = a.photo, open = Phone.byHandle(a.handle) == who }
end
-- Waits. Whose number or @handle a page asks about. Who keeps the number to themselves isn't found by it.
local function whose(p, text: any): string?
	if type(text) == "string" and text:sub(1, 1) == "@" then
		local who = Phone.byHandle and #text < 40 and Phone.byHandle(text, true)
		return if who and (who == p.citizenid or account(who)) then who else nil
	end
	local who = Phone.owner(text)
	local a = who and who ~= p.citizenid and account(who)
	return if a and not a.open then nil else who
end
-- Waits. Who they are in Chirps: the number, and what they call themselves: with a Leonida ID its @handle, name and picture,
-- without one what they wrote here. Never the character's own name.
local function people(ids)
	local list, seen = {}, {}
	for _, id in ids do
		if not seen[id] then
			seen[id] = true
			table.insert(list, { id = id })
		end
	end
	local out = {}
	if #list == 0 then return out end
	Phone.preload(list, "id")
	local keys = {}
	for _, v in list do table.insert(keys, v.id) end
	for _, r in Phone.all("SELECT who,name,photo FROM phone_tweet_people WHERE who IN (" .. marks(#keys) .. ")", keys) or {} do
		out[r.who] = { name = if r.name ~= "" then r.name else nil, photo = if r.photo ~= "" then r.photo else nil }
	end
	if Phone.accounts then Phone.accounts(keys) end
	for _, id in keys do
		local v, a = out[id] or {}, account(id)
		if a then
			v = { handle = a.handle, name = if a.name and a.name ~= "" then a.name else v.name, photo = if a.photo and a.photo ~= "" then a.photo else v.photo }
		end
		v.number = if not a or a.open then Phone.number(id) else nil
		out[id] = v
	end
	return out
end
-- Waits. Rows as the page draws them: with their people, what a re-chirp points at, counts, and what the reader did.
local function dress(rows, me: string)
	local origins, wanted = {}, {}
	for _, r in rows do
		if r.again ~= "" then table.insert(wanted, r.again) end
	end
	if #wanted > 0 then
		for _, r in Phone.all(FROM .. "WHERE t.post_id IN (" .. marks(#wanted) .. ")", wanted) or {} do origins[r.post_id] = r end
	end
	local ids, who, seen = {}, {}, {}
	local function take(r)
		table.insert(who, r.sender)
		if r.again == "" and not seen[r.post_id] then
			seen[r.post_id] = true
			table.insert(ids, r.post_id)
		end
	end
	for _, r in rows do take(r) end
	for _, r in origins do take(r) end
	local likes, agains, replies = {}, {}, {}
	if #ids > 0 then
		local list = marks(#ids)
		for _, r in Phone.all("SELECT post_id,COUNT(*) AS n,MAX(CASE WHEN who=? THEN 1 ELSE 0 END) AS mine FROM phone_tweet_likes WHERE post_id IN (" .. list .. ") GROUP BY post_id", { me, table.unpack(ids) }) or {} do likes[r.post_id] = r end
		for _, r in Phone.all("SELECT m.again AS post_id,COUNT(*) AS n,MAX(CASE WHEN t.sender=? THEN 1 ELSE 0 END) AS mine FROM phone_tweet_more m JOIN phone_tweets t ON t.post_id=m.post_id WHERE m.again IN (" .. list .. ") GROUP BY m.again", { me, table.unpack(ids) }) or {} do agains[r.post_id] = r end
		for _, r in Phone.all("SELECT m.parent AS post_id,COUNT(*) AS n FROM phone_tweet_more m JOIN phone_tweets t ON t.post_id=m.post_id WHERE m.parent IN (" .. list .. ") GROUP BY m.parent", ids) or {} do replies[r.post_id] = r end
	end
	local faces = people(who)
	local function one(r)
		local by = table.clone(faces[r.sender] or {})
		by.me = r.sender == me or nil
		local a, l, s = agains[r.post_id], likes[r.post_id], replies[r.post_id]
		return { id = r.post_id, by = by, at = tonumber(r.sent_at), text = r.body, photo = if r.photo ~= "" then r.photo else nil, parent = if r.parent ~= "" then r.parent else nil,
			likes = l and tonumber(l.n) or 0, liked = l ~= nil and tonumber(l.mine) == 1, agains = a and tonumber(a.n) or 0, did = a ~= nil and tonumber(a.mine) == 1, replies = s and tonumber(s.n) or 0 }
	end
	local out = {}
	for _, r in rows do
		if r.again == "" then
			table.insert(out, one(r))
		elseif origins[r.again] then
			local item = one(origins[r.again])
			item.key, item.when, item.via = r.post_id, tonumber(r.sent_at), table.clone(faces[r.sender] or {})
			item.via.me = r.sender == me or nil
			table.insert(out, item)
		end
	end
	return out
end
-- Waits. A page of chirps that fit `where` (with its values), from the one after `after` ({at, id} of the last one shown).
local function page(p, where: string, values, after: any, oldFirst: boolean?)
	local v = { Phone.expiry(), table.unpack(values) }
	local way = if oldFirst then ">" else "<"
	if after ~= nil then
		local at, id = type(after) == "table" and after.at, type(after) == "table" and idOf(after.id)
		if type(at) ~= "number" or not id or at % 1 ~= 0 or at < 0 or at > EVER then return nil, "invalid" end
		where ..= ` AND (t.sent_at{way}? OR t.sent_at=? AND t.post_id{way}?)`
		for _, x in { at, at, id } do table.insert(v, x) end
	end
	table.insert(v, PAGE + 1)
	local order = if oldFirst then "t.sent_at,t.post_id" else "t.sent_at DESC,t.post_id DESC"
	local rows = Phone.all(`{FROM}WHERE t.sent_at>=? AND {where} ORDER BY {order} LIMIT ?`, v)
	if not rows then return nil, "storage" end
	local last = nil
	if #rows > PAGE then
		table.remove(rows)
		last = { at = tonumber(rows[#rows].sent_at), id = rows[#rows].post_id }
	end
	return { list = dress(rows, p.citizenid), after = last }
end
local NOT_REPLY, IS_REPLY = "COALESCE(m.parent,'')=''", "COALESCE(m.parent,'')<>''"
local function like(text: string): string return "%" .. text:lower():gsub("[!%%_]", "!%0") .. "%" end

local function tell(event: string, data: any, but: number?)
	for source, at in watching do
		if source == but then continue end
		if os.time() - at > 900 then watching[source] = nil else Phone.push(source, "chirps", event, data) end
	end
end
-- Is somebody named in it, as @482137 or @rosa?
local function words(text: string)
	local out, seen = {}, {}
	for word in text:gmatch("@([%w_%.%-]+)") do
		word = word:lower():gsub("[%.%-]+$", "")
		if #word > 2 and not seen[word] then
			seen[word] = true
			table.insert(out, word)
		end
	end
	return out
end
local function named(text: string, number: string?, handle: string?): boolean
	for _, word in words(text) do
		if word == number or handle and word == handle:lower() then return true end
	end
	return false
end
-- Waits. Replies and calls of one's number or handle since one last looked at them (the page keeps when).
local function unseen(who: string): number
	local row = Phone.one("SELECT data FROM phone_kept WHERE owner=? AND app='chirps'", { who })
	local ok, kept = pcall(json.decode, row and row.data or "{}")
	local since = math.max(Phone.expiry(), ok and type(kept) == "table" and tonumber(kept.seen) or 0)
	local number, a = Phone.number(who), account(who)
	local handle = a and a.handle or number or "?"
	local n = 0
	for _, r in Phone.all("SELECT t.body,CASE WHEN o.sender=? THEN 1 ELSE 0 END AS mine FROM phone_tweets t LEFT JOIN phone_tweet_more m ON m.post_id=t.post_id LEFT JOIN phone_tweets o ON o.post_id=m.parent WHERE t.sent_at>? AND t.sender<>? AND (o.sender=? OR t.body LIKE ? OR LOWER(t.body) LIKE ? ESCAPE '!') ORDER BY t.sent_at DESC LIMIT 100", { who, since, who, who, "%@" .. (number or "?") .. "%", like("@" .. handle) }) or {} do
		if tonumber(r.mine) == 1 or named(r.body, number, handle) then n += 1 end
	end
	return n
end
-- Waits. A notice in the words of the page. The same person can ring somebody once in twenty seconds.
local function ring(p, who: string, key: string, id: string, text: string, quiet: boolean?)
	if who == p.citizenid or not LM.events.cooldown(p.source, `chirps:ring:{key}:{who}`, 20) then return end
	local face = people({ p.citizenid })[p.citizenid]
	Phone.notify(who, { app = "chirps", titleKey = "note." .. key, textKey = if text ~= "" then "note.text" else "note.photo", fields = { who = face.name or "@" .. (face.handle or face.number or "?"), text = cut(text, 120) }, params = { id = id }, quiet = quiet })
	if not quiet then Phone.badge(who, "chirps", unseen(who)) end
end

-- Waits. Name, words and picture somebody chose, and how much they chirped.
local function profile(p, who: string)
	local row, ok = Phone.one("SELECT bio FROM phone_tweet_people WHERE who=?", { who })
	local n = Phone.one("SELECT COUNT(*) AS n FROM phone_tweets t LEFT JOIN phone_tweet_more m ON m.post_id=t.post_id WHERE t.sender=? AND t.sent_at>=? AND COALESCE(m.again,'')=''", { who, Phone.expiry() })
	local l = Phone.one("SELECT COUNT(*) AS n FROM phone_tweet_likes l JOIN phone_tweets t ON t.post_id=l.post_id WHERE t.sender=?", { who })
	if not ok or not n or not l then return nil, "storage" end
	local posts = tonumber(n.n) or 0
	-- Somebody who never came here isn't shown: a number alone says nothing.
	if not row and posts == 0 and who ~= p.citizenid then return nil, "not_found" end
	local face = people({ who })[who]
	return { number = if who == p.citizenid then Phone.number(who) else face.number, handle = face.handle, me = who == p.citizenid, name = face.name, bio = row and row.bio ~= "" and row.bio or nil, photo = face.photo, posts = posts, likes = tonumber(l.n) or 0 }
end

local tags, tagsAt = {}, -999
-- Waits. The words with # that were chirped most of late.
local function trends()
	if os.clock() - tagsAt < 60 then return tags end
	tagsAt = os.clock()
	local count, names = {}, {}
	for _, r in Phone.all("SELECT body FROM phone_tweets WHERE sent_at>=? AND body LIKE '%#%' ORDER BY sent_at DESC,post_id DESC LIMIT 300", { Phone.expiry() }) or {} do
		local here = {}
		for tag in r.body:gmatch("#([%w_\128-\255]+)") do
			local key = tag:lower()
			if here[key] or #tag > 60 or not utf8.len(tag) then continue end
			here[key] = true
			if not count[key] then
				count[key], names[key] = 0, tag
			end
			count[key] += 1
		end
	end
	tags = {}
	for key, n in count do table.insert(tags, { tag = names[key], n = n }) end
	table.sort(tags, function(a, b) return a.n > b.n or a.n == b.n and a.tag < b.tag end)
	while #tags > 8 do table.remove(tags) end
	return tags
end

Phone.app("chirps", {
	limit = { feed = 0.25, post = 2, like = 0.25, again = 0.6, delete = 0.5, search = 0.3, edit = 1, report = 3, activity = 0.5 },
	state = function(p)
		if newest == nil then
			local row, ok = Phone.one(FROM .. `WHERE t.sent_at>=? AND {NOT_REPLY} AND COALESCE(m.again,'')='' ORDER BY t.sent_at DESC,t.post_id DESC LIMIT 1`, { Phone.expiry() })
			if ok then
				local face = row and people({ row.sender })[row.sender]
				newest = row and { id = row.post_id, at = tonumber(row.sent_at), text = cut(row.body, 140), photo = row.photo ~= "" or nil, number = face.number, handle = face.handle, name = face.name } or false
			end
		end
		return { latest = newest or nil, report = Phone.running("leonidamp_report") or nil }, unseen(p.citizenid)
	end,
	ask = {
		-- {after} the feed; {by = number, kind = posts | replies | photos | likes} what somebody wrote, or what one liked oneself.
		feed = function(p, d)
			if d.by == nil then
				if d.after == nil then watching[p.source] = os.time() end
				return page(p, NOT_REPLY, {}, d.after)
			end
			local who = whose(p, d.by)
			if not who then return nil, "not_found" end
			if d.kind == "replies" then return page(p, "t.sender=? AND " .. IS_REPLY, { who }, d.after) end
			if d.kind == "photos" then return page(p, "t.sender=? AND COALESCE(m.photo,'')<>''", { who }, d.after) end
			if d.kind == "likes" then return page(p, "t.post_id IN (SELECT post_id FROM phone_tweet_likes WHERE who=?)", { p.citizenid }, d.after) end
			return page(p, "t.sender=? AND " .. NOT_REPLY, { who }, d.after)
		end,
		-- A chirp, what it answers, and its replies (the oldest first).
		thread = function(p, d)
			local row = chirp(d.id)
			if not row or row.again ~= "" then return nil, "not_found" end
			local replies, why = page(p, "m.parent=?", { row.post_id }, d.after, true)
			if not replies then return nil, why end
			if d.after ~= nil then return replies end
			watching[p.source] = os.time()
			local chain, at = { row }, row
			while at and at.parent ~= "" and #chain < 4 do
				at = chirp(at.parent)
				if at then table.insert(chain, 1, at) end
			end
			replies.chain = dress(chain, p.citizenid)
			replies.lost = #chain < 4 and chain[1].parent ~= "" or nil
			return replies
		end,
		post = function(p, d)
			if d.text ~= nil and type(d.text) ~= "string" then return nil, "invalid" end
			local text = Phone.clean(d.text, Config.message, true)
			if not text and type(d.text) == "string" and d.text:find("%S") then return nil, "long" end
			text = (text or ""):gsub("\n\n\n+", "\n\n")
			local wants = d.photo ~= nil and d.photo ~= ""
			if text == "" and not wants then return nil, "empty" end
			local parent = nil
			if d.parent ~= nil then
				parent = chirp(d.parent)
				if not parent or parent.again ~= "" then return nil, "not_found" end
			end
			local photo = wants and Phone.sharePhoto(p, d.photo, "chirps") or ""
			if wants and photo == "" then return nil, "photo" end
			local id = Phone.id()
			if photo ~= "" or parent then
				if not Phone.run("INSERT INTO phone_tweet_more(post_id,photo,parent) VALUES(?,?,?)", { id, photo, parent and parent.post_id or "" }) then return nil, "storage" end
			end
			if Phone.run("INSERT INTO phone_tweets(post_id,sender,body,sent_at) VALUES(?,?,?,?)", { id, p.citizenid, text, os.time() }) ~= 1 then return nil, "storage" end
			if not parent then newest = nil end
			tell("new", { id = id, parent = parent and parent.post_id or nil }, p.source)
			LM.events.thread(function()
				local told = {}
				if parent then
					told[parent.sender] = true
					ring(p, parent.sender, "reply", id, text)
				end
				for n, word in words(text) do
					if n > 5 or not p.source then break end
					local who = whose(p, if word:match("^%d%d%d%d%d%d$") then word else "@" .. word)
					if who and not told[who] then
						told[who] = true
						ring(p, who, "mention", id, text)
					end
				end
			end)
			local row = chirp(id)
			return row and dress({ row }, p.citizenid)[1] or true
		end,
		like = function(p, d)
			local row = chirp(d.id)
			if not row or row.again ~= "" then return nil, "not_found" end
			if type(d.on) ~= "boolean" then return nil, "invalid" end
			if not d.on then return Phone.run("DELETE FROM phone_tweet_likes WHERE post_id=? AND who=?", { row.post_id, p.citizenid }) ~= nil, "storage" end
			local n = Phone.run("INSERT INTO phone_tweet_likes(post_id,who,at) VALUES(?,?,?) ON CONFLICT DO NOTHING", { row.post_id, p.citizenid, os.time() })
			if not n then return nil, "storage" end
			-- Quietly, and once for each chirp: a heart that comes and goes doesn't ring again.
			if n == 1 and LM.events.cooldown(p.source, "chirps:heart:" .. row.post_id, 3600) then ring(p, row.sender, "like", row.post_id, row.body, true) end
			return true
		end,
		again = function(p, d)
			local row = chirp(d.id)
			if not row or row.again ~= "" then return nil, "not_found" end
			if type(d.on) ~= "boolean" then return nil, "invalid" end
			local mine = Phone.one("SELECT m.post_id FROM phone_tweet_more m JOIN phone_tweets t ON t.post_id=m.post_id WHERE m.again=? AND t.sender=?", { row.post_id, p.citizenid })
			if not d.on then
				if mine then
					if not Phone.run("DELETE FROM phone_tweets WHERE post_id=? AND sender=?", { mine.post_id, p.citizenid }) then return nil, "storage" end
					Phone.run("DELETE FROM phone_tweet_more WHERE post_id=?", { mine.post_id })
				end
				return true
			end
			if mine then return true end
			local id = Phone.id()
			if not Phone.run("INSERT INTO phone_tweet_more(post_id,again) VALUES(?,?)", { id, row.post_id }) then return nil, "storage" end
			if Phone.run("INSERT INTO phone_tweets(post_id,sender,body,sent_at) VALUES(?,?,'',?)", { id, p.citizenid, os.time() }) ~= 1 then return nil, "storage" end
			tell("new", { id = id }, p.source)
			if LM.events.cooldown(p.source, "chirps:again:" .. row.post_id, 3600) then ring(p, row.sender, "again", row.post_id, row.body, true) end
			return true
		end,
		delete = function(p, d)
			local id = idOf(d.id)
			local row = id and Phone.one(FROM .. "WHERE t.post_id=? AND t.sender=?", { id, p.citizenid })
			if not row then return nil, "not_found" end
			if Phone.run("DELETE FROM phone_tweets WHERE post_id=? AND sender=?", { id, p.citizenid }) ~= 1 then return nil, "storage" end
			Phone.run("DELETE FROM phone_tweets WHERE post_id IN (SELECT post_id FROM phone_tweet_more WHERE again=?)", { id })
			Phone.run("DELETE FROM phone_tweet_more WHERE post_id=? OR again=?", { id, id })
			Phone.run("DELETE FROM phone_tweet_likes WHERE post_id=?", { id })
			if row.photo ~= "" and not Phone.one("SELECT post_id FROM phone_tweet_more WHERE photo=?", { row.photo }) then Phone.unsharePhoto(row.photo, "chirps") end
			newest = nil
			tell("gone", { id = id })
			return true
		end,
		profile = function(p, d)
			local who = if d.number == nil then p.citizenid else whose(p, d.number)
			if not who then return nil, "not_found" end
			return profile(p, who)
		end,
		edit = function(p, d)
			local name = if d.name == nil or d.name == "" then "" else Phone.clean(d.name, 24)
			local bio = if d.bio == "" then "" else Phone.clean(d.bio, 120)
			if not name or not bio then return nil, "invalid" end
			-- The @ stands for a number; nobody writes themselves another one.
			name = LM.lib.trim((name:gsub("@", ""))) or ""
			local was = Phone.one("SELECT name,photo FROM phone_tweet_people WHERE who=?", { p.citizenid })
			local before = was and was.photo or ""
			local photo = if d.photo == nil or d.photo == "" then "" else idOf(d.photo)
			-- With a Leonida ID the name and the picture are changed there; here only the words about oneself.
			if account(p.citizenid) then name, photo = was and was.name or "", before end
			if not photo then return nil, "invalid" end
			if photo ~= "" and photo ~= before and not Phone.sharePhoto(p, photo, "avatar") then return nil, "photo" end
			if not Phone.run("INSERT INTO phone_tweet_people(who,name,bio,photo) VALUES(?,?,?,?) ON CONFLICT(who) DO UPDATE SET name=excluded.name,bio=excluded.bio,photo=excluded.photo", { p.citizenid, name, bio, photo }) then return nil, "storage" end
			-- The same picture may be that of the Leonida ID: then it stays to be seen.
			if before ~= "" and before ~= photo and (not Phone.account or (Phone.account(p.citizenid) or {}).photo ~= before) then Phone.unsharePhoto(before, "avatar") end
			newest = nil
			return profile(p, p.citizenid)
		end,
		-- Without words: what is talked about. With: people, and chirps with these words.
		search = function(p, d)
			if d.q == nil then return { tags = trends() } end
			local q = Phone.clean(d.q, 60)
			if not q then return nil, "invalid" end
			local found, why = page(p, "COALESCE(m.again,'')='' AND LOWER(t.body) LIKE ? ESCAPE '!'", { like(q) }, d.after)
			if not found then return nil, why end
			if d.after == nil and q:sub(1, 1) ~= "#" then
				local list, digits = {}, q:gsub("^@", "")
				local who = if digits:match("^%d%d%d%d%d%d$") then whose(p, digits) elseif digits:match("^[%w_%.%-]+$") then whose(p, "@" .. digits) else nil
				if who then table.insert(list, { who = who }) end
				local names = Phone.all("SELECT who FROM phone_tweet_people WHERE LOWER(name) LIKE ? ESCAPE '!' ORDER BY name LIMIT 5", { like(digits) }) or {}
				if Phone.account then
					for _, r in Phone.all("SELECT owner AS who FROM phone_accounts WHERE findable=1 AND (LOWER(name) LIKE ? ESCAPE '!' OR handle LIKE ? ESCAPE '!') ORDER BY name LIMIT 8", { like(digits), like(digits) }) or {} do table.insert(names, r) end
				end
				local had = { [who or ""] = true }
				for _, r in names do
					-- Found by what they show now, not by a name from before their Leonida ID.
					local face = not had[r.who] and people({ r.who })[r.who]
					had[r.who] = true
					if face and ((face.name or "") .. " " .. (face.handle or "")):lower():find(digits:lower(), 1, true) then table.insert(list, r) end
				end
				found.people = {}
				for _, r in list do
					local one = profile(p, r.who)
					if one then table.insert(found.people, one) end
				end
			end
			return found
		end,
		-- What others did with one's own chirps, the last first.
		activity = function(p)
			local me, since, out = p.citizenid, Phone.expiry(), {}
			local number, mine = Phone.number(me), account(me)
			local handle = mine and mine.handle or number or "?"
			local function add(kind: string, rows)
				for _, r in rows or {} do table.insert(out, { kind = kind, who = r.who, at = tonumber(r.at), id = r.id, text = cut(r.body, 100) }) end
			end
			add("like", Phone.all("SELECT l.who,l.at,l.post_id AS id,t.body FROM phone_tweet_likes l JOIN phone_tweets t ON t.post_id=l.post_id WHERE t.sender=? AND l.who<>? ORDER BY l.at DESC LIMIT 20", { me, me }))
			add("reply", Phone.all("SELECT t.sender AS who,t.sent_at AS at,t.post_id AS id,t.body FROM phone_tweets t JOIN phone_tweet_more m ON m.post_id=t.post_id JOIN phone_tweets o ON o.post_id=m.parent WHERE o.sender=? AND t.sender<>? AND t.sent_at>=? ORDER BY t.sent_at DESC LIMIT 20", { me, me, since }))
			add("again", Phone.all("SELECT t.sender AS who,t.sent_at AS at,o.post_id AS id,o.body FROM phone_tweets t JOIN phone_tweet_more m ON m.post_id=t.post_id JOIN phone_tweets o ON o.post_id=m.again WHERE o.sender=? AND t.sender<>? AND t.sent_at>=? ORDER BY t.sent_at DESC LIMIT 20", { me, me, since }))
			local calls = {}
			for _, r in Phone.all("SELECT sender AS who,sent_at AS at,post_id AS id,body FROM phone_tweets WHERE (body LIKE ? OR LOWER(body) LIKE ? ESCAPE '!') AND sender<>? AND sent_at>=? ORDER BY sent_at DESC LIMIT 40", { "%@" .. (number or "?") .. "%", like("@" .. handle), me, since }) or {} do
				if #calls < 20 and named(r.body, number, handle) then table.insert(calls, r) end
			end
			add("mention", calls)
			table.sort(out, function(a, b) return a.at > b.at or a.at == b.at and a.id > b.id end)
			while #out > 40 do table.remove(out) end
			local who = {}
			for _, v in out do table.insert(who, v.who) end
			local faces, list, seen = people(who), {}, {}
			for _, v in out do
				-- A reply that also names one is told once, as the reply.
				local key = v.id .. (if v.kind == "mention" then "reply" else v.kind) .. v.who
				if seen[key] or v.kind == "mention" and seen[v.id .. "reply" .. v.who] then continue end
				seen[key] = true
				v.by, v.who = faces[v.who], nil
				table.insert(list, v)
			end
			return { list = list }
		end,
		report = function(p, d)
			local row = chirp(d.id)
			if not row or row.again ~= "" then return nil, "not_found" end
			if row.sender == p.citizenid then return nil, "invalid" end
			if not Phone.running("leonidamp_report") then return nil, "missing" end
			local words = if row.photo ~= "" then row.body .. " [photo]" else row.body
			local ok, sent = pcall(call, "leonidamp_report", "file", p.source, Phone.say("chirpReport", { number = Phone.number(row.sender) or "?", who = row.sender, text = words }))
			if not ok then return nil, "missing" end
			return sent == true, "report"
		end,
	},
})

LM.events.on("playerUnloaded", function(p, _, source)
	local id = source or p.source
	if id then coming[id], spent[id], watching[id] = nil, nil, nil end
end)
Phone.hourly(function()
	local old = Phone.expiry()
	Phone.run("DELETE FROM phone_tweets WHERE sent_at<?", { old })
	-- A re-chirp goes with what it points at. The rest is what belongs to chirps that are gone.
	Phone.run("DELETE FROM phone_tweets WHERE post_id IN (SELECT post_id FROM phone_tweet_more WHERE again<>'' AND again NOT IN (SELECT post_id FROM phone_tweets))")
	Phone.run("DELETE FROM phone_tweet_more WHERE post_id NOT IN (SELECT post_id FROM phone_tweets)")
	Phone.run("DELETE FROM phone_tweet_likes WHERE post_id NOT IN (SELECT post_id FROM phone_tweets)")
	Phone.run("DELETE FROM phone_shared WHERE at<?", { old })
	Phone.run("DELETE FROM phone_photos WHERE kept=0 AND id NOT IN (SELECT photo FROM phone_shared)")
	newest = nil
end)
