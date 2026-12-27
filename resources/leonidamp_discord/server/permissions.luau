-- Use the same evaluator for online players, admission and the panel preview.
function D.loadGroups()
	local levels, locale = call("leonidamp_core", "lmstaff", 0, "discordGroups")
	D.levels = levels or {}
	D.locale = if levels then locale else "en"
end

function D.sorted(set)
	local result = {}
	for key in set do table.insert(result, key) end
	table.sort(result)
	return result
end

function D.index(map, only)
	local index = { roles = {}, member = false, fresh = false, checked = 0 }
	for guild, row in map do
		if not D.settings.byId[guild] or (only ~= nil and only ~= guild) or not row.fresh then continue end
		index.fresh = true
		index.checked = math.max(index.checked, row.checked or 0)
		if not row.member then continue end
		index.member = true
		for role, has in row.roles do
			if has then
				index.roles[role] = true
				index.roles[guild .. ":" .. role] = true
			end
		end
	end
	return index
end

function D.matches(index, list, all)
	if #list == 0 then return false end
	for _, key in list do
		if index.roles[key] then
			if not all then return true end
		elseif all then return false end
	end
	return all == true
end

function D.group(index)
	local group, best = nil, 0
	for name, roles in D.settings.staff do
		local level = D.levels[name]
		if level and level > best and name ~= "owner" and D.matches(index, roles) then
			group, best = name, level
		end
	end
	return group
end

function D.permissions(index)
	local permissions = {}
	for name, roles in D.settings.permissions do
		if #name <= 64 and D.matches(index, roles) then permissions[name] = true end
	end
	return permissions
end

-- FiveM GetPlayers returns decimal text. Reject alternate number syntax
-- before conversion and use the same numeric key for the host and our cache.
function D.identifier(id)
	if type(id) == "string" and #id <= 10 and id:match("^%d+$") then id = tonumber(id) end
	if not D.settings.enabled or type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > 4294967295 then return nil, "off" end
	local who = identity.get(id)
	if not who then return nil, "offline" end
	if who.status ~= "linked" or not D.snowflake(who.discord) then return nil, who.status end
	return who.discord, "linked", id
end

function D.current(id, guild)
	local discordId, status, playerId = D.identifier(id)
	local s = discordId and D.sessions[playerId]
	local index = D.index(if s and s.discord == discordId then D.roles.of(playerId) else {}, guild)
	index.linked, index.status = discordId ~= nil, status
	return index
end

local function difference(a, b)
	local diff = {}
	for key in a do if not b[key] then diff[key] = true end end
	return D.sorted(diff)
end

function D.apply(id, s, index)
	local group = D.group(index)
	if group or s.group then call("leonidamp_core", "lm_temp_group", id, group) end
	if group ~= s.group then
		s.group = group
		D.audit(s, "group")
	end
	local permissions = D.permissions(index)
	local added, removed = difference(permissions, s.permissions), difference(s.permissions, permissions)
	s.permissions = permissions
	if #added + #removed > 0 then
		D.audit(s, "permissions")
		D.event("permissionsChanged", id, added, removed)
	end
end
