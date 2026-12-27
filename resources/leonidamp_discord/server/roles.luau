D.roles = {}
local R, C = D.roles, D.cache

function R.on_change(fn) table.insert(D.changes, fn) end
function R.on_fail(fn) table.insert(D.failures, fn) end
function R.of(id) return C.snapshot(C.players[id]) end

local function acquire(id)
	if not D.snowflake(id) or not D.requests.enabled then return nil end
	local account = C.accounts[id]
	if not account and C.count < 4096 then
		account = { id = id, players = {}, map = {}, pending = {}, retryAt = {}, joins = 0 }
		C.accounts[id] = account
		C.count += 1
	end
	return account
end

local function release(account)
	if C.accounts[account.id] == account and not next(account.players) and account.joins == 0 then
		C.accounts[account.id] = nil
		C.count -= 1
		for guild in account.pending do
			D.rest.forget("/guilds/" .. guild .. "/members/" .. account.id)
		end
	end
end

local function fetch(account, guild, priority, cb)
	if C.blocked(guild) then
		if cb then cb("outage") end
		return false
	end
	local path = "/guilds/" .. guild .. "/members/" .. account.id
	local pending = account.pending[guild]
	if pending then
		if cb then table.insert(pending, cb) end
		local job = D.requests.jobs[path]
		if job then
			job.priority = math.max(job.priority, priority)
			if priority == 3 then job.expires = math.min(job.expires, os.clock() + 4.5) end
		end
		return false
	end
	local before, stream, revision
	account.retryAt[guild] = os.clock() + 30
	pending = if cb then { cb } else {}
	account.pending[guild] = pending
	return D.rest.get(path, priority, function(data, why)
		account.pending[guild] = nil
		if not D.settings.byId[guild] or C.accounts[account.id] ~= account or C.blocked(guild) then
			why = "outage"
		elseif not data and why ~= "no_access" and why ~= "not_member" then
			-- A timeout or refusal cannot confirm a snapshot.
		elseif why == "no_access" then
			-- A forbidden lookup cannot clear a denial rule at admission.
			if not account.map[guild] then C.put(account, guild, nil, true) end
		elseif before ~= account.map[guild] then
			-- A newer dispatch wins over an older HTTP reply.
			why = nil
		elseif stream ~= C.streams[guild] or revision ~= C.revisions[guild] then
			why = "outage"
			fetch(account, guild, 1)
		else
			if C.put(account, guild, data) then
				if data and not D.gateway.live then C.unavailable[guild] = nil end
				why = nil
			else
				D.guildStatus(guild, "outage")
				why = "outage"
			end
		end
		for _, done in pending do done(why) end
	end, function()
		-- A queued request may span a READY or a guild coming back online.
		before, stream, revision = account.map[guild], C.streams[guild], C.revisions[guild]
	end)
end

local function refresh(account, priority)
	local queued = false
	for _, guild in D.settings.guilds do
		if fetch(account, guild.id, priority) then queued = true end
	end
	return queued
end

function R.refresh(id)
	local account = C.players[id]
	if not account or not D.requests.enabled then return false, "no_access" end
	if refresh(account, 2) then return true end
	return false, "busy"
end

function R.lookup(id, cb)
	if C.lookups >= 512 then cb(nil, "rate_limited") return end
	local account = acquire(id)
	if not account then cb(nil, D.requests.why or "no_access") return end
	local left, errors = #D.settings.guilds, {}
	if left == 0 then release(account) cb({}) return end
	local generation = C.accounts
	account.joins += 1
	C.lookups += 1
	local function done(id, why)
		errors[id] = why
		left -= 1
		if left > 0 then return end
		if generation ~= C.accounts then cb(nil, "outage") return end
		account.joins -= 1
		C.lookups -= 1
		local map = C.snapshot(account)
		release(account)
		local readable, failure = false, nil
		for _, guild in D.settings.guilds do
			local key = guild.id
			if errors[key] or not map[key] or not map[key].fresh then
				local reason = errors[key] or "outage"
				errors[key] = reason
				map[key] = { fresh = false, why = reason, member = false, roles = {} }
				failure = failure or reason
			else
				readable = true
			end
		end
		if readable then cb(map, errors) else cb(nil, failure) end
	end
	for _, guild in D.settings.guilds do
		fetch(account, guild.id, 3, function(why) done(guild.id, why) end)
	end
end

function R.drop(id)
	local account = C.players[id]
	if account then
		account.players[id], C.players[id] = nil, nil
		release(account)
	end
end

function R.track(id, discordId)
	if C.players[id] and C.players[id].id == discordId then return end
	R.drop(id)
	local account = acquire(discordId)
	if not account then return end
	local first = not next(account.players)
	C.players[id], account.players[id] = account, true
	for guild, row in C.snapshot(account) do
		local added = {}
		for role in row.roles do table.insert(added, role) end
		for _, fn in D.changes do fn(id, guild, added, {}, row.member, true) end
	end
	if first then refresh(account, 2) end
end

function R.reconcile(guild)
	for _, a in C.accounts do
		if guild then fetch(a, guild, 1) else refresh(a, 1) end
	end
end

-- Keep the socket, rate limits, pending reads and timestamps for retained
-- guilds. Forget cancelled jobs by identity before a guild can be re-added.
function R.reconfigure(previous)
	for id in previous.byId do
		if D.settings.byId[id] then continue end
		C.streams[id], C.unavailable[id], C.revisions[id] = nil, nil, nil
		D.requests.guilds[id] = nil
		for _, account in C.accounts do
			account.map[id], account.retryAt[id] = nil, nil
		end
		for path, job in D.requests.jobs do
			if job.guild == id then D.rest.forget(path) end
		end
	end
	for id in D.settings.byId do
		if previous.byId[id] then continue end
		if D.gateway.live then C.streams[id] = { at = os.clock(), unix = os.time() } end
		for _, account in C.accounts do
			if next(account.players) then fetch(account, id, 2) end
		end
	end
end

-- A single round-robin cursor spends a fractional account budget each pass.
-- Slow HTTP never creates a second outstanding poll for the same member.
set_interval(500, function()
	local now = os.clock()
	local elapsed = math.min(1, now - C.last)
	C.last = now
	if not D.requests.enabled or C.count == 0 then return end
	local tracked = 0
	for _, account in C.accounts do
		C.sweep(account)
		if not next(account.players) then continue end
		tracked += 1
		-- An ACK on a new stream cannot attest to a snapshot from the old session.
		-- Repair that gap independently of the configured full reconciliation period.
		if D.gateway.live and D.settings.refresh_interval > 30 then
			for _, guild in D.settings.guilds do
				local id, row = guild.id, account.map[guild.id]
				if C.blocked(id) or account.pending[id] or now < (account.retryAt[id] or 0) then continue end
				if not C.current(account, id) or row.stream ~= C.streams[id] then fetch(account, id, 1) end
			end
		end
	end
	local interval = if D.gateway.live then D.settings.refresh_interval else 30
	C.credit += tracked * elapsed / interval
	while C.credit >= 0.999999 and tracked > 0 do
		if C.cursor and not C.accounts[C.cursor] then C.cursor = nil end
		C.cursor = next(C.accounts, C.cursor) or next(C.accounts)
		local account = C.accounts[C.cursor]
		if not next(account.players) then continue end
		C.credit -= 1
		refresh(account, 1)
	end
end)
