-- Only the manual group belongs to the user. Leases live on a single connection.
local native = false
local allowed = { helper = true, mod = true, admin = true }
local function valid(group)
	local groups = Core.shared.groups
	return allowed[group] and groups[group] and groups.admin and groups[group].level <= groups.admin.level
		and (not Core.registry or group ~= Core.registry.highest)
end

local function apply(id, s, group)
	local c = s.character
	if not c or not s.user then return end
	local base = s.user.staff or "user"
	local groups = Core.shared.groups
	local elevated = valid(group) and groups[base] and groups[group].level > groups[base].level
	local had = s.discordRank
	s.discordRank = if elevated then group else nil
	local rank = s.discordRank or base
	local before = c.group
	if before == rank then return end
	c.group = rank
	-- SDK events run later. A command can arrive before the mirror catches up.
	local p = LeonidaMP and LeonidaMP.getPlayer(id)
	if p then p.group = rank end
	Core.characters.update(c, "group")
	if not groups[before] or groups[before].level > groups[rank].level then
		s.staffEpoch = (s.staffEpoch or 0) + 1
		if Core.inventory and s.looking then Core.inventory.close(id) end
		if call then call("leonidamp_staff", "revoke", id) end
		-- Server actions are already cancelled. Let the queued playerUpdated
		-- reach SDK mirrors before clients observe the revocation notice.
		if native then
			local epoch = s.staffEpoch
			set_timeout(0, function()
				if Core.sessions[id] == s and s.staffEpoch == epoch then
					net.emit(id, "leonidamp:staff:revoked")
				end
			end)
		else
			net.emit(id, "leonidamp:staff:revoked")
		end
	end
	-- Icons only staff see. After a manual change Sessions.staffChanged has sent them already.
	if Core.places and had ~= s.discordRank then Core.places.sendTo(id) end
end

local function clear(id, s)
	s.nativeLease = nil
	apply(id, s, nil)
end

local function activate()
	if native then return end
	native = true
	if Config.discordStaff then
		print("[leonidamp_core] Native Discord enabled. Legacy staff leases disabled.")
		for id, s in Core.sessions do
			if s.discordRank then clear(id, s) end
		end
	end
end

function Core.recheckStaff(id, s)
	local lease = s.nativeLease
	if not lease then return end
	local who = identity.get(id)
	if not who or who.status ~= "linked" or who.discord ~= lease.discord or os.time() >= lease.untilTime then
		return clear(id, s)
	end
	local status = call("leonidamp_discord", "GetDiscordSyncStatus", id)
	if not status or status.group ~= lease.group then clear(id, s) end
end

function Core.manualGroupChanged(id, s)
	Core.recheckStaff(id, s)
	apply(id, s, s.nativeLease and s.nativeLease.group or s.discordRank)
end

function Core.nativeDiscord()
	if invoking() == "leonidamp_discord" then activate() end
end

if provide and identity then
	provide("lm_temp_group", function(id, group)
		if invoking() ~= "leonidamp_discord" then return false end
		activate()
		local s = Core.sessions[id]
		if not s or not s.character or not s.user then return false end
		if group == nil then clear(id, s) return true end
		local who = identity.get(id)
		if not valid(group) or not who or who.status ~= "linked" or not who.discord then
			clear(id, s)
			return false
		end
		s.nativeLease = { group = group, discord = who.discord, untilTime = os.time() + 5 }
		apply(id, s, group)
		return true
	end)
	on("identity_changed", function(id, who)
		if who.status ~= "off" then activate() end
		local s = Core.sessions[id]
		if s and s.nativeLease then clear(id, s) end
	end)
	on("other_resource_stopping", function(name)
		if name ~= "leonidamp_discord" then return end
		for id, s in Core.sessions do
			if s.nativeLease then clear(id, s) end
		end
	end)
	set_interval(1000, function()
		for id, s in Core.sessions do
			if s.nativeLease and os.time() >= s.nativeLease.untilTime then clear(id, s) end
		end
	end)
end

-- The legacy SQLite worker never runs alongside native identity, even if
-- the Discord resource failed to start or was stopped by an operator.
if Config.discordStaff and db.dialect ~= "postgres" then
	local leases, serial = {}, 0
	local function update()
		if native then return end
		local now = os.time()
		for id, s in Core.sessions do
			local who = identity and identity.get(id)
			if who and who.status ~= "off" then return activate() end
			if identity and not who then continue end
			local row = s.info and leases[s.info.key]
			apply(id, s, row and row.expires > now and row.expires <= now + 35 and row.rank_name or nil)
		end
	end
	local function poll()
		update()
		if native then return end
		set_timeout(2000, poll)
		if identity and not next(Core.sessions) then return end
		serial += 1
		local current = serial
		db.all("SELECT license,rank_name,expires FROM lm_discord_leases WHERE expires > ?", {os.time()}, function(rows, err)
			if native or current ~= serial then return end
			leases = {}
			if rows and not err then
				for _, r in rows do
					if allowed[r.rank_name] and tonumber(r.expires) and type(r.license) == "string" then
						leases[r.license] = { rank_name = r.rank_name, expires = tonumber(r.expires) }
					end
				end
			end
			update()
		end)
	end
	set_timeout(1000, poll)
end
