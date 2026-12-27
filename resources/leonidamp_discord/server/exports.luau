local api = {}
D.api = api

function api.GetDiscordIdentifier(id)
	local value = D.identifier(id)
	return value
end
function api.IsDiscordLinked(id)
	return api.GetDiscordIdentifier(id) ~= nil
end
function api.GetDiscordRoles(id, guild)
	local roles = {}
	for role in D.current(id, guild).roles do
		if not role:find(":", 1, true) then table.insert(roles, role) end
	end
	table.sort(roles)
	return roles
end
function api.IsDiscordMember(id, guild)
	return D.current(id, guild).member
end
function api.HasDiscordRole(id, role, guild)
	return D.snowflake(role) and D.current(id, guild).roles[role] == true
end
local function match(id, roles, guild, all)
	if not D.array(roles, 1024) then return false end
	for _, role in roles do if not D.snowflake(role) then return false end end
	return D.matches(D.current(id, guild), roles, all)
end
function api.HasAnyDiscordRole(id, roles, guild) return match(id, roles, guild, false) end
function api.HasAllDiscordRoles(id, roles, guild) return match(id, roles, guild, true) end
function api.RefreshDiscordRoles(id)
	local who, why, playerId = D.identifier(id)
	if not who then return false, why end
	if not D.sessions[playerId] or D.sessions[playerId].discord ~= who then return false, "pending" end
	return D.roles.refresh(playerId)
end
function api.GetDiscordPermissions(id)
	return D.sorted(D.permissions(D.current(id)))
end
function api.HasDiscordPermission(id, name)
	if type(name) ~= "string" or #name > 64 or not name:match("^[%w_%-%.]+%*?$") then return false end
	local granted = D.permissions(D.current(id))
	local known = D.settings.permissions[name] ~= nil
	if granted[name] then return true end
	for pos in name:gmatch("()%.") do
		local wildcard = name:sub(1, pos) .. "*"
		if pos < #name and granted[wildcard] then return true end
		if pos < #name and D.settings.permissions[wildcard] then known = true end
	end
	if not known then return false, "unknown_permission" end
	return false
end
function api.GetDiscordSyncStatus(id)
	local index = D.current(id)
	index.group = D.group(index)
	index.roles = nil
	return index
end

for name, fn in api do
	provide(name, function(...)
		local ok, value, why = pcall(fn, ...)
		if ok then
			if why ~= nil then return value, why end
			return value
		end
		if name == "GetDiscordIdentifier" then return nil end
		if name == "GetDiscordSyncStatus" then
			return { linked = false, status = "unavailable", member = false, fresh = false, checked = 0 }
		end
		if name:sub(1, 3) == "Get" then return {} end
		return false, "unavailable"
	end)
end
