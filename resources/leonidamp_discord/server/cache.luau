D.cache = {}
D.changes = {}
local C = D.cache

function C.clear()
	C.accounts, C.players, C.unavailable, C.streams, C.revisions = {}, {}, {}, {}, {}
	C.count, C.lookups, C.credit, C.last, C.cursor = 0, 0, 0, os.clock(), nil
end
C.clear()

-- A stream is shared by all snapshots confirmed in one uninterrupted guild session.
-- New sessions cannot renew an old snapshot until a member event or a REST reconciliation.
function C.confirm()
	for id, stream in C.streams do
		if not C.unavailable[id] then stream.at, stream.unix = os.clock(), os.time() end
	end
end

local function fresh(row)
	local at = if row.stream then math.max(row.at, row.stream.at) else row.at
	return row.valid and os.clock() - at < 300
end

function C.blocked(id)
	return D.gateway.live and C.unavailable[id]
end

function C.current(account, id)
	local row = account.map[id]
	return row and fresh(row)
end

local function view(row)
	local at, checked = row.at, row.checked
	if row.stream and row.stream.at > at then at, checked = row.stream.at, row.stream.unix end
	local valid = fresh(row)
	return { member = valid and row.member, fresh = valid, checked = checked,
		roles = if valid then table.clone(row.roles) else {} }
end

function C.snapshot(account)
	local result = {}
	if account then
		for id, row in account.map do result[id] = view(row) end
	end
	return result
end

local function publish(account, id, first)
	local row = account.map[id]
	local old, now = row.published, view(row)
	if old and old.member == now.member and old.fresh == now.fresh and old.roles == row.roles then return end
	local added, removed = {}, {}
	if old and old.fresh then
		for role in old.roles do
			if not now.roles[role] then table.insert(removed, role) end
		end
	end
	for role in now.roles do
		if not old or not old.fresh or not old.roles[role] then table.insert(added, role) end
	end
	row.published = { member = now.member, fresh = now.fresh, roles = row.roles }
	if old and old.member == now.member and old.fresh == now.fresh and #added + #removed == 0 then return end
	for player in account.players do
		for _, fn in D.changes do fn(player, id, added, removed, now.member, first) end
	end
end

function C.sweep(account)
	for id, row in account.map do
		if row.published and row.published.fresh ~= fresh(row) then publish(account, id, false) end
	end
end

function C.denyGuild(id)
	if not D.settings.byId[id] then return end
	C.revisions[id] = (C.revisions[id] or 0) + 1
	for _, account in C.accounts do
		local row = account.map[id]
		if row and row.valid then
			row.valid = false
			publish(account, id, false)
		end
	end
end

function C.expireAll()
	for _, account in C.accounts do
		for id, row in account.map do
			row.valid = false
			publish(account, id, false)
		end
	end
end

function C.put(account, id, data, denied)
	if C.blocked(id) then return false end
	local roles, member = {}, data ~= nil
	if data then
		if type(data.user) ~= "table" or data.user.id ~= account.id or not D.array(data.roles, 512)
			or (data.pending ~= nil and type(data.pending) ~= "boolean")
			or (data.user.bot ~= nil and type(data.user.bot) ~= "boolean") then return false end
		member = not data.pending and not data.user.bot
		if member then
			for _, role in data.roles do
				if not D.snowflake(role) then return false end
				roles[role] = true
			end
		end
	end
	local old = account.map[id]
	account.map[id] = { at = os.clock(), checked = os.time(), valid = not denied, member = member, roles = roles,
		stream = if D.gateway.socket and D.gateway.session then C.streams[id] else nil, published = old and old.published }
	publish(account, id, old == nil)
	return true
end

function C.guild(id, unavailable, departed)
	C.unavailable[id] = unavailable or nil
	C.streams[id] = if unavailable then nil else { at = os.clock(), unix = os.time(), departed = departed }
	for _, account in C.accounts do
		local row = account.map[id]
		if departed then
			C.put(account, id, nil)
		elseif unavailable and row then
			row.valid = false
			publish(account, id, false)
		end
	end
	D.guildStatus(id, if unavailable then "outage" elseif departed then "no_access" else nil)
end

function C.deleteRole(id, role)
	C.revisions[id] = (C.revisions[id] or 0) + 1
	for _, account in C.accounts do
		local row = account.map[id]
		if row and row.roles[role] then
			-- A role deletion confirms only this removal, never renew the remaining privileges.
			local updated = table.clone(row)
			updated.roles = table.clone(row.roles)
			updated.roles[role] = nil
			account.map[id] = updated
			publish(account, id, false)
		end
	end
end
