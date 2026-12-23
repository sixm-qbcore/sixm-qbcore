-- Leonida ID and Leonida Cloud: the account of a character. Its name (@handle), face and passcode, what is kept and how much
-- room it takes, their phones, who may see where they are, and their family. The page is ui/apps/account.js.
--
-- For the other apps:
--   Phone.account(citizenid)      -> {handle, name, photo, hue, hidden}: at once for who is here or was asked about, else it waits
--                                 hidden: doesn't want to be found; only for people who know them
--   Phone.accounts(ids)           waits: reads those of a list that aren't known yet
--   Phone.byHandle("@ann.dale")   waits -> citizenid, if this handle may lead to their number. With true: in any case
--   Phone.familyDates(citizenid)  waits -> the family's dates, as the calendar lists its own
-- For other resources: call("leonidamp_phone", "account", citizenid) and "byHandle", both at once from memory, and the event
-- leonidamp:phone:account(citizenid, account or false) when one changes.

Phone.table("CREATE TABLE IF NOT EXISTS phone_accounts(owner TEXT PRIMARY KEY, handle TEXT NOT NULL UNIQUE, name TEXT NOT NULL, photo TEXT NOT NULL, hue INTEGER NOT NULL, bio TEXT NOT NULL, findable INTEGER NOT NULL, shows INTEGER NOT NULL, off_data TEXT NOT NULL, made_at BIGINT NOT NULL)")
-- Every handle somebody has or had. left_at 0: in use. For a week after that only its last owner may have it back, so that
-- nobody can put on another one's name the moment they change it.
Phone.table("CREATE TABLE IF NOT EXISTS phone_account_handles(handle TEXT PRIMARY KEY, owner TEXT NOT NULL, left_at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_account_handles_owner ON phone_account_handles(owner)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_account_codes(owner TEXT PRIMARY KEY, salt TEXT NOT NULL, hash TEXT NOT NULL, rounds INTEGER NOT NULL, digits INTEGER NOT NULL, wrong INTEGER NOT NULL, wait_until BIGINT NOT NULL, reset_at BIGINT NOT NULL)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_account_devices(owner TEXT NOT NULL, item TEXT NOT NULL, name TEXT NOT NULL, first_at BIGINT NOT NULL, last_at BIGINT NOT NULL, here INTEGER NOT NULL, x DOUBLE PRECISION, y DOUBLE PRECISION, z DOUBLE PRECISION, PRIMARY KEY(owner, item))")
-- `peer` sees where `owner` is. state 0: offered, the peer hasn't agreed; 1: both have; 2: the peer asked for it.
Phone.table("CREATE TABLE IF NOT EXISTS phone_account_shares(id TEXT PRIMARY KEY, owner TEXT NOT NULL, peer TEXT NOT NULL, state INTEGER NOT NULL, how TEXT NOT NULL, until_at BIGINT NOT NULL, at BIGINT NOT NULL, UNIQUE(owner, peer))")
Phone.table("CREATE INDEX IF NOT EXISTS phone_account_shares_peer ON phone_account_shares(peer)")
-- One family for each member, by the key of the table.
Phone.table("CREATE TABLE IF NOT EXISTS phone_family_members(member TEXT PRIMARY KEY, family TEXT NOT NULL, places INTEGER NOT NULL, at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_family_members_family ON phone_family_members(family)")
Phone.table("CREATE TABLE IF NOT EXISTS phone_family_asks(family TEXT NOT NULL, member TEXT NOT NULL, by_who TEXT NOT NULL, at BIGINT NOT NULL, PRIMARY KEY(family, member))")
-- kind: photo (data is its id), date, todo
Phone.table("CREATE TABLE IF NOT EXISTS phone_family_items(id TEXT PRIMARY KEY, family TEXT NOT NULL, kind TEXT NOT NULL, by_who TEXT NOT NULL, data TEXT NOT NULL, at BIGINT NOT NULL)")
Phone.table("CREATE INDEX IF NOT EXISTS phone_family_items_family ON phone_family_items(family, kind)")

local DAY = 86400
local WEEK = 7 * DAY
local EVER = 4102444800 -- a share of a photo without an end, as in media.luau
local FAMILY = 6 -- people
local ITEMS = { photo = 60, date = 60, todo = 60 } -- of a family
local SHARES = 20 -- people who may see one person
local ROUNDS = 3000

local function num(v: any): number return tonumber(v) or 0 end
local function here(citizenid: string) return LM.players.getPlayerByCitizenId(citizenid) end
local function known_id(v: any): boolean return type(v) == "string" and #v <= 40 and v:match("^[%w%-_]+$") ~= nil end
local function marks(n: number): string return string.rep("?,", n):sub(1, -2) end

-- One deed at a time for each person (and each family): two at once can't both pass the same look.
local busy = {}
local function alone(key: string, fn)
	return function(p, d)
		local k = key .. p.citizenid
		if busy[k] then return nil, "slow" end
		busy[k] = true
		local ok, value, why, words = pcall(fn, p, d)
		busy[k] = nil
		if not ok then error(value, 0) end
		return value, why, words
	end
end

---------------------------------------------------------------------------
-- What is known
---------------------------------------------------------------------------

local accounts, handles = {}, {} -- citizenid -> account, or false: has none; handle -> citizenid
local function learn(r)
	local ok, off = pcall(json.decode, r.off_data)
	local a = { handle = r.handle, name = r.name, photo = if r.photo ~= "" then r.photo else nil, hue = if num(r.hue) >= 0 then num(r.hue) else nil, bio = r.bio, findable = num(r.findable) == 1, shows = num(r.shows) == 1, off = if ok and type(off) == "table" then off else {}, made = num(r.made_at) }
	accounts[r.owner], handles[r.handle] = a, r.owner
	return a
end
-- Waits the first time. nil: none, or the database is silent.
local function account(citizenid: string)
	local a = accounts[citizenid]
	if a ~= nil then return a or nil end
	local row, ok = Phone.one("SELECT * FROM phone_accounts WHERE owner=?", { citizenid })
	-- Made while the question was on its way.
	if accounts[citizenid] then return accounts[citizenid] end
	if row then return learn(row) end
	if ok then accounts[citizenid] = false end
	return nil
end
local function public(citizenid: string)
	local a = accounts[citizenid]
	return if a then { handle = a.handle, name = a.name, photo = a.photo, hue = a.hue, hidden = not a.findable or nil } else nil
end
function Phone.account(citizenid: string)
	account(citizenid)
	return public(citizenid)
end
function Phone.accounts(ids)
	local list, seen = {}, {}
	for _, id in ids do
		if type(id) == "string" and accounts[id] == nil and not seen[id] then
			seen[id] = true
			table.insert(list, id)
		end
	end
	for i = 1, #list, 100 do
		local some = table.move(list, i, math.min(i + 99, #list), 1, {})
		local rows = Phone.all("SELECT * FROM phone_accounts WHERE owner IN (" .. marks(#some) .. ")", some)
		if not rows then return end
		for _, r in rows do learn(r) end
		for _, id in some do
			if accounts[id] == nil then accounts[id] = false end
		end
	end
end

-- 3 to 20 of a-z 0-9 . _ with a letter in it, so that nobody takes it for a number; no point at the ends or two in a row.
local RESERVED = {}
for word in ("admin administrator moderator mod staff support help helpdesk system server console root owner official security leonida leonidaos leonidaid leonidacloud leonidamp cloud account phone police sheriff lspd vcpd ems medic hospital fire dispatch emergency government governor mayor cityhall bank banking everyone here all null nil undefined me you chirps mail"):gmatch("%S+") do RESERVED[word] = true end
local function shape(text: any): (string?, string?)
	if type(text) ~= "string" or #text > 60 then return nil, "handle" end
	local handle = text:lower():gsub("^%s*@?", ""):gsub("%s+$", "")
	if #handle < 3 or #handle > 20 or handle:match("[^a-z0-9._]") or not handle:match("%l") or handle:match("^%.") or handle:match("%.$") or handle:find("..", 1, true) then return nil, "handle" end
	if RESERVED[(handle:gsub("[._%d]", ""))] then return nil, "reserved" end
	return handle
end
function Phone.byHandle(text: any, any_: boolean?): string?
	local handle = shape(text)
	if not handle then return nil end
	local id = handles[handle]
	if not id then
		local row = Phone.one("SELECT * FROM phone_accounts WHERE handle=?", { handle })
		if not row then return nil end
		if not accounts[row.owner] then learn(row) end
		id = row.owner
	end
	local a = accounts[id]
	if not a or a.handle ~= handle or not any_ and not (a.findable and a.shows) then return nil end
	return id
end

---------------------------------------------------------------------------
-- The passcode: salted SHA-256, many times over. The runtime has no hash of its own.
---------------------------------------------------------------------------

local K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}
local band, bxor, bnot, rot, shr, bor = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift, bit32.bor
-- The digest of one block: w holds its sixteen words, and the rest is room to work in.
local function block(w)
	for i = 17, 64 do
		local a, b = w[i - 15], w[i - 2]
		w[i] = bor(w[i - 16] + bxor(rot(a, 7), rot(a, 18), shr(a, 3)) + w[i - 7] + bxor(rot(b, 17), rot(b, 19), shr(b, 10)))
	end
	local a, b, c, d, e, f, g, h = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
	for i = 1, 64 do
		local t = h + bxor(rot(e, 6), rot(e, 11), rot(e, 25)) + bxor(band(e, f), band(bnot(e), g)) + K[i] + w[i]
		local u = bxor(rot(a, 2), rot(a, 13), rot(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))
		h, g, f, e, d, c, b, a = g, f, e, bor(d + t), c, b, a, bor(t + u)
	end
	return bor(a + 0x6a09e667), bor(b + 0xbb67ae85), bor(c + 0x3c6ef372), bor(d + 0xa54ff53a), bor(e + 0x510e527f), bor(f + 0x9b05688c), bor(g + 0x1f83d9ab), bor(h + 0x5be0cd19)
end
-- Waits: a slice at a time, so that nobody else does. Each round is SHA-256(the last one .. salt .. code), from 32 zero bytes.
local function digest(salt: string, code: string, rounds: number): string
	local text = salt .. code -- 16 and at most 6 letters: with the 32 bytes before them one block
	local tail = text .. "\128" .. string.rep("\0", 24 - #text - 1)
	local rest = {}
	for i = 1, 6 do
		local a, b, c, d = tail:byte(i * 4 - 3, i * 4)
		rest[i] = a * 16777216 + b * 65536 + c * 256 + d
	end
	local w = table.create(64, 0)
	local a, b, c, d, e, f, g, h = 0, 0, 0, 0, 0, 0, 0, 0
	for n = 1, rounds do
		w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8] = a, b, c, d, e, f, g, h
		for i = 1, 6 do w[8 + i] = rest[i] end
		w[15], w[16] = 0, (32 + #text) * 8
		a, b, c, d, e, f, g, h = block(w)
		if n % 250 == 0 then LM.events.wait(0) end
	end
	return ("%08x%08x%08x%08x%08x%08x%08x%08x"):format(a, b, c, d, e, f, g, h)
end

local function code_of(v: any): string? return if type(v) == "string" and (#v == 4 or #v == 6) and not v:match("%D") then v else nil end
local codes = {} -- citizenid -> its row, or false: none. Only of who is here
local function lock(citizenid: string)
	if codes[citizenid] ~= nil then return codes[citizenid] or nil, true end
	local row, ok = Phone.one("SELECT * FROM phone_account_codes WHERE owner=?", { citizenid })
	if not ok then return nil, false end
	local c = row and { salt = row.salt, hash = row.hash, rounds = num(row.rounds), digits = num(row.digits), wrong = num(row.wrong), wait = num(row.wait_until), reset = num(row.reset_at) }
	if here(citizenid) then codes[citizenid] = c or false end
	return c, true
end
local TRIES, PAUSES = 5, { 30, 60, 300, 900, 3600 } -- wrong ones that are free; then seconds until the next one
local function attempt(p, code: any)
	local who = p.citizenid
	local c, ok = lock(who)
	if not ok then return nil, "storage" end
	if not c then return { right = true } end
	if c.wait > os.time() then return { right = false, left = 0, ["until"] = c.wait } end
	code = code_of(code)
	if not code then return nil, "invalid" end
	-- Counted before it is looked at: a server that stops in the middle gives no try away.
	local wrong = c.wrong + 1
	local wait = if wrong >= TRIES then os.time() + PAUSES[math.min(#PAUSES, wrong - TRIES + 1)] else 0
	if not Phone.run("UPDATE phone_account_codes SET wrong=?,wait_until=? WHERE owner=?", { wrong, wait, who }) then return nil, "storage" end
	c.wrong, c.wait = wrong, wait
	if digest(c.salt, code, c.rounds) ~= c.hash then return { right = false, left = math.max(0, TRIES - wrong), ["until"] = if wait > 0 then wait else nil } end
	-- Who knows it doesn't need the way for those who forgot.
	Phone.run("UPDATE phone_account_codes SET wrong=0,wait_until=0,reset_at=0 WHERE owner=?", { who })
	c.wrong, c.wait, c.reset = 0, 0, 0
	return { right = true }
end
-- Waits. {right, left, until}: `left` free tries, `until` when the next may come. Without a passcode everything is right.
-- One after the other, whatever it is for: two at once would count as one.
local function try(p, code: any)
	local key = "try:" .. p.citizenid
	if busy[key] then return nil, "slow" end
	busy[key] = true
	local ok, r, why = pcall(attempt, p, code)
	busy[key] = nil
	if not ok then error(r, 0) end
	return r, why
end
-- For what needs the passcode again: true, or nil and why.
local function guard(p, code: any)
	if not lock(p.citizenid) then return true end
	if code == nil then return nil, "code_needed" end
	local r, why = try(p, code)
	if not r then return nil, why end
	if r.right then return true end
	return nil, if r["until"] then "code_wait" else "code_wrong"
end
local function forget(who: string): boolean
	if not Phone.run("DELETE FROM phone_account_codes WHERE owner=?", { who }) then return false end
	codes[who] = if here(who) then false else nil
	return true
end

---------------------------------------------------------------------------
-- People, as somebody else sees them
---------------------------------------------------------------------------

-- Waits. citizenid -> {name, handle, photo, hue, number}. The name `viewer` gave them comes first, and the number only if
-- they have it already or it is shown to everybody.
local function faces(viewer: string, ids)
	local out = {}
	if #ids == 0 then return out end
	Phone.accounts(ids)
	local rows, saved = {}, {}
	for _, id in ids do table.insert(rows, { id = id }) end
	Phone.preload(rows, "id")
	for _, r in Phone.all("SELECT peer,alias FROM phone_contacts WHERE owner_id=? AND peer IN (" .. marks(#ids) .. ")", { viewer, table.unpack(ids) }) or {} do saved[r.peer] = r.alias end
	for _, id in ids do
		local a = accounts[id] or nil
		out[id] = { name = saved[id] or a and a.name or "?", handle = a and a.handle, photo = a and a.photo, hue = a and a.hue, number = if saved[id] or a and a.shows then Phone.number(id) else nil, contact = saved[id] ~= nil or nil }
	end
	return out
end
-- Waits. The person behind "@handle" or six digits a page sent: somebody with a Leonida ID who may be found.
local function target(p, to: any)
	if type(to) ~= "string" or #to > 60 then return nil, "invalid" end
	local digits, id = to:gsub("[%s%-]", ""), nil
	if digits:match("^%d%d%d%d%d%d$") then id = Phone.owner(digits) else id = Phone.byHandle(to, true) end
	if not id then return nil, "nobody" end
	if id == p.citizenid then return nil, "self" end
	local a = account(id)
	if Phone.blocked(id, p.citizenid) then return nil, "nobody" end
	if not digits:match("^%d+$") and not a.findable and not Phone.one("SELECT 1 AS yes FROM phone_contacts WHERE owner_id=? AND peer=?", { p.citizenid, id }) then return nil, "nobody" end
	if not a then return nil, "no_account" end
	return id
end
local toldAt = {} -- so that offering and taking back again and again doesn't ring each time
local function tellOf(viewer: string, about: string, key: string, params: any?)
	local mark = viewer .. about .. key
	if toldAt[mark] and now() - toldAt[mark] < 60 then return end
	toldAt[mark] = now()
	local face = faces(viewer, { about })[about]
	Phone.notify(viewer, { app = "account", titleKey = "n." .. key, textKey = "n." .. key .. "Text", fields = { who = face.name }, params = params, group = "account:" .. key })
end

---------------------------------------------------------------------------
-- What the page always knows: OS.state.account
---------------------------------------------------------------------------

local LIVE = "state=1 AND (until_at=0 OR until_at>?)"
-- Waits. false: no account.
local function view(citizenid: string)
	local a = account(citizenid)
	if not a then return false, 0 end
	local c, now = lock(citizenid), os.time()
	-- Until when each of those who may see them can: 0 is until it is stopped. The page counts, so that it is right at the second.
	local seen = {}
	for _, r in Phone.all("SELECT until_at FROM phone_account_shares WHERE owner=? AND " .. LIVE, { citizenid, now }) or {} do table.insert(seen, num(r.until_at)) end
	local mine = Phone.one("SELECT family,places FROM phone_family_members WHERE member=?", { citizenid })
	local others = mine and num(mine.places) == 1 and Phone.one("SELECT COUNT(*) AS n FROM phone_family_members WHERE family=? AND places=1 AND member<>?", { mine.family, citizenid })
	local asks = Phone.one("SELECT (SELECT COUNT(*) FROM phone_account_shares WHERE state=0 AND peer=? OR state=2 AND owner=?) + (SELECT COUNT(*) FROM phone_family_asks WHERE member=?) AS n", { citizenid, citizenid, citizenid })
	local n = num(asks and asks.n)
	return {
		handle = a.handle, name = a.name, photo = a.photo, hue = a.hue, bio = a.bio, made = a.made, findable = a.findable, shows = a.shows, off = a.off,
		locked = c and c.digits or nil, wait = c and c.wait > now and c.wait or nil, reset = c and c.reset > 0 and c.reset + DAY or nil,
		seen = seen, family = mine ~= nil, familySees = num(others and others.n), asks = n,
	}, n
end
-- To their own page, if they are here. `about`: citizenids whose people lists have changed, too.
local function changed(citizenid: string)
	local p = here(citizenid)
	if not p or not Phone.carried(p) then return end
	local state, n = view(citizenid)
	Phone.push(p, "account", "changed", state)
	Phone.badge(p, "account", n)
end
local function announce(citizenid: string) emit("leonidamp:phone:account", citizenid, public(citizenid) or false) end

---------------------------------------------------------------------------
-- Name and face
---------------------------------------------------------------------------

-- Waits. When they may take another handle: 0 is now.
local function handleFrom(citizenid: string): number
	local row = Phone.one("SELECT COALESCE(MAX(left_at),0) AS at FROM phone_account_handles WHERE owner=?", { citizenid })
	local at = num(row and row.at)
	return if at > os.time() - WEEK then at + WEEK else 0
end
-- Waits. Takes a handle, or says why not. The statement decides: of two at the same moment one gets it.
local function claim(citizenid: string, handle: string)
	local old = os.time() - WEEK
	local other, ok = Phone.one("SELECT handle FROM phone_account_handles WHERE owner=? AND left_at>? AND handle<>? AND NOT EXISTS(SELECT 1 FROM phone_account_handles WHERE owner=? AND left_at>? AND handle=?)", { citizenid, old, handle, citizenid, old, handle })
	if not ok then return nil, "storage" end
	if other then return nil, "handle_week" end
	local n = Phone.run("INSERT INTO phone_account_handles(handle,owner,left_at) VALUES(?,?,0) ON CONFLICT(handle) DO UPDATE SET owner=excluded.owner,left_at=0 WHERE phone_account_handles.owner=excluded.owner OR phone_account_handles.left_at>0 AND phone_account_handles.left_at<=?", { handle, citizenid, old })
	if not n then return nil, "storage" end
	if n == 0 then return nil, "taken" end
	return true
end
local function letGo(handle: string, citizenid: string)
	Phone.run("UPDATE phone_account_handles SET left_at=? WHERE handle=? AND owner=?", { os.time(), handle, citizenid })
	handles[handle] = nil
end
local function free(citizenid: string, handle: string)
	local row, ok = Phone.one("SELECT owner,left_at FROM phone_account_handles WHERE handle=?", { handle })
	if not ok then return nil end
	return not row or row.owner == citizenid or num(row.left_at) > 0 and num(row.left_at) <= os.time() - WEEK
end
-- Letters with a mark as those without: "José" makes jose.
local PLAIN = { ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["å"] = "a", ["ç"] = "c", ["è"] = "e", ["é"] = "e", ["ê"] = "e", ["ë"] = "e", ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i", ["ñ"] = "n", ["ò"] = "o", ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o", ["ø"] = "o", ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u", ["ý"] = "y", ["À"] = "a", ["Á"] = "a", ["Â"] = "a", ["Ä"] = "a", ["Ç"] = "c", ["È"] = "e", ["É"] = "e", ["Ê"] = "e", ["Í"] = "i", ["Î"] = "i", ["Ñ"] = "n", ["Ó"] = "o", ["Ô"] = "o", ["Ö"] = "o", ["Ú"] = "u", ["Ü"] = "u" }
local function suggest(p)
	local parts = {}
	for word in p.fullname:gsub("[\194-\244][\128-\191]*", PLAIN):lower():gmatch("[a-z0-9]+") do table.insert(parts, word) end
	local first, last = parts[1] or "", if #parts > 1 then parts[#parts] else ""
	local wishes = if last ~= "" then { first .. "." .. last, first .. last, first:sub(1, 1) .. "." .. last, first .. "_" .. last, last .. "." .. first, first .. "." .. last:sub(1, 1) } else { first, first .. ".leo", "its." .. first }
	for _ = 1, 4 do table.insert(wishes, (first .. last):sub(1, 16) .. math.random(10, 99)) end
	local list, seen = {}, {}
	for _, wish in wishes do
		local handle = shape(wish)
		if handle and not seen[handle] then
			seen[handle] = true
			table.insert(list, handle)
		end
	end
	if #list == 0 then return {} end
	local taken = {}
	for _, r in Phone.all("SELECT handle FROM phone_account_handles WHERE owner<>? AND (left_at=0 OR left_at>?) AND handle IN (" .. marks(#list) .. ")", { p.citizenid, os.time() - WEEK, table.unpack(list) }) or {} do taken[r.handle] = true end
	local out = {}
	for _, handle in list do
		if not taken[handle] and #out < 4 then table.insert(out, handle) end
	end
	return out
end

---------------------------------------------------------------------------
-- Phones
---------------------------------------------------------------------------

local MODELS = { phone = "Leonida One", leonida_phone_tide = "Tide S", leonida_phone_palmetto = "Palmetto 2", leonida_phone_mangrove = "Mangrove Tough", leonida_phone_neon = "Neon Strip", leonida_phone_marlin = "Marlin Max" }
local pocket, spot, used = {}, {}, {} -- source -> {item = true}; where they were last; when the phone was last noted as used
local function pocketOf(p)
	local has = {}
	for item in MODELS do has[item] = p:hasItem(item) or nil end
	return has
end
-- In a home or another place of its own a point says nothing about the city.
local function place(p)
	local at = p.source and player(p.source)
	if at and at.pos and (at.zone or 0) == 0 then spot[p.source] = { x = math.round(at.pos.x * 10) / 10, y = math.round(at.pos.y * 10) / 10, z = math.round(at.pos.z * 10) / 10 } end
	return p.source and spot[p.source]
end
-- Waits. Those of the list that are in the pocket now are seen now; what isn't there any more keeps its last place.
local function noteDevices(who: string, has, gone, at)
	local now = os.time()
	for item in has do
		Phone.run("INSERT INTO phone_account_devices(owner,item,name,first_at,last_at,here) VALUES(?,?,'',?,?,1) ON CONFLICT(owner,item) DO UPDATE SET last_at=excluded.last_at,here=1", { who, item, now, now })
		if at then Phone.run("UPDATE phone_account_devices SET x=?,y=?,z=? WHERE owner=? AND item=?", { at.x, at.y, at.z, who, item }) end
	end
	for item in gone do
		if at then Phone.run("UPDATE phone_account_devices SET here=0,last_at=?,x=?,y=?,z=? WHERE owner=? AND item=?", { now, at.x, at.y, at.z, who, item })
		else Phone.run("UPDATE phone_account_devices SET here=0,last_at=? WHERE owner=? AND item=?", { now, who, item }) end
	end
end
-- Waits. After a start or a new account: what the table says and what is in the pocket.
local function syncDevices(p)
	if not account(p.citizenid) then return end
	local has = pocketOf(p)
	pocket[p.source] = has
	local missing = {}
	for item in MODELS do if not has[item] then table.insert(missing, item) end end
	if #missing > 0 then Phone.run("UPDATE phone_account_devices SET here=0 WHERE owner=? AND here=1 AND item IN (" .. marks(#missing) .. ")", { p.citizenid, table.unpack(missing) }) end
	noteDevices(p.citizenid, has, {}, place(p))
end
LM.events.on("playerUpdated", function(p, key)
	if key ~= "items" or not p.source or not pocket[p.source] or not Phone.ready then return end
	local was, has = pocket[p.source], pocketOf(p)
	local came, gone, any = {}, {}, false
	for item in MODELS do
		if has[item] and not was[item] then came[item], any = true, true end
		if was[item] and not has[item] then gone[item], any = true, true end
	end
	if not any then return end
	pocket[p.source] = has
	local at = place(p)
	if account(p.citizenid) then noteDevices(p.citizenid, came, gone, at and table.clone(at)) end
end)

---------------------------------------------------------------------------
-- What is kept. off: what somebody doesn't want to have kept: it goes when they leave.
---------------------------------------------------------------------------

local GAMES = { "serpent", "blocks", "pairs", "merge" }
-- Waits. A part of the settings an app keeps by itself goes: `key` of `app`, or everything of it.
local function forgetKept(who: string, app: string, key: string?)
	if not key then return Phone.run("DELETE FROM phone_kept WHERE owner=? AND app=?", { who, app }) end
	local row = Phone.one("SELECT data FROM phone_kept WHERE owner=? AND app=?", { who, app })
	local ok, data = pcall(json.decode, row and row.data or "")
	if not ok or type(data) ~= "table" or data[key] == nil then return 0 end
	data[key] = nil
	if next(data) == nil then return Phone.run("DELETE FROM phone_kept WHERE owner=? AND app=?", { who, app }) end
	return Phone.run("UPDATE phone_kept SET data=? WHERE owner=? AND app=?", { json.encode(data), who, app })
end
-- away: when they leave. Without it: when they come, after a server that stopped without a word.
local SWITCHES = {
	calls = function(who, away) return Phone.run("DELETE FROM phone_recents WHERE owner=?" .. (if away then "" else " AND seen=1"), { who }) end, -- a call missed while away is still told
	notices = function(who, away) return if away then Phone.run("DELETE FROM phone_notices WHERE owner=?", { who }) else 0 end,
	scores = function(who)
		for _, game in GAMES do forgetKept(who, game) end
		return Phone.run("DELETE FROM phone_scores WHERE owner=?", { who })
	end,
	payees = function(who) return forgetKept(who, "wallet", "recent") end,
	sums = function(who) return forgetKept(who, "calculator") end,
}
local function sweep(who: string, away: boolean)
	local a = account(who)
	if not a then return end
	for key in a.off do
		if SWITCHES[key] then SWITCHES[key](who, away) end
	end
end

-- Waits. Each kind: how many, how many bytes (text: letters), and the most there may be.
local function counted(who: string)
	local out = {}
	local function count(id: string, statement: string, values, most: number?)
		local row = Phone.one(statement, values)
		out[id] = if row then { n = num(row.n), bytes = math.floor(num(row.b)), most = most } else nil
		return row ~= nil
	end
	local function rows(id: string, from: string, size: string, most: number?)
		return count(id, `SELECT COUNT(*) AS n, COALESCE(SUM({size}),0) AS b FROM {from}=?`, { who }, most)
	end
	-- Base64 in the table: four letters are three bytes of the picture.
	local ok = count("photos", "SELECT COUNT(*) AS n, COALESCE(SUM(LENGTH(thumb)+LENGTH(full_jpeg)),0)*3/4 AS b FROM phone_photos WHERE owner=? AND kept=1", { who }, Config.photos)
		and count("messages", [[SELECT COUNT(*) AS n, COALESCE(SUM(b),0) AS b FROM (
			SELECT LENGTH(s.body) AS b FROM phone_sms s LEFT JOIN phone_threads t ON t.owner=? AND t.thread=CASE WHEN s.sender=? THEN s.recipient ELSE s.sender END WHERE (s.sender=? OR s.recipient=?) AND s.sent_at>COALESCE(t.cleared_at,0)
			UNION ALL SELECT LENGTH(c.body) AS b FROM phone_chat c LEFT JOIN phone_threads t ON t.owner=? AND t.thread=c.group_id WHERE c.sender=? AND c.sent_at>COALESCE(t.cleared_at,0)) AS m]], { who, who, who, who, who, who })
		and count("mail", "SELECT COUNT(*) AS n, COALESCE(SUM(b),0) AS b FROM (SELECT LENGTH(subject)+LENGTH(body) AS b FROM phone_mail WHERE owner=? UNION ALL SELECT LENGTH(subject)+LENGTH(body) AS b FROM phone_mail_sent WHERE owner=?) AS m", { who, who })
		and rows("notes", "phone_items WHERE owner", "LENGTH(data)", 200)
		and rows("contacts", "phone_contacts WHERE owner_id", "LENGTH(alias)", Config.contacts)
		and rows("calls", "phone_recents WHERE owner", "40", 100)
		and rows("places", "phone_places WHERE owner", "LENGTH(name)+24", 40)
		and rows("scores", "phone_scores WHERE owner", "16")
		and rows("notices", "phone_notices WHERE owner", "LENGTH(data)", 50)
		and rows("settings", "phone_kept WHERE owner", "LENGTH(data)")
	return if ok then out else nil
end
-- Everything of a kind goes. What others got stays with them.
local CLEAR = {
	photos = function(who)
		if not Phone.run("UPDATE phone_photos SET kept=0 WHERE owner=?", { who }) then return nil end
		return Phone.run("DELETE FROM phone_photos WHERE owner=? AND id NOT IN (SELECT photo FROM phone_shared)", { who })
	end,
	messages = function(who)
		local now = os.time()
		local INTO = " ON CONFLICT(owner,thread) DO UPDATE SET read_at=excluded.read_at,cleared_at=excluded.cleared_at"
		return Phone.run("INSERT INTO phone_threads(owner,thread,read_at,cleared_at,pinned,muted) SELECT CAST(? AS TEXT), s.peer, CAST(? AS BIGINT), CAST(? AS BIGINT), 0, 0 FROM (SELECT recipient AS peer FROM phone_sms WHERE sender=? UNION SELECT sender AS peer FROM phone_sms WHERE recipient=?) AS s WHERE s.peer<>?" .. INTO, { who, now, now, who, who, who })
			and Phone.run("INSERT INTO phone_threads(owner,thread,read_at,cleared_at,pinned,muted) SELECT CAST(? AS TEXT), g.group_id, CAST(? AS BIGINT), CAST(? AS BIGINT), 0, 0 FROM (SELECT group_id FROM phone_groups WHERE owner=? UNION SELECT group_id FROM phone_members WHERE member=? AND accepted=1) AS g WHERE 1=1" .. INTO, { who, now, now, who, who })
	end,
	mail = function(who) return Phone.run("DELETE FROM phone_mail WHERE owner=?", { who }) and Phone.run("DELETE FROM phone_mail_from WHERE owner=?", { who }) and Phone.run("DELETE FROM phone_mail_sent WHERE owner=?", { who }) end,
	notes = function(who) return Phone.run("DELETE FROM phone_items WHERE owner=?", { who }) end,
	contacts = function(who) return Phone.run("DELETE FROM phone_contacts WHERE owner_id=?", { who }) and Phone.run("DELETE FROM phone_people WHERE owner=?", { who }) end,
	calls = function(who) return Phone.run("DELETE FROM phone_recents WHERE owner=?", { who }) end,
	places = function(who) return Phone.run("DELETE FROM phone_places WHERE owner=?", { who }) and forgetKept(who, "compass", "places") end,
	scores = function(who) return SWITCHES.scores(who, true) end,
	notices = function(who) return SWITCHES.notices(who, true) end,
	-- The first start isn't one of the settings: it doesn't come again.
	settings = function(who) return Phone.run("DELETE FROM phone_kept WHERE owner=? AND app<>'os'", { who }) and Phone.run("UPDATE phone_kept SET data='{\"setup\":true}' WHERE owner=? AND app='os'", { who }) end,
}

---------------------------------------------------------------------------
-- Finding people
---------------------------------------------------------------------------

-- The end of a share: a length, since the phone's clock is the city's.
local function untilOf(how: any): number?
	if how == "hour" then return os.time() + 3600 end
	if how == "four" then return os.time() + 4 * 3600 end
	return if how == "open" then 0 else nil
end
-- Where somebody is, from the server alone. Without a phone on them, or away, nobody knows.
local function whereIs(citizenid: string)
	local p = here(citizenid)
	if not p or not Phone.carried(p) then return { state = "off" } end
	local at = p.source and player(p.source)
	if not at or not at.pos then return { state = "off" } end
	if (at.zone or 0) ~= 0 then return { state = "inside" } end
	return { state = "live", x = math.round(at.pos.x), y = math.round(at.pos.y), z = math.round(at.pos.z) }
end
local function familyOf(citizenid: string)
	local row, ok = Phone.one("SELECT family,places,at FROM phone_family_members WHERE member=?", { citizenid })
	return row, ok
end
-- Waits. Who `me` may see now: both have said yes, and nobody of them has blocked the other.
local function visible(me: string)
	local rows = Phone.all("SELECT s.id,s.owner,s.until_at FROM phone_account_shares s WHERE s.peer=? AND s.state=1 AND (s.until_at=0 OR s.until_at>?) AND NOT EXISTS(SELECT 1 FROM phone_blocks b WHERE b.owner=s.owner AND b.peer=s.peer) ORDER BY s.at,s.id", { me, os.time() })
	if not rows then return nil end
	local list, seen = {}, {}
	for _, r in rows do
		seen[r.owner] = true
		table.insert(list, { who = r.owner, id = r.id, till = num(r.until_at) })
	end
	local mine = familyOf(me)
	if mine and num(mine.places) == 1 then
		for _, r in Phone.all("SELECT member FROM phone_family_members WHERE family=? AND places=1 AND member<>? ORDER BY at", { mine.family, me }) or {} do
			if not seen[r.member] then table.insert(list, { who = r.member, family = true, till = 0 }) end
		end
	end
	return list
end
local looked = {} -- citizenid -> {at, answer}: a look every five seconds, however often the page asks

local function tooMany(owner: string): boolean
	local row = Phone.one("SELECT COUNT(*) AS n FROM phone_account_shares WHERE owner=?", { owner })
	return not row or num(row.n) >= SHARES
end
local function both(a: string, b: string)
	looked[a], looked[b] = nil, nil
	changed(a)
	changed(b)
	Phone.push(a, "account", "people", true)
	Phone.push(b, "account", "people", true)
end

---------------------------------------------------------------------------
-- Family
---------------------------------------------------------------------------

local function membersOf(family: string)
	local list = {}
	for _, r in Phone.all("SELECT member,places FROM phone_family_members WHERE family=? ORDER BY at,member", { family }) or {} do table.insert(list, { who = r.member, places = num(r.places) == 1 }) end
	return list
end
-- Everybody in it hears that something is new.
local function family_news(family: string, but: string?)
	for _, m in membersOf(family) do
		looked[m.who] = nil
		Phone.push(m.who, "account", "family", true)
		if m.who ~= but then changed(m.who) end
	end
end
local function photosOf(family: string, by: string?)
	return if by then Phone.all("SELECT data FROM phone_family_items WHERE family=? AND kind='photo' AND by_who=?", { family, by }) else Phone.all("SELECT data FROM phone_family_items WHERE family=? AND kind='photo'", { family })
end
-- Waits. Somebody goes: their pictures go with them, and those of the others go from their phone.
local function leave(who: string, family: string)
	local all, own = photosOf(family) or {}, photosOf(family, who) or {}
	if not Phone.run("DELETE FROM phone_family_members WHERE member=? AND family=?", { who, family }) then return nil, "storage" end
	Phone.run("DELETE FROM phone_family_items WHERE family=? AND kind='photo' AND by_who=?", { family, who })
	for _, r in all do Phone.unsharePhoto(r.data, who) end
	local rest = membersOf(family)
	for _, m in rest do
		for _, r in own do Phone.unsharePhoto(r.data, m.who) end
	end
	if #rest == 0 then
		Phone.run("DELETE FROM phone_family_items WHERE family=?", { family })
		Phone.run("DELETE FROM phone_family_asks WHERE family=?", { family })
	end
	looked[who] = nil
	family_news(family)
	changed(who)
	Phone.push(who, "account", "family", true)
	return true
end
local function item(r)
	local ok, d = pcall(json.decode, r.data)
	return if ok and type(d) == "table" then d else nil
end
function Phone.familyDates(citizenid: string)
	local mine, list = familyOf(citizenid), {}
	if not mine then return list end
	for _, r in Phone.all("SELECT id,data FROM phone_family_items WHERE family=? AND kind='date' ORDER BY id LIMIT 60", { mine.family }) or {} do
		local d = item(r)
		if d then table.insert(list, { id = "family:" .. r.id, title = d.title, note = "", start = d.start, all = d.all == true, tint = 0, at = 0, family = true }) end
	end
	return list
end
-- Every deed of a member with the things of the family.
local function withFamily(fn)
	return function(p, d)
		local mine, ok = familyOf(p.citizenid)
		if not mine then return nil, if ok then "no_family" else "storage" end
		return fn(p, d, mine.family)
	end
end
-- The count is in the statement: two at once don't make one too many.
local function put(family: string, kind: string, who: string, data: string)
	local id = Phone.id()
	local n = Phone.run("INSERT INTO phone_family_items(id,family,kind,by_who,data,at) SELECT CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS BIGINT) WHERE (SELECT COUNT(*) FROM phone_family_items WHERE family=? AND kind=?)<?", { id, family, kind, who, data, os.time(), family, kind, ITEMS[kind] })
	if not n then return nil, "storage" end
	if n == 0 then return nil, "full" end
	family_news(family, who)
	return { id = id }
end

---------------------------------------------------------------------------
-- What a page may ask
---------------------------------------------------------------------------

-- Most of it needs an account.
local function withAccount(fn)
	return function(p, d)
		local a = account(p.citizenid)
		if not a then return nil, "none" end
		return fn(p, d, a)
	end
end
local function hueOf(v: any): number? return if v == nil then -1 else LM.sdk.int(v, 0, 359) end
local function bioOf(v: any): string? return if v == nil or v == "" then "" else Phone.clean(v, 80) end
local function nameOf(v: any): string?
	local name = Phone.clean(v, 32)
	-- The @ belongs to the handle.
	name = name and LM.lib.trim((name:gsub("@", "")))
	return if name and name ~= "" then name else nil
end

-- The card of leonidamp_id: that resource says whether they have it on them.
local waiting, serial = {}, 0
LM.lifecycle.listen("leonidamp:phone:answer", function(ticket, answer)
	local done = waiting[ticket]
	if not done then return end
	waiting[ticket] = nil
	done(type(answer) == "table" and answer.value ~= nil, type(answer) == "table" and answer.words or nil)
end)
local function showsCard(p)
	serial += 1
	local ticket = `account-{serial}-{math.random(1, 999999999)}`
	return LM.events.await(function(done)
		waiting[ticket] = done
		local ok, taken = pcall(call, "leonidamp_id", "phoneAsk", p.source, p.citizenid, "card", {}, ticket)
		if not ok or taken ~= true then
			waiting[ticket] = nil
			return done(false)
		end
		LM.lifecycle.after(8000, function()
			if waiting[ticket] then
				waiting[ticket] = nil
				done(false)
			end
		end)
		return
	end)
end

local ask = {}
-- Whether a handle can be had. Said while they type.
function ask.check(p, d)
	local handle, why = shape(d.handle)
	if not handle then return { free = false, reason = why } end
	local yes = free(p.citizenid, handle)
	if yes == nil then return nil, "storage" end
	return { free = yes, reason = if yes then nil else "taken", handle = handle }
end
function ask.suggest(p) return { list = suggest(p), name = p.fullname } end
ask.create = alone("own:", function(p, d)
	local who = p.citizenid
	if account(who) then return nil, "have" end
	local handle, why = shape(d.handle)
	if not handle then return nil, why end
	local name, bio, hue = nameOf(d.name), bioOf(d.bio), hueOf(d.hue)
	if not name then return nil, "name" end
	if not bio or not hue or d.photo ~= nil and not known_id(d.photo) then return nil, "invalid" end
	local ok
	ok, why = claim(who, handle)
	if not ok then return nil, why end
	local photo = if d.photo then Phone.sharePhoto(p, d.photo, "avatar") else ""
	if not photo or not Phone.run("INSERT INTO phone_accounts(owner,handle,name,photo,hue,bio,findable,shows,off_data,made_at) VALUES(?,?,?,?,?,?,1,1,'{}',?)", { who, handle, name, photo, hue, bio, os.time() }) then
		-- As if it had never been asked for.
		Phone.run("DELETE FROM phone_account_handles WHERE handle=? AND owner=?", { handle, who })
		return nil, if photo then "storage" else "photo"
	end
	accounts[who] = nil
	if not account(who) then return nil, "storage" end
	announce(who)
	if Phone.present(p) then syncDevices(p) end
	changed(who)
	return (view(who))
end)
-- Only what is sent changes. photo "": none.
ask.update = alone("own:", withAccount(function(p, d, a)
	local who = p.citizenid
	local name = if d.name == nil then a.name else nameOf(d.name)
	local bio = if d.bio == nil then a.bio else bioOf(d.bio)
	local hue = if d.hue == nil then a.hue or -1 else hueOf(d.hue)
	if not name then return nil, "name" end
	if not bio or not hue then return nil, "invalid" end
	for _, key in { "findable", "shows" } do
		if d[key] ~= nil and type(d[key]) ~= "boolean" then return nil, "invalid" end
	end
	local findable, shows = if d.findable == nil then a.findable else d.findable, if d.shows == nil then a.shows else d.shows
	local handle, before = a.handle, a.photo or ""
	if d.handle ~= nil then
		local wish, why = shape(d.handle)
		if not wish then return nil, why end
		handle = wish
	end
	local photo = before
	if d.photo == "" then photo = "" elseif d.photo ~= nil and d.photo ~= before then
		if not known_id(d.photo) then return nil, "invalid" end
		photo = Phone.sharePhoto(p, d.photo, "avatar")
		if not photo then return nil, "photo" end
	end
	if handle ~= a.handle then
		local ok, why = claim(who, handle)
		if not ok then return nil, why end
	end
	if not Phone.run("UPDATE phone_accounts SET handle=?,name=?,photo=?,hue=?,bio=?,findable=?,shows=? WHERE owner=?", { handle, name, photo, hue, bio, if findable then 1 else 0, if shows then 1 else 0, who }) then
		if handle ~= a.handle then Phone.run("DELETE FROM phone_account_handles WHERE handle=? AND owner=?", { handle, who }) end
		return nil, "storage"
	end
	if handle ~= a.handle then letGo(a.handle, who) end
	-- Chirps may show the same picture.
	if before ~= "" and before ~= photo and not Phone.one("SELECT 1 AS yes FROM phone_tweet_people WHERE who=? AND photo=?", { who, before }) then Phone.unsharePhoto(before, "avatar") end
	a.handle, a.name, a.photo, a.hue, a.bio, a.findable, a.shows = handle, name, if photo ~= "" then photo else nil, if hue >= 0 then hue else nil, bio, findable, shows
	handles[handle] = who
	announce(who)
	changed(who)
	return (view(who))
end))
-- The ID goes, and what hangs on it. Number, messages, photos and notes belong to the character and stay.
ask.delete = alone("own:", withAccount(function(p, d, a)
	local who = p.citizenid
	if d.handle ~= a.handle then return nil, "invalid" end
	local ok, why = guard(p, d.code)
	if not ok then return nil, why end
	local mine, sure = familyOf(who)
	if not sure then return nil, "storage" end
	if mine then leave(who, mine.family) end
	local seen = Phone.all("SELECT owner,peer FROM phone_account_shares WHERE owner=? OR peer=?", { who, who }) or {}
	if not Phone.run("DELETE FROM phone_accounts WHERE owner=?", { who }) then return nil, "storage" end
	letGo(a.handle, who)
	accounts[who] = false
	forget(who)
	Phone.run("DELETE FROM phone_account_shares WHERE owner=? OR peer=?", { who, who })
	Phone.run("DELETE FROM phone_account_devices WHERE owner=?", { who })
	Phone.run("DELETE FROM phone_family_asks WHERE member=? OR by_who=?", { who, who })
	if a.photo and not Phone.one("SELECT 1 AS yes FROM phone_tweet_people WHERE who=? AND photo=?", { who, a.photo }) then Phone.unsharePhoto(a.photo, "avatar") end
	if p.source then pocket[p.source] = nil end
	for _, r in seen do
		local other = if r.owner == who then r.peer else r.owner
		looked[other] = nil
		changed(other)
		Phone.push(other, "account", "people", true)
	end
	announce(who)
	changed(who)
	return true
end))
ask.me = withAccount(function(p) return { state = (view(p.citizenid)), handleFrom = handleFrom(p.citizenid) } end)
-- The card of somebody by their whole handle. Nothing that is only like it: nobody can read the city's list.
ask.find = withAccount(function(p, d)
	local id, why = target(p, d.to)
	if not id then return nil, why end
	local face = faces(p.citizenid, { id })[id]
	face.bio = accounts[id] and accounts[id].bio
	return face
end)

-- {right, left, until}. Whether the page opens is the page's own matter.
ask.unlock = alone("code:", function(p, d)
	local r, why = try(p, d.code)
	return r, why
end)
ask.setCode = alone("code:", withAccount(function(p, d)
	local who, code = p.citizenid, code_of(d.code)
	if not code then return nil, "code" end
	local ok, why = guard(p, d.old)
	if not ok then return nil, why end
	local c = { salt = random.token(8), rounds = ROUNDS, digits = #code, wrong = 0, wait = 0, reset = 0 }
	c.hash = digest(c.salt, code, c.rounds)
	if not Phone.run("INSERT INTO phone_account_codes(owner,salt,hash,rounds,digits,wrong,wait_until,reset_at) VALUES(?,?,?,?,?,0,0,0) ON CONFLICT(owner) DO UPDATE SET salt=excluded.salt,hash=excluded.hash,rounds=excluded.rounds,digits=excluded.digits,wrong=0,wait_until=0,reset_at=0", { who, c.salt, c.hash, c.rounds, c.digits }) then return nil, "storage" end
	codes[who] = if here(who) then c else nil
	changed(who)
	return { locked = c.digits }
end))
ask.dropCode = alone("code:", function(p, d)
	local ok, why = guard(p, d.old)
	if not ok then return nil, why end
	if not forget(p.citizenid) then return nil, "storage" end
	changed(p.citizenid)
	return true
end)
-- Forgotten. {way = "card"}: with the ID card on them, at once. {way = "wait"}: asked for now, done when they ask again a day later.
ask.reset = alone("code:", function(p, d)
	local who = p.citizenid
	local c, ok = lock(who)
	if not ok then return nil, "storage" end
	if not c then return { done = true } end
	if d.way == "card" then
		if not Phone.running("leonidamp_id") then return nil, "no_card" end
		local has, words = showsCard(p)
		if not has then return nil, "no_card", words end
	elseif d.way == "wait" then
		if c.reset == 0 then
			local now = os.time()
			if not Phone.run("UPDATE phone_account_codes SET reset_at=? WHERE owner=?", { now, who }) then return nil, "storage" end
			c.reset = now
			changed(who)
		end
		if c.reset + DAY > os.time() then return { at = c.reset + DAY } end
	else
		return nil, "invalid"
	end
	if not Phone.can(p) then return nil, "no_phone" end
	if not forget(who) then return nil, "storage" end
	changed(who)
	return { done = true }
end)

ask.cloud = withAccount(function(p, _, a)
	local kinds = counted(p.citizenid)
	if not kinds then return nil, "storage" end
	return { kinds = kinds, off = a.off, days = Config.days }
end)
ask.keep = alone("own:", withAccount(function(p, d, a)
	if type(d.key) ~= "string" or not SWITCHES[d.key] or type(d.on) ~= "boolean" then return nil, "invalid" end
	local off = table.clone(a.off)
	off[d.key] = if d.on then nil else true
	if not Phone.run("UPDATE phone_accounts SET off_data=? WHERE owner=?", { if next(off) == nil then "{}" else json.encode(off), p.citizenid }) then return nil, "storage" end
	a.off = off
	changed(p.citizenid)
	return true
end))
ask.clear = alone("own:", withAccount(function(p, d)
	if type(d.kinds) ~= "table" or #d.kinds == 0 or #d.kinds > 12 then return nil, "invalid" end
	for i = 1, #d.kinds do
		if type(d.kinds[i]) ~= "string" or not CLEAR[d.kinds[i]] then return nil, "invalid" end
	end
	local ok, why = guard(p, d.code)
	if not ok then return nil, why end
	for i = 1, #d.kinds do
		if not CLEAR[d.kinds[i]](p.citizenid) then return nil, "storage" end
	end
	LM.events.thread(Phone.refresh, p)
	return true
end))

ask.devices = withAccount(function(p)
	local rows = Phone.all("SELECT * FROM phone_account_devices WHERE owner=? ORDER BY here DESC,last_at DESC,item", { p.citizenid })
	if not rows then return nil, "storage" end
	local list, using = {}, Phone.carried(p)
	for _, r in rows do
		local on = num(r.here) == 1
		table.insert(list, { id = r.item, label = MODELS[r.item] or r.item, name = if r.name ~= "" then r.name else nil, first = num(r.first_at), last = num(r.last_at), here = on, using = r.item == using or nil, x = tonumber(r.x), y = tonumber(r.y), z = tonumber(r.z) })
	end
	return { list = list }
end)
ask.nameDevice = withAccount(function(p, d)
	local name = if d.name == "" then "" else Phone.clean(d.name, 24)
	if type(d.id) ~= "string" or not MODELS[d.id] or not name then return nil, "invalid" end
	local n = Phone.run("UPDATE phone_account_devices SET name=? WHERE owner=? AND item=?", { name, p.citizenid, d.id })
	if not n then return nil, "storage" end
	return n > 0, "not_found"
end)
-- One that is gone for good leaves the list.
ask.dropDevice = withAccount(function(p, d)
	if type(d.id) ~= "string" or not MODELS[d.id] then return nil, "invalid" end
	local n = Phone.run("DELETE FROM phone_account_devices WHERE owner=? AND item=? AND here=0", { p.citizenid, d.id })
	if not n then return nil, "storage" end
	return n > 0, "not_found"
end)

-- Everybody a place goes to or comes from, without the places.
ask.people = withAccount(function(p)
	local me, now = p.citizenid, os.time()
	local rows = Phone.all("SELECT * FROM phone_account_shares WHERE (owner=? OR peer=?) AND (state<>1 OR until_at=0 OR until_at>?) ORDER BY at DESC,id LIMIT 80", { me, me, now })
	if not rows then return nil, "storage" end
	local ids = {}
	for _, r in rows do table.insert(ids, if r.owner == me then r.peer else r.owner) end
	local face, out = faces(me, ids), { see = {}, seen = {}, asks = {}, sent = {} }
	for _, r in rows do
		local mine = r.owner == me
		local entry = table.clone(face[if mine then r.peer else r.owner])
		entry.id, entry.till, entry.how, entry.at = r.id, num(r.until_at), r.how, num(r.at)
		local state = num(r.state)
		-- wants: what they ask of `me`: to look at their place, or to show one's own.
		if state == 1 then table.insert(if mine then out.seen else out.see, entry) elseif state == 0 and mine or state == 2 and not mine then table.insert(out.sent, entry) else
			entry.wants = if state == 0 then "look" else "show"
			table.insert(out.asks, entry)
		end
	end
	return out
end)
-- {to, how = "hour" | "four" | "open"}: `to` may see me, once they agree. Somebody who asked for it has agreed.
ask.share = alone("share:", withAccount(function(p, d)
	local me, till = p.citizenid, untilOf(d.how)
	if not till then return nil, "invalid" end
	local peer, why = target(p, d.to)
	if not peer then return nil, why end
	if Phone.blocked(me, peer) then return nil, "blocked" end
	local row, ok = Phone.one("SELECT id,state FROM phone_account_shares WHERE owner=? AND peer=?", { me, peer })
	if not ok then return nil, "storage" end
	if not row and tooMany(me) then return nil, "full" end
	local state = if row and num(row.state) > 0 then 1 else 0
	if not Phone.run("INSERT INTO phone_account_shares(id,owner,peer,state,how,until_at,at) VALUES(?,?,?,?,?,?,?) ON CONFLICT(owner,peer) DO UPDATE SET state=excluded.state,how=excluded.how,until_at=excluded.until_at,at=excluded.at", { row and row.id or Phone.id(), me, peer, state, d.how, till, os.time() }) then return nil, "storage" end
	if not row or num(row.state) == 2 then tellOf(peer, me, if state == 1 then "shows" else "offer", { tab = "people" }) end
	both(me, peer)
	return { live = state == 1 }
end))
-- Please show me where you are.
ask.request = alone("share:", withAccount(function(p, d)
	local me = p.citizenid
	local peer, why = target(p, d.to)
	if not peer then return nil, why end
	if Phone.blocked(me, peer) then return nil, "blocked" end
	if tooMany(peer) then return nil, "full" end
	local n = Phone.run("INSERT INTO phone_account_shares(id,owner,peer,state,how,until_at,at) VALUES(?,?,?,2,'',0,?) ON CONFLICT(owner,peer) DO NOTHING", { Phone.id(), peer, me, os.time() })
	if not n then return nil, "storage" end
	if n == 0 then return nil, "already" end
	tellOf(peer, me, "asks", { tab = "people" })
	both(me, peer)
	return true
end))
-- The answer to an offer, or to somebody who asks for my place: {id, yes, how}.
ask.answer = alone("share:", withAccount(function(p, d)
	local me = p.citizenid
	if not known_id(d.id) or type(d.yes) ~= "boolean" then return nil, "invalid" end
	local row, ok = Phone.one("SELECT * FROM phone_account_shares WHERE id=? AND (state=0 AND peer=? OR state=2 AND owner=?)", { d.id, me, me })
	if not row then return nil, if ok then "gone" else "storage" end
	local offered = num(row.state) == 0
	local other = if offered then row.owner else row.peer
	if not d.yes then
		if not Phone.run("DELETE FROM phone_account_shares WHERE id=?", { d.id }) then return nil, "storage" end
	else
		local how = if offered then row.how else d.how
		local till = untilOf(how)
		if not till then return nil, "invalid" end
		-- Only while it is still the same question.
		local n = Phone.run("UPDATE phone_account_shares SET state=1,how=?,until_at=?,at=? WHERE id=? AND state=?", { how, till, os.time(), d.id, num(row.state) })
		if not n then return nil, "storage" end
		if n == 0 then return nil, "gone" end
		tellOf(other, me, if offered then "looks" else "shows", { tab = "people" })
	end
	both(me, other)
	return true
end))
-- Either of the two ends it, at any time.
ask.stop = withAccount(function(p, d)
	local me = p.citizenid
	if d.all == true then
		local rows = Phone.all("SELECT peer FROM phone_account_shares WHERE owner=?", { me })
		if not rows or not Phone.run("DELETE FROM phone_account_shares WHERE owner=? AND state<>2", { me }) then return nil, "storage" end
		if not Phone.run("UPDATE phone_family_members SET places=0 WHERE member=?", { me }) then return nil, "storage" end
		for _, r in rows do both(me, r.peer) end
		local mine = familyOf(me)
		if mine then family_news(mine.family) end
		changed(me)
		return true
	end
	if not known_id(d.id) then return nil, "invalid" end
	local row, ok = Phone.one("SELECT owner,peer FROM phone_account_shares WHERE id=? AND (owner=? OR peer=?)", { d.id, me, me })
	if not row then return nil, if ok then "gone" else "storage" end
	if not Phone.run("DELETE FROM phone_account_shares WHERE id=?", { d.id }) then return nil, "storage" end
	both(me, if row.owner == me then row.peer else row.owner)
	return true
end)
-- Where they are. Asked again and again while somebody looks; the answer is a new one every five seconds.
ask.where = withAccount(function(p)
	local me = p.citizenid
	local last = looked[me]
	if last and now() - last.at < 5 then return last.answer end
	local list = visible(me)
	if not list then return nil, "storage" end
	local ids = {}
	for _, v in list do table.insert(ids, v.who) end
	local face, out = faces(me, ids), {}
	for _, v in list do
		local entry, at = table.clone(face[v.who]), whereIs(v.who)
		entry.id, entry.till, entry.family = v.id, v.till, v.family
		entry.state, entry.x, entry.y, entry.z = at.state, at.x, at.y, at.z
		table.insert(out, entry)
	end
	local mine = whereIs(me)
	local answer = { list = out, at = os.time(), here = if mine.x then { x = mine.x, y = mine.y, z = mine.z } else nil }
	if Phone.present(p) then looked[me] = { at = now(), answer = answer } end
	return answer
end)

-- Members and invitations; what they share comes with `shared`.
ask.family = withAccount(function(p)
	local me = p.citizenid
	local mine, ok = familyOf(me)
	local asks = ok and Phone.all("SELECT family,by_who,at FROM phone_family_asks WHERE member=? ORDER BY at DESC LIMIT 10", { me })
	if not asks then return nil, "storage" end
	local ids, members, invited = {}, {}, {}
	for _, r in asks do table.insert(ids, r.by_who) end
	if mine then
		members = membersOf(mine.family)
		invited = Phone.all("SELECT member FROM phone_family_asks WHERE family=? ORDER BY at", { mine.family }) or {}
		for _, m in members do table.insert(ids, m.who) end
		for _, r in invited do table.insert(ids, r.member) end
	end
	local face, out = faces(me, ids), { members = {}, invited = {}, asks = {}, most = FAMILY, places = mine ~= nil and num(mine.places) == 1, first = members[1] ~= nil and members[1].who == me }
	for i, m in members do
		local entry = table.clone(face[m.who])
		entry.me, entry.places, entry.first = m.who == me or nil, m.places, i == 1 or nil
		table.insert(out.members, entry)
	end
	for _, r in invited do table.insert(out.invited, face[r.member]) end
	for _, r in asks do
		local entry = table.clone(face[r.by_who])
		entry.id = r.family
		table.insert(out.asks, entry)
	end
	return out
end)
ask.invite = alone("family:", withAccount(function(p, d)
	local me = p.citizenid
	local peer, why = target(p, d.to)
	if not peer then return nil, why end
	if Phone.blocked(me, peer) then return nil, "blocked" end
	local theirs, ok = familyOf(peer)
	if not ok then return nil, "storage" end
	local mine = familyOf(me)
	if theirs then return nil, if mine and mine.family == theirs.family then "already" else "has_family" end
	local family = mine and mine.family
	if not family then
		family = Phone.id()
		if Phone.run("INSERT INTO phone_family_members(member,family,places,at) VALUES(?,?,0,?) ON CONFLICT(member) DO NOTHING", { me, family, os.time() }) ~= 1 then return nil, "storage" end
	end
	local n = Phone.run("INSERT INTO phone_family_asks(family,member,by_who,at) SELECT CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS TEXT),CAST(? AS BIGINT) WHERE (SELECT COUNT(*) FROM phone_family_members WHERE family=?)+(SELECT COUNT(*) FROM phone_family_asks WHERE family=?)<? ON CONFLICT(family,member) DO NOTHING", { family, peer, me, os.time(), family, family, FAMILY })
	if not n then return nil, "storage" end
	if n == 0 then return nil, if Phone.one("SELECT 1 AS yes FROM phone_family_asks WHERE family=? AND member=?", { family, peer }) then "already" else "family_full" end
	tellOf(peer, me, "family", { tab = "family" })
	changed(peer)
	Phone.push(peer, "account", "family", true)
	family_news(family)
	return true
end))
-- Their yes or no.
ask.join = alone("family:", withAccount(function(p, d)
	local me = p.citizenid
	if not known_id(d.id) or type(d.yes) ~= "boolean" then return nil, "invalid" end
	local row, ok = Phone.one("SELECT by_who FROM phone_family_asks WHERE family=? AND member=?", { d.id, me })
	if not row then return nil, if ok then "gone" else "storage" end
	if d.yes then
		if familyOf(me) then return nil, "in_family" end
		-- The last one of a family may have gone meanwhile.
		local n = Phone.run("INSERT INTO phone_family_members(member,family,places,at) SELECT CAST(? AS TEXT),CAST(? AS TEXT),0,CAST(? AS BIGINT) WHERE (SELECT COUNT(*) FROM phone_family_members WHERE family=?) BETWEEN 1 AND ? ON CONFLICT(member) DO NOTHING", { me, d.id, os.time(), d.id, FAMILY - 1 })
		if not n then return nil, "storage" end
		if n == 0 then return nil, "family_full" end
	end
	Phone.run("DELETE FROM phone_family_asks WHERE family=? AND member=?", { d.id, me })
	if d.yes then
		for _, m in membersOf(d.id) do
			if m.who ~= me then tellOf(m.who, me, "joined", { tab = "family" }) end
		end
	end
	family_news(d.id)
	changed(me)
	return true
end))
-- Without a name: I go. With one: who founded the family (or has been in it longest) lets somebody go, or takes an invitation back.
ask.leave = alone("family:", withAccount(function(p, d)
	local me = p.citizenid
	local mine, ok = familyOf(me)
	if not mine then return nil, if ok then "no_family" else "storage" end
	if d.handle == nil then return leave(me, mine.family) end
	local who = Phone.byHandle(d.handle, true)
	if not who or who == me then return nil, "nobody" end
	local first = membersOf(mine.family)[1]
	if not first or first.who ~= me then return nil, "not_allowed" end
	local n = Phone.run("DELETE FROM phone_family_asks WHERE family=? AND member=?", { mine.family, who })
	if n and n > 0 then
		changed(who)
		family_news(mine.family)
		return true
	end
	local theirs = familyOf(who)
	if not theirs or theirs.family ~= mine.family then return nil, "nobody" end
	return leave(who, mine.family)
end))
-- Those who have it on see each other.
ask.places = withAccount(withFamily(function(p, d, family)
	if type(d.on) ~= "boolean" then return nil, "invalid" end
	if not Phone.run("UPDATE phone_family_members SET places=? WHERE member=?", { if d.on then 1 else 0, p.citizenid }) then return nil, "storage" end
	family_news(family)
	return true
end))
ask.shared = withAccount(withFamily(function(p, _, family)
	local me = p.citizenid
	-- Pictures from before somebody came are for them, too.
	Phone.run("INSERT INTO phone_shared(photo,who,at) SELECT data,CAST(? AS TEXT),CAST(? AS BIGINT) FROM phone_family_items WHERE family=? AND kind='photo' AND by_who<>? ON CONFLICT(photo,who) DO UPDATE SET at=excluded.at", { me, EVER, family, me })
	local rows = Phone.all("SELECT id,kind,by_who,data,at FROM phone_family_items WHERE family=? ORDER BY at DESC,id DESC LIMIT 200", { family })
	if not rows then return nil, "storage" end
	local ids, seen = {}, {}
	for _, r in rows do
		if not seen[r.by_who] then
			seen[r.by_who] = true
			table.insert(ids, r.by_who)
		end
	end
	local face, out = faces(me, ids), { photos = {}, dates = {}, list = {} }
	for _, r in rows do
		local by, mine = face[r.by_who].name, r.by_who == me or nil
		if r.kind == "photo" then table.insert(out.photos, { id = r.id, photo = r.data, by = by, mine = mine, at = num(r.at) }) else
			local d = item(r)
			if d and r.kind == "date" then table.insert(out.dates, { id = r.id, title = d.title, start = d.start, all = d.all == true, by = by }) elseif d then table.insert(out.list, { id = r.id, text = d.text, done = d.done == true, by = by }) end
		end
	end
	table.sort(out.dates, function(a, b) return if a.start ~= b.start then a.start < b.start else a.id < b.id end)
	return out
end))
-- {kind = "photo", photo} | {kind = "date", title, start, all} | {kind = "todo", text}
ask.put = alone("put:", withAccount(withFamily(function(p, d, family)
	local me = p.citizenid
	if d.kind == "photo" then
		if not known_id(d.photo) then return nil, "invalid" end
		if Phone.one("SELECT 1 AS yes FROM phone_family_items WHERE family=? AND kind='photo' AND data=?", { family, d.photo }) then return nil, "already" end
		local to = {}
		for _, m in membersOf(family) do if m.who ~= me then table.insert(to, m.who) end end
		if #to == 0 then table.insert(to, me) end
		-- This is where it is looked whether it is theirs.
		if not Phone.sharePhoto(p, d.photo, to) then return nil, "photo" end
		return put(family, "photo", me, d.photo)
	elseif d.kind == "date" then
		local title, start = Phone.clean(d.title, 60), if type(d.start) == "number" then LM.sdk.int(d.start, os.time() - WEEK, os.time() + 2 * 366 * DAY) else nil
		if not title then return nil, "title" end
		if not start then return nil, "invalid" end
		return put(family, "date", me, json.encode({ title = title, start = start, all = d.all == true }))
	elseif d.kind == "todo" then
		local text = Phone.clean(d.text, 80)
		if not text then return nil, "title" end
		return put(family, "todo", me, json.encode({ text = text, done = false }))
	end
	return nil, "invalid"
end)))
ask.tick = withAccount(withFamily(function(p, d, family)
	if not known_id(d.id) or type(d.done) ~= "boolean" then return nil, "invalid" end
	local row, ok = Phone.one("SELECT data FROM phone_family_items WHERE id=? AND family=? AND kind='todo'", { d.id, family })
	if not row then return nil, if ok then "gone" else "storage" end
	local v = item(row) or { text = "?" }
	v.done = d.done
	if not Phone.run("UPDATE phone_family_items SET data=? WHERE id=? AND family=?", { json.encode(v), d.id, family }) then return nil, "storage" end
	family_news(family, p.citizenid)
	return true
end))
-- A picture only by who put it there or the first of the family; the rest by everybody.
ask.drop = withAccount(withFamily(function(p, d, family)
	if not known_id(d.id) then return nil, "invalid" end
	local row, ok = Phone.one("SELECT kind,by_who,data FROM phone_family_items WHERE id=? AND family=?", { d.id, family })
	if not row then return nil, if ok then "gone" else "storage" end
	local all = membersOf(family)
	if row.kind == "photo" and row.by_who ~= p.citizenid and all[1].who ~= p.citizenid then return nil, "not_allowed" end
	if not Phone.run("DELETE FROM phone_family_items WHERE id=?", { d.id }) then return nil, "storage" end
	if row.kind == "photo" then
		for _, m in all do if m.who ~= row.by_who then Phone.unsharePhoto(row.data, m.who) end end
	end
	family_news(family, p.citizenid)
	return true
end))

Phone.app("account", {
	ask = ask,
	limit = { check = 0.2, find = 0.7, create = 1, update = 0.4, unlock = 0.3, setCode = 0.5, reset = 1, cloud = 1, clear = 1, share = 0.7, request = 1.5, invite = 1, where = 0.3, put = 0.3 },
	-- Sent when the phone comes out: the moment it was last used.
	state = function(p)
		local state, n = view(p.citizenid)
		if state and p.source and (not used[p.source] or now() - used[p.source] > 60) then
			used[p.source] = now()
			LM.events.thread(syncDevices, p)
		end
		return state, n
	end,
})

---------------------------------------------------------------------------
-- Coming, going, and the hour
---------------------------------------------------------------------------

LM.events.on("playerLoaded", function(p)
	while not Phone.ready do
		LM.events.wait(500)
		if not Phone.present(p) then return end
	end
	if not account(p.citizenid) or not Phone.present(p) then return end
	lock(p.citizenid)
	sweep(p.citizenid, false)
	if Phone.present(p) then syncDevices(p) end
end)
LM.events.on("playerUnloaded", function(p, _, source)
	local id, who = source or p.source, p.citizenid
	local has, at = id and pocket[id], id and spot[id]
	codes[who], looked[who] = nil, nil
	if id then
		local last = player(id)
		if last and last.pos and (last.zone or 0) == 0 then at = last.pos end
		pocket[id], spot[id], used[id] = nil, nil, nil
	end
	if not Phone.ready or not account(who) then return end
	if has then noteDevices(who, has, {}, at) end
	-- They may be back already: then it is their evening that goes on.
	if not here(who) then sweep(who, true) end
end)
Phone.hourly(function()
	for mark, at in toldAt do
		if now() - at > 60 then toldAt[mark] = nil end
	end
	local now = os.time()
	Phone.run("DELETE FROM phone_account_shares WHERE state=1 AND until_at>0 AND until_at<=? OR state<>1 AND at<?", { now, now - WEEK })
	Phone.run("DELETE FROM phone_family_asks WHERE at<?", { now - WEEK })
	Phone.run("DELETE FROM phone_account_handles WHERE left_at>0 AND left_at<=?", { now - WEEK })
end)

provide("account", function(citizenid) return type(citizenid) == "string" and public(citizenid) or nil end)
provide("byHandle", function(handle)
	local name = shape(handle)
	return name and handles[name] or nil
end)
