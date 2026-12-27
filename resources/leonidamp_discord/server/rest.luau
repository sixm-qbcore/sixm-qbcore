D.bot = {}
D.rest = {}
D.failures = {}
D.calls = 0
D.invalidUntil = 0
D.invalidCount = 0
D.globalUntil = 0

function D.fail(why)
	local r = D.requests
	if r.why == why then return end
	r.why = why
	for _, fn in D.failures do fn(why) end
end

local function finish(r, job, data, why)
	r.jobs[job.path] = nil
	r.count -= 1
	if job.sent then r.active -= 1 end
	for _, cb in job.listeners do cb(data, why) end
end

local function cancel(r, why)
	for _, job in r.jobs do finish(r, job, nil, why) end
end

function D.resetBot()
	local old = D.requests
	if D.gateway then D.gateway.stop() end
	local off = not D.settings.enabled
	local ready = not off and discord.token_ready()
	D.requests = { jobs = {}, guilds = {}, routes = {}, buckets = {}, count = 0, active = 0, serial = 0,
		next = 0, enabled = ready, state = if off then "off" elseif ready then "connecting" else "no_token" }
	if D.cache then D.cache.clear() end
	if old then cancel(old, "outage") end
end

function D.rejectToken()
	local r = D.requests
	r.enabled, r.state, r.guilds = false, "failed", {}
	D.gateway.stop()
	D.fail("bad_token")
	cancel(r, "bad_token")
	D.cache.expireAll()
end

function D.guildStatus(id, why)
	if not D.settings.byId[id] then return end
	local r = D.requests
	r.guilds[id] = { ok = why == nil, why = why }
	if why then D.fail(why) end
end

function D.bot.status()
	local r = D.requests
	local live = D.gateway and D.gateway.live or false
	local why = if r.enabled and D.gateway and D.gateway.disabled then "missing_intent" else r.why
	local fallback = why or r.state
	local guilds = {}
	for id in D.settings.byId do
		local result = r.guilds[id]
		guilds[id] = if result then table.clone(result) else { ok = false, why = fallback }
		why = why or (result and result.why)
	end
	if live then
		for _, account in D.cache.accounts do
			if not next(account.players) then continue end
			for id, status in guilds do
				if not D.cache.current(account, id) then
					status.ok = false
					status.why = if status.why == "connecting" then "outage" else status.why or "outage"
					why = why or status.why
				end
			end
		end
	end
	local state = if not r.enabled then r.state elseif why then "degraded" elseif live then "ready" else "connecting"
	return { state = state, guilds = guilds, gateway = live, why = why, last_ok = r.last_ok, calls = D.calls, queue = r.count }
end

-- One entry per URL, including retries and requests in flight. Promote a queued poll on join.
function D.rest.get(path, priority, cb, start)
	local r = D.requests
	if not r.enabled then cb(nil, r.why or "no_access") return false end
	local job = r.jobs[path]
	if job then
		if #job.listeners >= 512 then cb(nil, "rate_limited") return false end
		job.priority = math.max(priority, job.priority)
		if priority == 3 then job.expires = math.min(job.expires, os.clock() + 4.5) end
		table.insert(job.listeners, cb)
		return true
	end
	if r.count >= (if priority == 3 then 4096 else 3584) then
		cb(nil, "rate_limited")
		return false
	end
	local guild = path:match("^/guilds/(%d+)") or ""
	local route = path:gsub("/members/%d+$", "/members")
	r.serial += 1
	r.count += 1
	r.jobs[path] = { path = path, guild = guild, route = route, priority = priority, order = r.serial,
		listeners = { cb }, start = start, attempts = 0, due = 0, expires = os.clock() + (if priority == 3 then 4.5 else 120) }
	return true
end

function D.rest.forget(path)
	local r = D.requests
	local job = r.jobs[path]
	if job then finish(r, job, nil, "outage") end
end

local function bucket(r, job)
	local key = r.routes[job.route] or job.route
	if not r.buckets[key] then r.buckets[key] = { reset = 0, blocked = 0 } end
	return r.buckets[key]
end

local function limits(r, job, h, now)
	local name = h["x-ratelimit-bucket"]
	if type(name) == "string" and #name <= 128 and not r.routes[job.route] then
		r.routes[job.route] = job.guild .. ":" .. name
	end
	local b = bucket(r, job)
	local left = tonumber(h["x-ratelimit-remaining"])
	local delay = tonumber(h["x-ratelimit-reset-after"])
	if not delay and tonumber(h["x-ratelimit-reset"]) then
		delay = tonumber(h["x-ratelimit-reset"]) - os.time()
	end
	if left then
		-- Parallel responses may arrive out of order. Never add capacity in the same window.
		b.left = if b.reset > now then math.min(b.left or left, left) else left
		b.reset = math.max(b.reset, now + math.max(0.1, delay or 1))
	end
	return b
end

local function reply(r, job, attempt, code, body, h)
	if D.requests ~= r or not r.enabled then return end
	if code == 401 then D.rejectToken() return end
	if r.jobs[job.path] ~= job or job.attempts ~= attempt or not job.sent then return end
	job.sent = nil
	r.active -= 1
	local now = os.clock()
	local b = limits(r, job, h or {}, now)
	-- A normal member miss is not an invalid request.
	if code >= 400 and code < 500 and code ~= 404 then
		if now >= D.invalidUntil then D.invalidUntil, D.invalidCount = now + 600, 0 end
		D.invalidCount += 1
		if D.invalidCount >= 1024 then
			D.globalUntil = math.max(D.globalUntil, D.invalidUntil)
			D.fail("rate_limited")
		end
	end
	local data
	if type(body) == "string" and #body <= 1048576 then
		local ok, value = pcall(json.decode, body)
		if ok and type(value) == "table" then data = value end
	end
	if code == 403 or code == 404 or (data and (data.code == 50001 or data.code == 10004)) then
		local absent = code == 404 and job.path:find("/members/") and data and data.code == 10007
		if absent then
			r.last_ok = os.time()
			if D.globalUntil <= now then r.why = nil end
			if not D.cache.unavailable[job.guild] then D.guildStatus(job.guild) end
		else
			D.guildStatus(job.guild, "no_access")
			D.cache.denyGuild(job.guild)
		end
		finish(r, job, nil, if absent then "not_member" else "no_access")
		return
	end
	if code == 200 and data then
		r.last_ok = os.time()
		if D.globalUntil <= now then r.why = nil end
		if not D.cache.blocked(job.guild) then D.guildStatus(job.guild) end
		finish(r, job, data)
		return
	end
	local limited = code == 429
	local why = if limited then "rate_limited" else "outage"
	local wait = 2 ^ (attempt - 1) + math.random()
	if limited then
		h = h or {}
		wait = math.max(wait, tonumber(h["retry-after"]) or 0, tonumber(data and data.retry_after) or 0, b.reset - now)
		b.blocked = now + wait
		if h["x-ratelimit-global"] == "true" or h["x-ratelimit-scope"] == "global" or (data and data.global) then
			D.globalUntil = math.max(D.globalUntil, now + wait)
		end
	end
	D.guildStatus(job.guild, why)
	D.fail(why)
	job.due = now + wait
	if attempt >= 4 or job.due >= job.expires or (code >= 400 and code < 500 and not limited) then
		finish(r, job, nil, why)
	end
end

local function pump()
	local r = D.requests
	if not r.enabled or r.count == 0 then return end
	local now, best = os.clock(), nil
	for _, job in r.jobs do
		-- Finish stalled transports before the 4.7 s admission deadline so a readable
		-- guild can still satisfy a rule. Jobs awaiting their first slot keep their place.
		if now >= job.expires or (job.priority == 3 and job.sent and now >= job.expires - 0.2) then
			finish(r, job, nil, if r.why == "rate_limited" then "rate_limited" else "outage")
		elseif job.sent then
			if now - job.sent >= 10 then reply(r, job, job.attempts, 0) end
		elseif job.due <= now then
			local b = bucket(r, job)
			if b.blocked > now or (b.reset > now and b.left and b.left <= 0) then continue end
			if not best or job.priority > best.priority or (job.priority == best.priority and job.order < best.order) then
				best = job
			end
		end
	end
	if not best or D.requests ~= r or r.jobs[best.path] ~= best or r.active >= 8 or now < D.globalUntil or now < r.next then return end
	local b = bucket(r, best)
	if b.reset > now and b.left then b.left -= 1 end
	-- No catch-up bursts after a late pass. Stay below the global 50/s.
	r.next = now + 0.025 - 1e-6
	r.active += 1
	D.calls += 1
	if best.start then best.start() end
	best.sent = now
	best.attempts += 1
	local attempt = best.attempts
	local ok = pcall(http.request, {
		url = "https://discord.com/api/v10" .. best.path, redirect = "manual",
		headers = { Authorization = "Bot {{discord_bot_token}}" },
	}, function(...) reply(r, best, attempt, ...) end)
	if not ok then reply(r, best, attempt, 0) end
end

function D.bot.guild_roles(id, cb)
	if not D.settings.byId[id] then cb(nil, "no_access") return end
	D.rest.get("/guilds/" .. id .. "/roles", 2, function(data, why)
		if not D.array(data, 512) then cb(nil, why or "outage") return end
		local result = {}
		for _, role in data do
			if type(role) ~= "table" or not D.snowflake(role.id) or type(role.name) ~= "string"
				or #role.name > 400 or type(role.position) ~= "number" then cb(nil, "outage") return end
			table.insert(result, { id = role.id, name = role.name, position = role.position })
		end
		cb(result)
	end)
end

D.resetBot()
set_interval(25, pump)
