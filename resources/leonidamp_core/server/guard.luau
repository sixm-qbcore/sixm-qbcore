-- When the database doesn't save: staff hear of it, and money and things stand still once a change could not be
-- kept any more.
--
-- As long as what isn't saved can be kept in a file, play goes on: nothing is lost by it, and stopping every
-- payment for a database that is back in a minute would do more harm. It ends where a change would only be in
-- memory (the file can't be written either, or the list is full): then nobody pays, buys, gives or takes, and
-- hears why. That is less harm than taking the money for something that is gone after the restart.

local function guard(owner, names)
	for _, name in names do
		local fn = owner[name]
		owner[name] = function(...)
			local ok, why = Core.db.room()
			if not ok then
				return nil, why
			end
			return fn(...)
		end
	end
end
guard(Core.money, { "check", "add", "remove", "set", "transfer", "move" })
guard(Core.society, { "check", "change", "exchange" })
guard(Core.inventory, { "add", "addAll", "remove", "exchange", "move", "give", "transfer", "transact", "setMetadata", "clear" })
guard(Core.vehicles, { "create", "transfer", "delete", "impound", "release" })
guard(Core.methods, { "exchange", "shop.buy" })
do
	local create = Core.characters.create
	function Core.characters.create(...)
		local ok, why = Core.db.room()
		if not ok then
			return nil, why
		end
		return create(...)
	end
end

local WAIT = 30 -- seconds before a trouble that may pass by itself is worth a word
local AGAIN = 300

local shown, at = nil, 0

local function tell(key: string, kind: string)
	local n, kept = Core.db.unsaved()
	for source, s in Core.sessions do
		if s.character and s.user and s.user.staff ~= Core.registry.lowest then
			Core.tell(source, key, { count = n }, kind)
			if key ~= "db.again" then
				Core.tell(source, if kept then "db.kept" else "db.lost", { count = n }, kind)
			end
		end
	end
end

local function look()
	local state, since = Core.db.state()
	if state == "slow" and now() - since < WAIT then
		return
	end
	if state == shown and (not state or now() - at < AGAIN) then
		return
	end
	if state then
		tell("db." .. state, "error")
	else
		tell("db.again", "success")
	end
	if state == "full" and shown ~= "full" then
		print("database: money and things can't be changed any more until changes can be saved again")
	end
	shown, at = state, now()
end
Core.db.told = look
set_interval(5000, look)
