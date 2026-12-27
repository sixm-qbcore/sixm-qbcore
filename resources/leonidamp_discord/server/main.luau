if not D.settings.enabled then
	print("Disabled in server.toml")
	return
end

local function detach(id, s, why)
	if not s.discord then return end
	D.roles.drop(id)
	D.apply(id, s, D.index({}))
	D.audit(s, "unlinked")
	s.discord = nil
	D.event("unlinked", id, why)
end

local function sync(id)
	local s = D.sessions[id]
	if not s then return end
	local who, status = D.identifier(id)
	if who ~= s.discord then
		detach(id, s, if who then "changed" else status)
		if who then
			s.discord = who
			D.audit(s, "linked")
			D.event("linked", id, who)
			D.roles.track(id, who)
		end
	end
	if who then D.apply(id, s, D.current(id)) end
end

local function check(id)
	if not pcall(sync, id) then
		call("leonidamp_core", "lm_temp_group", id, nil)
		local s = D.sessions[id]
		if s then s.discord = nil end
		pcall(D.roles.drop, id)
		D.event("syncFailed", "outage")
	end
end

local function left(p, reason)
	local s = D.sessions[p.id]
	if s then
		D.sessions[p.id] = nil
		detach(p.id, s, reason or "left")
	end
end

local function joined(p)
	left(p)
	D.sessions[p.id] = { name = p.name, permissions = {} }
	check(p.id)
end

function D.on_reload(previous)
	D.loadGroups()
	D.refreshJoins(previous)
	D.roles.reconfigure(previous)
	-- Apply one diff against the published permissions and the live core lease.
	-- A settings change is neither a disconnect nor proof of fresh membership.
	for id in D.sessions do check(id) end
end

D.roles.on_change(function(id, guild, added, removed, member, first)
	local s = D.sessions[id]
	if not s or not s.discord or D.identifier(id) ~= s.discord then return check(id) end
	check(id)
	if not s.discord then return end
	if not first or member then D.audit(s, if member then "roles" else "membership") end
	D.event("rolesUpdated", id, guild, D.api.GetDiscordRoles(id, guild))
	for _, role in added do D.event("roleAdded", id, guild, role) end
	for _, role in removed do D.event("roleRemoved", id, guild, role) end
end)
D.roles.on_fail(function(why) D.event("syncFailed", why) end)
on("player_connecting", D.connect)
on("player_joined", joined)
on("player_left", function(p) left(p) end)
on("identity_changed", check)
on("leonidamp:playerLoaded", check)
on("leonidamp:ready", function()
	D.loadGroups()
	for id in D.sessions do check(id) end
end)
on("resource_started", function()
	D.loadGroups()
	for _, p in players() do joined(p) end
	D.event("ready")
end)
on("resource_stopping", function()
	D.cancelJoins()
	for id in D.sessions do left({ id = id }, "stopped") end
	D.gateway.stop()
end)
-- A core-side watchdog expires missed renewals, even if our VM stops responding.
set_interval(1500, function()
	for id, s in D.sessions do
		if s.group then check(id) end
	end
end)
