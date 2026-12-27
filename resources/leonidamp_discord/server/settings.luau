D = D or {}

function D.snowflake(id)
	return type(id) == "string" and #id >= 17 and #id <= 20 and id:match("^[1-9]%d*$") ~= nil
		and (#id < 20 or id <= "18446744073709551615")
end

function D.array(list, limit)
	if type(list) ~= "table" or #list > limit then return false end
	local n = 0
	for k in list do
		if type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > #list then return false end
		n += 1
	end
	return n == #list
end

local topKeys = {
	enabled=true, app=true, bot_token_env=true, issuer=true, identity_refresh=true,
	refresh_interval=true, require_account=true, require_membership=true,
	guilds=true, whitelist=true, staff=true, permissions=true,
}
local guildKeys = { id=true, name=true, required=true }
local whitelistKeys = { enabled=true, maintenance=true, mode=true, message=true, roles=true, denied=true }

-- Recognize a misplaced gate or a one-letter typo, including transposed letters.
-- Never apply a guess as policy. The operator must fix it first.
local function near(a, b)
	if a == b then return true end
	if math.abs(#a - #b) > 1 then return false end
	if #a < #b then a,b = b,a end
	local i = 1
	while i <= #b and a:byte(i) == b:byte(i) do i += 1 end
	if #a > #b then return a:sub(i+1) == b:sub(i) end
	return a:sub(i+1) == b:sub(i+1) or (a:byte(i) == b:byte(i+1)
		and a:byte(i+1) == b:byte(i) and a:sub(i+2) == b:sub(i+2))
end

local function gateName(key, inWhitelist)
	if type(key) ~= "string" then return false end
	local name = key:lower():gsub("[_%-%. ]", "")
	if name:match("^require") then return true end
	for _, word in {"required","requireaccount","requiremembership","whitelist","maintenance","roles","denied"} do
		if near(name, word) then return true end
	end
	return inWhitelist and (near(name,"enabled") or near(name,"mode") or near(name,"message"))
end

-- Inspect unexpected tables too, including named TOML tables where an array
-- of guilds was expected. A deeply nested unknown shape cannot bypass a gate.
local function containsGate(value, inWhitelist, depth)
	if type(value) ~= "table" then return false end
	if depth > 32 then return true end
	for key, item in value do
		if item ~= false and gateName(key, inWhitelist) then return true end
		if containsGate(item, inWhitelist, depth + 1) then return true end
	end
	return false
end

local function normalize(raw)
	local s = { enabled = raw.enabled == true, errors = {}, invalid = false, guilds = {}, byId = {},
		staff = {}, permissions = {}, whitelist = {}, refresh_interval = 300 }
	local function bad(field, gate)
		if gate then s.invalid = true end
		if s.enabled and #s.errors < 16 and not table.find(s.errors, field) then
			table.insert(s.errors, field)
			print("Invalid discord." .. field)
		end
	end
	local function label(key)
		return (tostring(key):sub(1, 80):gsub("[^%w_%.%-]", "_"))
	end
	local function inspect(row, keys, prefix)
		local inWhitelist = keys == whitelistKeys
		for key, value in row do
			if not keys[key] then
				-- Log field names only. Keep control characters out of the console.
				local gate = value ~= false and gateName(key, inWhitelist)
				if inWhitelist and row.enabled == false and type(key) == "string"
					and (near(key,"roles") or near(key,"denied") or near(key,"mode") or near(key,"message")) then
					gate = false
				end
				bad(prefix .. label(key), gate or containsGate(value, inWhitelist, 1))
			end
		end
	end
	if s.enabled then inspect(raw, topKeys, "") end
	local function flag(row, key, path)
		if row[key] ~= nil and type(row[key]) ~= "boolean" then bad(path or key, true) end
		return row[key] == true
	end
	s.require_account = flag(raw, "require_account")
	s.require_membership = flag(raw, "require_membership")
	local seconds = raw.refresh_interval
	if seconds ~= nil then
		if type(seconds) == "number" and seconds % 1 == 0 and seconds >= 30 and seconds <= 3600 then
			s.refresh_interval = seconds
		else
			bad("refresh_interval", containsGate(seconds, false, 1))
		end
	end
	local guildGate = s.require_membership or (type(raw.whitelist) == "table"
		and (raw.whitelist.enabled == true or raw.whitelist.maintenance == true))
	if raw.guilds ~= nil and not D.array(raw.guilds, 64) then
		bad("guilds", guildGate or containsGate(raw.guilds, false, 1))
		if type(raw.guilds) == "table" then
			for key in raw.guilds do
				if type(key) == "string" then bad("guilds." .. label(key)) end
			end
		end
	else
		for _, g in raw.guilds or {} do
			if type(g) ~= "table" or not D.snowflake(g.id) or s.byId[g.id] then
				bad("guilds", guildGate or containsGate(g, false, 1))
				continue
			end
			inspect(g, guildKeys, "guilds.")
			local name = if g.name == nil then g.id else g.name
			if type(name) ~= "string" or #name > 400 then
				bad("guilds.name", containsGate(name, false, 1))
				name = g.id
			end
			local guild = { id = g.id, name = name, required = flag(g, "required", "guilds.required") }
			table.insert(s.guilds, guild)
			s.byId[g.id] = guild
		end
	end
	if guildGate and #s.guilds == 0 then bad("guilds", true) end

	local function roles(list)
		if not D.array(list, 1024) then return nil end
		local result = {}
		for _, entry in list do
			if type(entry) ~= "string" or #entry > 41 then return nil end
			local guild, role = entry:match("^(%d+):(%d+)$")
			if (guild and not s.byId[guild]) or not D.snowflake(role or entry) then return nil end
			table.insert(result, entry)
		end
		return result
	end
	for _, field in { "staff", "permissions" } do
		local map = raw[field]
		if map == nil then continue end
		if type(map) ~= "table" then bad(field) continue end
		-- Names of permissions are arbitrary. Only inspect malformed bindings.
		for key, list in map do
			if not D.array(list, 1024) and ((list ~= false and gateName(key, false)) or containsGate(list, false, 1)) then
				bad(field .. "." .. label(key), true)
			end
		end
		local count = 0
		for key, list in map do
			count += 1
			local valid = if field == "staff" then key == "helper" or key == "mod" or key == "admin"
				else type(key) == "string" and #key <= 64 and key:match("^[%w_%-%.]+%*?$")
			-- A forbidden rank (including owner) invalidates the staff schema.
			-- A malformed role list invalidates only the rank that uses it.
			if (field == "staff" and not valid) or count > 1024 then
				s[field] = {}
				bad(field)
				break
			end
			local ids = valid and roles(list)
			if not ids then
				bad(if field == "staff" then "staff." .. key else field)
				continue
			end
			s[field][key] = ids
		end
	end

	local w, out = raw.whitelist, s.whitelist
	if w == false then w = nil end
	if w ~= nil and (type(w) ~= "table" or w[1] ~= nil) then
		bad("whitelist", true)
		w = nil
	end
	w = w or {}
	inspect(w, whitelistKeys, "whitelist.")
	out.enabled = flag(w, "enabled", "whitelist.enabled")
	out.maintenance = flag(w, "maintenance", "whitelist.maintenance")
	out.mode = if w.mode == "all" then "all" else "any"
	if w.mode ~= nil and w.mode ~= out.mode then bad("whitelist.mode", out.enabled or containsGate(w.mode, true, 1)) end
	local length = if type(w.message) == "string" then utf8.len(w.message) else nil
	out.message = if length and length <= 200 then w.message else ""
	if w.message ~= nil and w.message ~= out.message then bad("whitelist.message", out.enabled or out.maintenance or containsGate(w.message, true, 1)) end
	for _, field in { "roles", "denied" } do
		local ids = if w[field] == nil then {} else roles(w[field])
		if not ids then bad("whitelist." .. field, out.enabled or containsGate(w[field], true, 1)) end
		out[field] = ids or {}
	end
	if out.enabled and #out.roles == 0 and #out.denied == 0 then
		bad("whitelist.roles", true)
	end
	return s
end

function D.reload()
	local previous = D.settings
	D.settings = normalize(discord and discord.settings() or {})
	if D.on_reload then
		D.on_reload(previous)
	elseif D.resetBot then
		-- No running integration owns this transport yet.
		D.resetBot()
	end
	return D.settings
end

D.reload()
on("discord_settings_changed", D.reload)
