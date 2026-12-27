-- For resources that don't carry the SDK: what the core knows, answered at once through
-- the platform's own calls between resources (LeonidaMP after build 192).
--
--     local p = call("leonidamp_core", "getPlayer", source)   -- in a FiveM resource: exports.leonidamp_core:getPlayer(source)
--
-- They read, but for holdLooks, vehicleHud, gesture and stowWeapon. What changes something can wait for the database, and such a
-- call can't wait: that is the SDK's work. The tables are copies.

if type(provide) ~= "function" then
	return
end

local function mirror(s)
	return s and s.character and Core.characters.mirror(s.character) or nil
end

provide("version", function()
	return Core.version
end)

provide("isReady", function()
	return Core.ready == true
end)

provide("getPlayer", function(source)
	return mirror(Core.sessions[source])
end)

-- call("leonidamp_core", "getLeaveReason", source) returns a snapshot.
-- Only "ok" allows departure. A missing character returns "inactive_character".
provide("getLeaveReason", function(source)
	local reason, seconds = Core.sessionsApi.leaveReason(source)
	return { reason = reason, seconds = seconds }
end)

provide("getPlayerByCitizenId", function(citizenid)
	for _, s in Core.sessions do
		if s.character and s.character.citizenid == citizenid then
			return mirror(s)
		end
	end
	return nil
end)

-- The numbers of everyone who plays a character; with a job, only those who have it.
-- Numbers only: an answer is limited in size, and a full server's characters aren't.
provide("getSources", function(job, on_duty)
	local list = {}
	for source, s in Core.sessions do
		local c = s.character
		if c and (job == nil or c.job.name == job) and (not on_duty or c.job.onDuty) then
			table.insert(list, source)
		end
	end
	table.sort(list)
	return list
end)

provide("getItemCount", function(source, name)
	local s = Core.sessions[source]
	local count = 0
	if s and s.character then
		for _, item in s.character.inventory.items do
			if item.name == name then
				count += item.count
			end
		end
	end
	return count
end)

provide("hasPermission", function(source, permission)
	local s = Core.sessions[source]
	if s and Core.recheckStaff then Core.recheckStaff(source, s) end
	if s and s.discordRank and permission == "command.setgroup" and not is_admin(source) then return false end
	local p = type(permission) == "string" and LeonidaMP.getPlayer(source)
	return p ~= nil and p ~= false and p:can(permission)
end)

-- `about` true: each with `kind`, what its type says: {prompt, icon, radius, hidden, mapOnly, resource}. Nil for a type
-- that nobody registers now.
provide("getPlaces", function(type_, about)
	local list = Core.places.list(type_)
	for _, place in if about == true then list else {} do
		local t = Core.places.types[place.type]
		place.kind = t and { prompt = t.prompt, icon = t.icon, radius = t.radius, hidden = t.hidden, mapOnly = t.mapOnly, resource = t.resource }
	end
	return list
end)

-- For a script that tries colours and parts on an owned vehicle: see Vehicles.holdLooks.
provide("holdLooks", function(object, on)
	return Core.ready == true and Core.vehicles.holdLooks(object, on == true)
end)

provide("vehicleModels", function()
	local models = {}
	for name, entry in Config.vehicleModels or {} do
		if type(entry) == "table" then
			models[name] = { label = entry.label, model = entry.model }
		end
	end
	return models
end)

-- For leonidamp_arsenal: a weapon of their own pockets into the game's weapon wheel. See Weapons.stow.
provide("stowWeapon", function(source, weapon)
	return Core.ready == true and Core.weapons.stow(source, weapon)
end)

provide("gesture", function(source, kind)
	local session = Core.sessions[source]
	return session ~= nil and session.character ~= nil and Core.anims.play(source, kind)
end)

-- What a script knows of the vehicle someone sits in, for the dashboard of their HUD: {fuel = 62},
-- {engine = false}. Their game takes what it knows of and leaves the rest (client/drive.luau).
provide("vehicleHud", function(source, values)
	if type(values) ~= "table" or not mirror(Core.sessions[source]) then
		return false
	end
	net.emit(source, "leonidamp:client:vehicle", values)
	return true
end)
