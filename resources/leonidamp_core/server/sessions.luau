-- From connecting to playing: the player, their characters, choosing one, leaving.
--
-- A session goes: joined -> choosing -> loading -> playing (and back to choosing).
-- Its number is the connection's; every wait is followed by a check that it is
-- still the same session, since players leave at any moment.

local Sessions = {}
Core.sessionsApi = Sessions

local CHOOSING_ZONE = 700000 -- plus the player's number: a world of their own

local function alive(source: number, s): boolean
	return Core.sessions[source] == s
end

local users = {} -- the platform's key -> {id, staff}, for those seen since the start
local last_user = 0

-- Waits. At start: where new ids go on from.
function Sessions.load(): boolean
	local highest, why = Core.db.scalar("SELECT coalesce(max(id), 0) FROM leonidamp_users")
	if why then
		return false
	end
	last_user = highest
	return true
end

-- Waits. The player's row, made on their first visit.
local function fetch_user(s)
	local p = s.info
	local t = os.time()
	local user = users[p.key]
	if not user then
		local row, why = Core.db.one("SELECT id, staff FROM leonidamp_users WHERE license = ?", { p.key }, { "license:" .. p.key })
		if why then
			return nil, why
		end
		user = users[p.key] or row
	end
	if user then
		Core.db.touch("seen:" .. user.id, function()
			return "UPDATE leonidamp_users SET name = ?, last_seen = ? WHERE id = ?", { p.name, t, user.id }
		end, { "user:" .. user.id })
	else
		last_user += 1
		user = { id = last_user, staff = Core.registry.lowest }
		Core.db.append(
			"INSERT INTO leonidamp_users(id, license, name, staff, created_at, last_seen) VALUES(?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING",
			{ user.id, p.key, p.name, user.staff, t, t },
			{ "user:" .. user.id, "license:" .. p.key }
		)
	end
	if not Core.shared.groups[user.staff] then
		user.staff = Core.registry.lowest -- a group taken out of the config
	end
	users[p.key] = user
	return user
end

function Sessions.staffChanged(user_id: number, group: string)
	for _, user in users do
		if user.id == user_id then
			user.staff = group
		end
	end
	-- Icons only staff see.
	for source, s in Core.sessions do
		if s.user and s.user.id == user_id and s.character and Core.places then
			Core.places.sendTo(source)
		end
	end
end

-- The pieces of a character made with leonidamp_character's creator, to show and make them whole; nil for
-- the others, and without that resource.
local function pieces_of(sex: string, model: any, metadata): { string }?
	local look = type(metadata) == "table" and metadata.look
	if type(look) ~= "table" or type(model) ~= "string" then
		return nil
	end
	local pieces = call("leonidamp_character", "pieces", sex, model, look)
	return type(pieces) == "table" and #pieces > 0 and pieces or nil
end

-- Waits. The character list, as the page shows it.
local function list_characters(s)
	local rows, why = Core.db.all(
		[[SELECT c.citizenid, c.firstname, c.lastname, c.dob, c.sex, c.model, c.preset, c.metadata, c.job, c.job_grade, c.last_played, c.x, c.y, c.z,
			(SELECT balance FROM leonidamp_accounts a WHERE a.citizenid = c.citizenid AND a.account = 'cash') AS cash,
			(SELECT balance FROM leonidamp_accounts a WHERE a.citizenid = c.citizenid AND a.account = 'bank') AS bank
			FROM leonidamp_characters c WHERE c.user_id = ? AND c.deleted_at IS NULL ORDER BY c.id LIMIT ?]],
		{ s.user.id, math.max(20, Config.characters.slots) },
		{ "user:" .. s.user.id }
	)
	if not rows then
		return nil, why
	end
	local out = {}
	for i, row in rows do
		row = Core.db.plain(row)
		local job = Core.registry.jobOf(row.job, row.job_grade, false)
		local ok, metadata = pcall(json.decode, row.metadata)
		out[i] = {
			citizenid = row.citizenid,
			fullname = row.firstname .. " " .. row.lastname,
			dob = row.dob,
			sex = row.sex,
			job = job and job.label or row.job,
			cash = tonumber(row.cash) or 0,
			bank = tonumber(row.bank) or 0,
			lastPlayed = row.last_played,
			model = row.model,
			preset = row.preset,
			pieces = ok and pieces_of(row.sex, row.model, metadata) or nil,
			place = row.x and row.y and row.z and { x = row.x, y = row.y, z = row.z } or nil,
		}
	end
	return out
end

-- What the page needs before anything else. Said once, and only when the rest works:
-- until then their game goes on asking.
local function send_init(source: number, s)
	if s.init then
		return
	end
	s.init = true
	net.emit(source, "leonidamp:client:init", {
		locale = Core.pageText(),
		language = Config.locale or "en",
		currency = Config.currency,
		keys = Config.keys,
		pad = Config.pad,
		theme = Config.theme,
		hudMode = Config.hud,
		customize = Core.ui.allowed(),
		ui = s.ui,
		inventoryLayout = Config.inventory.layout,
		stillView = Config.inventory.stillView ~= false,
		walk = Config.inventory.walk ~= false,
		quickKeys = Config.inventory.quickKeys,
		hudShift = Config.hudShift,
		drive = Config.speedometer,
		death = Config.death.enabled,
		blips = Config.blips,
		markers = Config.markers,
	})
end

-- The database let us down: back to the start, where their game asks again.
local function start_over(source: number, s, why: any)
	s.stage = "joined"
	Core.debug("joining: " .. tostring(why))
	if LeonidaMP.cooldown(source, "sorry", 20) then
		Core.tell(source, "error.database", nil, "error")
	end
end

-- Where the character in front was last: the one just left, else the first of the list. The way they
-- face is only known for the one just left.
local function front(s, list)
	for _, c in list do
		if c.citizenid == s.lastCharacter then
			return c.place, s.lastHeading
		end
	end
	return list[1] and list[1].place
end

-- Waits. Nothing can be chosen while the list is being read: what comes back would
-- be about a list that isn't true any more.
-- An optional bonus affects creation only. Existing characters stay playable.
local function slots(source)
	local base, bonus = Config.characters.slots, 0
	local rules = Config.characters.requires
	if type(rules) ~= "table" or base >= 20 then return base end
	for permission, extra in rules do
		if type(permission) == "string" and type(extra) == "number" and extra % 1 == 0 and extra > bonus
			and call("leonidamp_discord", "HasDiscordPermission", source, permission) == true then
			bonus = extra
		end
	end
	return math.min(20, base + bonus)
end

local function show_characters(source: number, s)
	s.stage = "listing"
	local list, why = list_characters(s)
	if not alive(source, s) or s.stage ~= "listing" or s.character then
		return
	end
	if not list then
		return start_over(source, s, why)
	end
	send_init(source, s)
	s.stage, s.list = "choosing", list
	if Config.characters.isolate then
		set_zone(source, CHOOSING_ZONE + source)
	end
	local models = {}
	for sex, models_of in Config.models do
		models[sex] = {}
		for i, m in models_of do
			models[sex][i] = { id = m.id, label = Core.name(m.label), model = m.model, made = m.made }
		end
	end
	net.emit(source, "leonidamp:client:characters", {
		open = true,
		scene = Sessions.scene(front(s, list)),
		wait = s.playAfter and math.max(0, math.ceil(s.playAfter - now())) or 0,
		max = slots(source),
		canDelete = Config.characters.canDelete,
		list = list,
		models = models,
		minAge = Config.characters.minAge,
		maxAge = Config.characters.maxAge,
	})
end

-- Where someone choosing stands and the camera on them, as their game uses it; nil:
-- where they are, with the game's camera. `/startspot` wins over the config.
function Sessions.scene(last, facing: number?)
	local scene = Config.characters.scene
	if type(scene) ~= "table" then
		return nil
	end
	local spot = Core.startSpot or scene
	local there = scene.lastPlace == true and Core.point(last)
	if there then
		spot = { at = there, heading = facing or spot.heading }
	end
	local at, cam = Core.point(spot.at), type(scene.camera) == "table" and scene.camera or {}
	if not at then
		return nil
	end
	local function num(v: any, default: number, low: number, high: number): number
		return math.clamp(tonumber(v) or default, low, high)
	end
	-- Where their own player waits while the characters are shown as people (`/startwait`):
	-- nil, a couple of metres behind the camera.
	local wait = not there and Core.point(Core.startWait or scene.wait) or nil
	return {
		at = at,
		wait = wait,
		heading = num(spot.heading, 0, -720, 720),
		sky = Config.characters.skyCamera ~= false,
		camera = {
			distance = num(cam.distance, 4, 0.5, 30),
			height = num(cam.height, 0, -10, 10),
			side = num(cam.side, 0, -10, 10),
			fov = num(cam.fov, 40, 10, 100),
		},
	}
end

-- Seconds before a session may play a character again after a /logout; 0: now.
local function wait_left(s): number
	return s.playAfter and math.max(0, math.ceil(s.playAfter - now())) or 0
end

local function refuse(source: number, key: string, vars)
	net.emit(source, "leonidamp:client:charactersError", L(key, vars))
end

-- New players start in a world of their own, the one they choose in: nobody sees them
-- stand where the game put them, and nobody is told they came before they play.
-- The setting goes back to the shared world when leonidamp_core stops.
function Sessions.isolateJoins()
	if Config.characters.isolate and set_join_zone then
		set_join_zone(CHOOSING_ZONE, true)
	end
end

-- Into the shared world, once: spawn `id` is done (or never reported, see play).
local function share(source: number, s, id: number)
	if Config.characters.isolate and s.character and s.spawnId == id and not s.shared then
		s.shared = true
		set_zone(source, 0)
	end
end

-- A connection, before anything is known of it.
function Sessions.join(p)
	Core.sessions[p.id] = { info = p, stage = "joined" }
end

local play

-- Their game has our client scripts running. Also after a restart of leonidamp_core.
net.on("leonidamp:hello:player", function(source, story)
	local s = Core.sessions[source]
	if not Core.ready then
		return -- the game asks again every few seconds
	end
	if not s then
		local p = player(source)
		if not p then
			return
		end
		Sessions.join(p)
		s = Core.sessions[source]
	end
	if s.stage ~= "joined" or not LeonidaMP.cooldown(source, "hello", 2) then
		return
	end
	if story == true then
		if LeonidaMP.cooldown(source, "story", 60) then
			Core.tell(source, "error.story", nil, "warning")
		end
		return
	end
	s.stage = "loading"
	LeonidaMP.thread(function()
		local user, why = fetch_user(s)
		if not alive(source, s) then
			return
		end
		if not user then
			return start_over(source, s, why)
		end
		s.user = user
		Core.ui.load(s)
		if not alive(source, s) then return end
		local before = s.resume
		if before then
			s.resume = nil
			send_init(source, s)
			play(source, s, before, true)
			if s.character or not alive(source, s) then
				return
			end
		end
		show_characters(source, s)
	end)
end)

-- Waits. Puts a session in a character. resumed: the core was restarted under them.
play = function(source: number, s, citizenid: string, resumed: boolean?)
	s.stage = "loading"
	local c, why = Core.characters.acquire(citizenid)
	if not alive(source, s) or s.stage ~= "loading" or s.character then
		return
	end
	if not c or c.userId ~= s.user.id then
		s.stage = "choosing"
		Core.debug("character: " .. tostring(why))
		return refuse(source, "error.database")
	end
	local holder = c.source and Core.sessions[c.source]
	if holder and holder.character == c then
		s.stage = "choosing"
		return refuse(source, "error.in_use")
	end
	c.source, c.name = source, s.info.name
	c.group = s.user.staff
	c.lastPlayed = os.time()
	s.character, s.stage, s.settled = c, "playing", false
	-- Their game reports this spawn done with its number: a report from an earlier
	-- one, still under way when they left it, counts for nothing.
	s.spawnId = (s.spawnId or 0) + 1
	Core.characters.save(c)

	local data = Core.characters.mirror(c)
	emit("leonidamp:playerLoaded", source, data)
	net.emit(source, "leonidamp:client:load", data, Core.shared)
	Core.society.show(source, s)
	Core.anims.sendTo(source)
	Core.inventory.watch(c.inventory)
	net.emit(source, "leonidamp:client:characters", { open = false })
	-- Moved and dressed still in their own world: the others see them appear where
	-- they play, as who they are. After a restart of the core they are there already.
	s.shared = false
	local id = s.spawnId
	if resumed then
		share(source, s, id)
	end
	-- Never fake placement or a saved position. A late spawn reply still settles the body.
	set_timeout(60000, function()
		if alive(source, s) and s.character and s.spawnId == id and not s.settled then
			share(source, s, id)
			Core.weapons.restore(source, s)
		end
	end)
	Core.places.sendTo(source)
	net.emit(source, "leonidamp:client:spawn", {
		id = s.spawnId,
		-- After a restart of the core they are already standing there.
		position = not resumed and (c.position or Core.spawnPoint or Config.characters.spawn) or nil,
		model = not resumed and c.model or nil,
		preset = not resumed and c.preset or nil,
		pieces = not resumed and pieces_of(c.sex, c.model, c.metadata) or nil,
		dead = Config.death.rejoinDead and c.metadata.isDead == true,
	})
	if not Config.death.rejoinDead and c.metadata.isDead then
		Core.characters.setMeta(c, "isDead", false)
	end
	print(`#{source} {s.info.name} plays {c.fullname} ({c.citizenid})`)
end

-- Their game has put the character where it belongs: its place counts from now.
-- `id`: the spawn's number. `preset`: the key of the look they have, kept the first
-- time (the look they chose in the list, or the one the game gave them). Only a look,
-- so a lie costs nothing.
net.on("leonidamp:spawned", function(source, id, preset, made)
	local s = Core.sessions[source]
	if s and s.character and not s.settled and id == s.spawnId then
		share(source, s, id)
		s.settled = true
		net.emit(source, "leonidamp:client:placed", made == true) -- for the resources that change their body
		Core.weapons.restore(source, s)
		local c = s.character
		if not c.preset and c.model and type(preset) == "string" and #preset == 8 and preset:match("^%x+$") then
			c.preset = preset:lower()
			Core.characters.save(c)
		end
	end
end)

-- Their game's account of the move to the scene and of a spawn, for whoever reads the log.
net.on("leonidamp:body:trace", function(source, text)
	if type(text) == "string" and LeonidaMP.cooldown(source, "trace", 0.2) then
		print(`[scene] #{source} {text:sub(1, 160)}`)
	end
end)

local function mine(s, citizenid: any): boolean
	for _, c in s.list or {} do
		if c.citizenid == citizenid then
			return true
		end
	end
	return false
end

local function choose(source: number, citizenid: any)
	local s = Core.sessions[source]
	if not s or s.stage ~= "choosing" or not mine(s, citizenid) then
		return
	end
	if wait_left(s) > 0 then
		return refuse(source, "error.switch_wait", { seconds = wait_left(s) })
	end
	LeonidaMP.thread(play, source, s, citizenid)
end

-- "1994-02-30" is no date.
local function birth(text: any): string?
	if type(text) ~= "string" then
		return nil
	end
	local y, m, d = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
	local year, month, day = tonumber(y), tonumber(m), tonumber(d)
	if not year or month < 1 or month > 12 or day < 1 then
		return nil
	end
	local days = { 31, (year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)) and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
	if day > days[month] then
		return nil
	end
	local today = os.date("*t")
	local age = today.year - year - ((today.month < month or (today.month == month and today.day < day)) and 1 or 0)
	if age < Config.characters.minAge or age > Config.characters.maxAge then
		return nil
	end
	return text
end

-- A name: letters of any alphabet, with spaces, hyphens, apostrophes and dots between.
local function person_name(text: any): string?
	local name = Core.cleanText(text, 2, 24)
	if not name or name:find("[%d!-&(-,/:-@[-`{-~]") or name:match("^[%s'%.-]") or name:match("[%s'-]$") or name:find("  ", 1, true) then
		return nil
	end
	return name
end

local naming = {} -- names being given right now

local function create(source: number, form: any)
	local s = Core.sessions[source]
	if not s or s.stage ~= "choosing" or type(form) ~= "table" or not LeonidaMP.cooldown(source, "create", 1) then
		return
	end
	if #s.list >= slots(source) then
		return refuse(source, "error.no_slot")
	end
	if wait_left(s) > 0 then
		return refuse(source, "error.switch_wait", { seconds = wait_left(s) })
	end
	local first, last = person_name(form.firstname), person_name(form.lastname)
	if not first or not last then
		return refuse(source, "error.name")
	end
	local dob = birth(form.dob)
	if not dob then
		return refuse(source, "error.dob", { min = Config.characters.minAge, max = Config.characters.maxAge })
	end
	if form.sex ~= "m" and form.sex ~= "f" then
		return refuse(source, "error.form")
	end
	local nationality = Core.cleanText(form.nationality, 2, 40)
	if not nationality then
		return refuse(source, "error.nationality")
	end
	local model
	for _, m in Config.models[form.sex] do
		if m.id == form.model then
			model = m.model
		end
	end
	if not model then
		return refuse(source, "error.model")
	end
	-- The outfit they picked (the key of a whole look, as the game read it), or none: then
	-- the game picks one at the first spawn, and that one is kept.
	local preset = type(form.preset) == "string" and #form.preset == 8 and form.preset:match("^%x+$") and form.preset:lower() or nil
	s.stage = "loading"
	LeonidaMP.thread(function()
		if Config.characters.uniqueNames then
			-- Two who ask for the same name at the same moment: the first one has it.
			local key = (first .. " " .. last):lower()
			if naming[key] then
				s.stage = "choosing"
				return refuse(source, "error.person_taken")
			end
			naming[key] = true
			local taken, why = Core.characters.nameTaken(first, last)
			local here = alive(source, s) and s.stage == "loading"
			if taken or why or not here then
				naming[key] = nil
				if here then
					s.stage = "choosing"
					refuse(source, why and "error.database" or "error.person_taken")
				end
				return
			end
			if #s.list >= slots(source) then
				naming[key], s.stage = nil, "choosing"
				return refuse(source, "error.no_slot")
			end
			set_timeout(10000, function()
				naming[key] = nil -- in the database by then, and found there
			end)
		end
		local citizenid, why = Core.characters.create(s.user, s.info.name, {
			firstname = first,
			lastname = last,
			dob = dob,
			sex = form.sex,
			nationality = nationality,
			model = model,
			preset = preset,
		})
		if not alive(source, s) or s.stage ~= "loading" then
			return
		end
		if not citizenid then
			s.stage = "choosing"
			Core.debug("create: " .. tostring(why))
			return refuse(source, "error.database")
		end
		play(source, s, citizenid)
	end)
end

net.on("leonidamp:char:select", choose)
net.on("leonidamp:char:create", create)
-- The same two from chat (/char), for a game without the page.
Sessions.choose, Sessions.create = choose, create

net.on("leonidamp:char:delete", function(source, citizenid)
	local s = Core.sessions[source]
	if not s or s.stage ~= "choosing" or not Config.characters.canDelete or not mine(s, citizenid) then
		return
	end
	local c = Core.characters.inMemory(citizenid)
	if c and c.source then
		return refuse(source, "error.in_use")
	end
	-- Hidden, not erased: an admin can bring it back from the database.
	Core.db.append("UPDATE leonidamp_characters SET deleted_at = ? WHERE citizenid = ?", { os.time(), citizenid },
		{ citizenid, "user:" .. s.user.id, "names" })
	Core.characters.forget(citizenid)
	print(`#{source} {s.info.name} deleted their character {citizenid}`)
	LeonidaMP.thread(show_characters, source, s)
end)

-- Where a playing character stands now, if that can be trusted: not before their
-- game has put them there, and only in the main world.
function Sessions.locate(source: number, s)
	local p = player(source)
	if s.character and s.settled and p and p.pos and p.zone == 0 then
		s.character.position = { x = p.pos.x, y = p.pos.y, z = p.pos.z }
	end
end

-- Takes a session out of its character. reason: "left" or "logout".
function Sessions.release(source: number, s, reason: string)
	local c = s.character
	if not c then
		return
	end
	if s.frozen then
		s.frozen = nil
		net.emit(source, "leonidamp:body:freeze", false)
	end
	Core.inventory.close(source, true)
	-- Whoever was going through their pockets stops here.
	for viewer in table.clone(c.inventory.viewers) do
		Core.inventory.close(viewer)
	end
	-- Released characters stay cached and can be read by offline callers.
	c.group, s.discordRank, s.nativeLease = s.user.staff, nil, nil
	c.lastPlayed = os.time()
	Core.characters.save(c)
	emit("leonidamp:playerUnloaded", source, Core.characters.mirror(c), reason)
	c.source, c.usedAt = nil, now()
	c.inventory.viewers, c.inventory.told = {}, nil
	s.starving = nil
	s.character, s.settled, s.piles = nil, false, nil
	Core.vehicles.holderLeft(c.citizenid, source)
end

-- Back to the list of characters.
function Sessions.logout(source: number)
	local s = Core.sessions[source]
	if not s or not s.character then
		return nil, "offline"
	end
	Sessions.locate(source, s)
	local p = player(source)
	s.lastCharacter, s.lastHeading = s.character.citizenid, p and tonumber(p.heading)
	Core.weapons.leave(source, s.character)
	Sessions.release(source, s, "logout")
	local wait = math.max(0, tonumber(Config.characters.switchSeconds) or 0)
	s.playAfter = wait > 0 and now() + wait or nil
	net.emit(source, "leonidamp:client:unload")
	LeonidaMP.thread(show_characters, source, s)
	return true
end

-- When a player last gave or took a hit, for /logout. Called for every hit: quick.
on("impact", function(from, hit)
	if Core.weapons.restrainedHit(from, hit) then
		return
	end
	local s = Core.sessions[from]
	if s then
		s.foughtAt = now()
	end
	local target = type(hit) == "table" and type(hit.target) == "table" and hit.target.player
	local other = target and Core.sessions[target]
	if other then
		other.foughtAt = now()
	end
	return nil
end)

-- Seconds before `s` may log out after a fight; 0: now.
function Sessions.fightLeft(s): number
	local wait = math.max(0, tonumber(Config.characters.fightSeconds) or 0)
	return s.foughtAt and math.max(0, math.ceil(s.foughtAt + wait - now())) or 0
end

-- The same read-only decision for /logout and server add-ons. Recheck after a wait.
function Sessions.leaveReason(source)
	local s = type(source) == "number" and Core.sessions[source]
	local c = s and s.character
	if not c then
		return "inactive_character", 0
	end
	if c.metadata.isDead then
		return "error.is_down", 0
	elseif c.metadata.cuffed then
		return "error.cuffed", 0
	end
	local p = player(source)
	if p and type(p.car) == "table" then
		return "error.not_in_car", 0
	end
	local seconds = Sessions.fightLeft(s)
	return if seconds > 0 then "logout.fight" else "ok", seconds
end

on("player_joined", function(p)
	-- The same key connecting again before its old connection has timed out takes
	-- over its number, and nobody is told that the first one left.
	local old = Core.sessions[p.id]
	if old then
		Sessions.release(p.id, old, "left")
	end
	Sessions.join(p)
end)

on("player_left", function(p)
	local s = Core.sessions[p.id]
	if s then
		-- The last place was noted a few seconds ago; it is gone from the server now.
		Sessions.release(p.id, s, "left")
		Core.sessions[p.id] = nil
	end
end)

-- A client resource that started late asks for what it missed. Several ask at
-- once when someone joins: one answer serves them all.
local asking = {}
net.on("leonidamp:client:hello", function(source)
	if asking[source] then
		return
	end
	asking[source] = true
	set_timeout(250, function()
		asking[source] = nil
		local s = Core.sessions[source]
		if s and s.character then
			net.emit(source, "leonidamp:client:load", Core.characters.mirror(s.character), Core.shared)
		end
	end)
end)
