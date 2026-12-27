D.gateway = { next = 0, attempts = 0, live = false, identifyAfter = 0 }
local G, C = D.gateway, D.cache
local TOKEN = "{{discord_bot_token}}"

local function disconnect()
	local socket = G.socket
	G.socket, G.live, G.heartbeat, G.awaiting, G.deadline = nil, false, nil, nil, nil
	if socket then socket.close(4000) end
end

local function forget()
	G.session, G.resume, G.seq, G.resumeFailures = nil, nil, nil, 0
end

function G.stop()
	disconnect()
	forget()
	G.disabled, G.discovering, G.remaining, G.url = false, nil, nil, nil
	G.next, G.attempts = 0, 0
end

local function retry(code, delay)
	-- Count failed handshakes too. The disconnect that starts recovery is not a failed resume.
	if G.session and not G.live then
		G.resumeFailures += 1
		if G.resumeFailures >= 3 then forget() end
	end
	disconnect()
	if code == 4004 then D.rejectToken() return end
	if code == 4013 or code == 4014 then
		G.disabled = true
		D.fail("missing_intent")
		return
	end
	if code == 4003 or code == 4005 or code == 4007 or code == 4009 or (code and code >= 4010) then forget() end
	G.attempts = math.min(6, G.attempts + 1)
	G.next = os.clock() + (delay or 2 ^ (G.attempts - 1) + math.random())
	D.fail("outage")
end

local function address(url)
	if type(url) ~= "string" or #url > 255 then return nil end
	local host = url:match("^wss://([%w%.%-]+%.discord%.gg)/?$")
	return if host then "wss://" .. host .. "/?v=10&encoding=json" else nil
end

local function send(op, data)
	-- Native json.encode omits nil fields. Discord requires an explicit null before dispatch.
	local text = if op == 1 and not data then '{"op":1,"d":null}' else json.encode({ op = op, d = data })
	if #text > 4096 or not G.socket.send(text) then retry() return false end
	return true
end

local function beat()
	if send(1, G.seq) then
		G.awaiting = true
		G.heartbeat = os.clock() + G.interval
	end
end

local function hello(data)
	if G.heartbeat or type(data) ~= "table" or type(data.heartbeat_interval) ~= "number"
		or data.heartbeat_interval < 100 or data.heartbeat_interval > 120000 then retry() return end
	G.interval = data.heartbeat_interval / 1000
	G.heartbeat = os.clock() + math.random() * G.interval
	G.deadline = os.clock() + 30
	if G.session then
		send(6, { token = TOKEN, session_id = G.session, seq = G.seq })
	else
		G.remaining -= 1
		G.identifyAfter = os.clock() + 5
		send(2, { token = TOKEN, intents = 3,
			properties = { os = "linux", browser = "LeonidaMP", device = "LeonidaMP" } })
	end
end

local function ready(data)
	if type(data.session_id) ~= "string" or #data.session_id > 512 or not address(data.resume_gateway_url) then
		retry(4007)
		return false
	end
	G.session, G.resume = data.session_id, address(data.resume_gateway_url)
	-- READY can list unavailable guilds. ACKs only attest to guilds that have come online.
	local waiting = {}
	if type(data.guilds) == "table" then
		for _, g in data.guilds do
			if type(g) == "table" and g.unavailable and D.settings.byId[g.id] then waiting[g.id] = true end
		end
	end
	C.streams = {}
	for _, guild in D.settings.guilds do
		if not C.unavailable[guild.id] and not waiting[guild.id] then
			C.streams[guild.id] = { at = os.clock(), unix = os.time() }
		end
	end
	return true
end

local function dispatch(event, data, seq)
	if type(data) ~= "table" or type(seq) ~= "number" or not G.heartbeat then retry(4007) return end
	if event == "READY" or event == "RESUMED" then
		if event == "READY" and not ready(data) then return end
		if not G.session then retry(4007) return end
		G.seq, G.live, G.deadline, G.attempts, G.resumeFailures = seq, true, nil, 0, 0
		D.requests.last_ok, D.requests.why = os.time(), nil
		C.confirm()
		if event == "READY" then D.roles.reconcile() end
		return
	end
	if not G.session then retry(4007) return end
	G.seq = seq
	local id = data.guild_id or data.id
	if not D.settings.byId[id] then return end
	if event == "GUILD_DELETE" then
		C.guild(id, data.unavailable == true, data.unavailable ~= true)
	elseif event == "GUILD_CREATE" then
		if data.unavailable then
			C.guild(id, true)
		elseif C.unavailable[id] or not C.streams[id] or C.streams[id].departed then
			C.guild(id, false)
			D.roles.reconcile(id)
		else
			D.guildStatus(id)
		end
	elseif event == "GUILD_ROLE_DELETE" or event == "GUILD_ROLE_UPDATE" then
		-- Names and positions are read on demand. Updates do not change assignments.
		if event == "GUILD_ROLE_DELETE" and D.snowflake(data.role_id) then C.deleteRole(id, data.role_id) end
	elseif event == "GUILD_MEMBER_ADD" or event == "GUILD_MEMBER_UPDATE" or event == "GUILD_MEMBER_REMOVE" then
		local account = type(data.user) == "table" and C.accounts[data.user.id]
		if account and not C.unavailable[id] then
			if not C.put(account, id, if event == "GUILD_MEMBER_REMOVE" then nil else data) then
				D.roles.reconcile(id)
			end
		end
	end
end

local function message(text)
	if #text > 1048576 then retry() return end
	local ok, packet = pcall(json.decode, text)
	if not ok or type(packet) ~= "table" then retry() return end
	local op, data = packet.op, packet.d
	if op == 10 then hello(data)
	elseif op == 11 and G.awaiting then
		G.awaiting = false
		if G.live then C.confirm() end
	elseif op == 1 and G.heartbeat then beat()
	elseif op == 7 then retry(nil, 0)
	elseif op == 9 then
		if data ~= true then forget() end
		retry(nil, 1 + math.random() * 4)
	elseif op == 0 then dispatch(packet.t, data, packet.s) end
end

local function connect()
	local socket
	local ok, result = pcall(ws.connect, G.resume or G.url, {}, {
		message = function(text) if socket == G.socket then message(text) end end,
		close = function(code) if socket == G.socket then retry(code) end end,
		error = function() if socket == G.socket then retry() end end,
	})
	if not ok or not result then retry() return end
	socket, G.socket = result, result
	G.deadline = os.clock() + 15
end

local function discover()
	local r = D.requests
	G.discovering = true
	D.rest.get("/gateway/bot", 2, function(data)
		if D.requests ~= r or not r.enabled then return end
		G.discovering = false
		local limit = data and data.session_start_limit
		if not data or not address(data.url) or type(limit) ~= "table" or type(limit.remaining) ~= "number"
			or type(limit.reset_after) ~= "number" then retry() return end
		G.url, G.remaining = address(data.url), limit.remaining
		G.reset = os.clock() + math.max(1, limit.reset_after / 1000)
	end)
end

set_interval(100, function()
	if not D.requests.enabled or G.disabled or G.discovering then return end
	local now = os.clock()
	if G.socket then
		if G.deadline and now >= G.deadline then retry()
		elseif G.heartbeat and now >= G.heartbeat then
			if G.awaiting then retry() else beat() end
		end
	elseif now >= G.next then
		if G.session then connect()
		elseif not G.remaining or now >= G.reset then discover()
		elseif G.remaining <= 0 then D.fail("rate_limited")
		elseif now >= G.identifyAfter then connect() end
	end
end)
