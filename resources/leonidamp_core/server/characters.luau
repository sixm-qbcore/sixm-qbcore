-- Characters. One object per character while it is in use, whether its player is
-- connected or a script is paying someone who is away: there is never a second
-- copy to save over the first.

local Characters = {}
Core.characters = Characters

local loaded = {} -- citizen id -> character
-- The same, for as long as anything still holds one: a script that waited while a
-- character was put away gets the same object back, never a second copy.
local alive = setmetatable({}, { __mode = "v" })
local last_id = 0
local loading = {} -- citizen id -> threads waiting for it

-- What other resources and the player's own game see (docs/dev/contracts.md, 4).
function Characters.mirror(c)
	return {
		source = c.source,
		name = c.name,
		charId = c.id,
		citizenid = c.citizenid,
		firstname = c.firstname,
		lastname = c.lastname,
		fullname = c.fullname,
		dob = c.dob,
		sex = c.sex,
		nationality = c.nationality,
		model = c.model,
		group = c.group,
		job = c.job,
		gang = c.gang,
		money = c.money,
		metadata = c.metadata,
		items = Core.inventory.totals(c.inventory),
	}
end

-- One part of it changed: everyone who keeps a mirror hears the new value.
function Characters.update(c, key: string)
	if not c.source then
		return
	end
	local value = key == "items" and Core.inventory.totals(c.inventory) or c[key]
	emit("leonidamp:playerUpdated", c.source, key, value)
	net.emit(c.source, "leonidamp:client:update", key, value)
end

local function save(c, encoded: string?)
	Core.db.touch("character:" .. c.citizenid, function()
		local pos = c.position or {}
		local maybe = Core.db.maybe
		-- A job or gang this server doesn't know today is written back as it was.
		local job = c.lostJob or { name = c.job.name, level = c.job.grade.level, duty = c.job.onDuty }
		local gang = c.lostGang or { name = c.gang.name, level = c.gang.grade.level }
		return [[UPDATE leonidamp_characters SET model = ?, preset = ?, job = ?, job_grade = ?, on_duty = ?, gang = ?, gang_grade = ?,
			x = ?, y = ?, z = ?, metadata = ?, last_played = ? WHERE citizenid = ?]],
			{
				maybe(c.model),
				maybe(c.preset),
				job.name,
				job.level,
				job.duty and 1 or 0,
				gang.name,
				gang.level,
				maybe(pos.x),
				maybe(pos.y),
				maybe(pos.z),
				encoded or (next(c.metadata) == nil and "{}" or json.encode(c.metadata)),
				maybe(c.lastPlayed),
				c.citizenid,
			}
	end)
end
Characters.save = save

local function from_row(row)
	local registry = Core.registry
	local c = {
		id = row.id,
		userId = row.user_id,
		citizenid = row.citizenid,
		firstname = row.firstname,
		lastname = row.lastname,
		fullname = row.firstname .. " " .. row.lastname,
		dob = row.dob,
		sex = row.sex,
		nationality = row.nationality,
		model = row.model,
		preset = row.preset,
		lastPlayed = row.last_played,
		position = row.x and row.y and row.z and { x = row.x, y = row.y, z = row.z } or nil,
		group = row.staff or registry.lowest,
		name = row.name,
		money = { cash = 0, bank = 0, dirty = 0 },
		usedAt = now(),
	}
	local ok, metadata = pcall(json.decode, row.metadata)
	c.metadata = ok and type(metadata) == "table" and metadata or {}
	-- A job missing from the config (a mistake in it, a resource that didn't start):
	-- they play as a beginner meanwhile, and have it back when it is.
	c.job = registry.jobOf(row.job, row.job_grade, row.on_duty == 1)
	if not c.job then
		c.lostJob = { name = row.job, level = row.job_grade, duty = row.on_duty == 1 }
		c.job = registry.jobOf(Config.start.job.name, Config.start.job.grade, false)
		print(`{c.fullname} ({c.citizenid}) has the job {row.job} {row.job_grade}, which doesn't exist now: kept for when it does`)
	end
	c.gang = registry.gangOf(row.gang, row.gang_grade)
	if not c.gang then
		c.lostGang = { name = row.gang, level = row.gang_grade }
		c.gang = registry.gangOf("none", 0)
	end
	return c
end

local function fetch(citizenid: string)
	local row, why = Core.db.one(
		[[SELECT c.*, u.staff, u.name FROM leonidamp_characters c JOIN leonidamp_users u ON u.id = c.user_id
			WHERE c.citizenid = ? AND c.deleted_at IS NULL]],
		{ citizenid },
		{ citizenid }
	)
	if not row then
		return nil, why or "not_found"
	end
	local c = from_row(Core.db.plain(row))
	local accounts
	accounts, why = Core.db.all("SELECT account, balance FROM leonidamp_accounts WHERE citizenid = ?", { citizenid }, { citizenid })
	if not accounts then
		return nil, why
	end
	for _, a in accounts do
		if c.money[a.account] then
			c.money[a.account] = tonumber(a.balance)
		end
	end
	local inv
	inv, why = Core.inventory.acquire("player:" .. citizenid, { label = c.fullname })
	if not inv then
		return nil, why
	end
	inv.owner = c
	c.inventory = inv
	return c
end

-- Waits. The character, or nil and why.
function Characters.acquire(citizenid: any)
	if type(citizenid) ~= "string" or #citizenid > 20 then
		return nil, "not_found"
	end
	local c = loaded[citizenid] or alive[citizenid]
	if c then
		loaded[citizenid] = c
		c.usedAt = now()
		return c
	end
	if loading[citizenid] then
		return LeonidaMP.await(function(resolve)
			table.insert(loading[citizenid], resolve)
		end)
	end
	local waiting = {}
	loading[citizenid] = waiting
	local why
	local ok, result, reason = pcall(fetch, citizenid)
	if ok then
		c, why = result, reason
	else
		print(`character {citizenid} can't be loaded: {result}`)
		why = "failed"
	end
	if c then
		loaded[citizenid], alive[citizenid] = c, c
	end
	loading[citizenid] = nil
	for _, resolve in waiting do
		resolve(c, why)
	end
	return c, why
end

function Characters.inMemory(citizenid: string)
	return loaded[citizenid]
end

-- Characters nobody plays or pays leave memory after two minutes.
function Characters.sweep()
	local t = now()
	local gone = {}
	for citizenid, c in loaded do
		if not c.source and t - c.usedAt > (Config.forgetSeconds or 120) and next(c.inventory.viewers) == nil then
			table.insert(gone, citizenid)
		end
	end
	for _, citizenid in gone do
		loaded[citizenid] = nil
		Core.inventory.drop("player:" .. citizenid)
	end
end

-- Waits. At start: where new ids go on from.
function Characters.load(): boolean
	local highest, why = Core.db.scalar("SELECT coalesce(max(id), 0) FROM leonidamp_characters")
	if why then
		return false
	end
	last_id = highest
	return true
end

-- Waits. Whether someone already goes by that name. A deleted character frees theirs.
function Characters.nameTaken(first: string, last: string)
	local n, why = Core.db.scalar(
		"SELECT count(*) FROM leonidamp_characters WHERE deleted_at IS NULL AND lower(firstname) = lower(?) AND lower(lastname) = lower(?)",
		{ first, last },
		{ "names" }
	)
	return n ~= nil and n > 0, why
end

-- Waits. A new character for a user {id, staff}; the citizen id, or nil and why.
-- The character, their money and their things are one save.
function Characters.create(user, name: string, who)
	local start = Config.start
	local citizenid
	for _ = 1, 5 do
		local code = Core.randomCode(8)
		local taken, why = Core.db.scalar("SELECT count(*) FROM leonidamp_characters WHERE citizenid = ?", { code }, { code })
		if why then
			return nil, why
		end
		if taken == 0 and not alive[code] then
			citizenid = code
			break
		end
	end
	-- Deleted ones count: else the starting money could be had again and again.
	local before, why = Core.db.scalar("SELECT count(*) FROM leonidamp_characters WHERE user_id = ?", { user.id }, { "user:" .. user.id })
	if not citizenid or why then
		return nil, why or "database"
	end
	-- From here to the end nothing waits.
	last_id += 1
	local row = {
		id = last_id,
		user_id = user.id,
		citizenid = citizenid,
		firstname = who.firstname,
		lastname = who.lastname,
		dob = who.dob,
		sex = who.sex,
		nationality = who.nationality,
		model = who.model,
		preset = who.preset,
		job = start.job.name,
		job_grade = start.job.grade,
		on_duty = Core.shared.jobs[start.job.name].defaultDuty and 1 or 0,
		gang = "none",
		gang_grade = 0,
		metadata = json.encode({ hunger = 100, thirst = 100 }),
		staff = user.staff,
		name = name,
	}
	local c = from_row(row)
	c.inventory = Core.inventory.fresh("player:" .. citizenid, { label = c.fullname, owner = c })
	Core.db.atomic(function()
		Core.db.append(
			[[INSERT INTO leonidamp_characters(id, user_id, citizenid, firstname, lastname, dob, sex, nationality, model,
				preset, job, job_grade, on_duty, gang, gang_grade, metadata, created_at)
				VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING]],
			{
				row.id,
				row.user_id,
				citizenid,
				row.firstname,
				row.lastname,
				row.dob,
				row.sex,
				row.nationality,
				Core.db.maybe(row.model),
				Core.db.maybe(row.preset),
				row.job,
				row.job_grade,
				row.on_duty,
				row.gang,
				row.gang_grade,
				row.metadata,
				os.time(),
			},
			{ citizenid, "user:" .. user.id, "names" }
		)
		if before >= Config.characters.slots then
			return
		end
		for account, amount in start.money do
			if amount > 0 then
				Core.money.add(c, account, amount, "starting money", "leonidamp_core")
			end
		end
		for _, item in start.items do
			local metadata = item.metadata
			if item.name == "idcard" then
				metadata = { name = c.fullname, dob = c.dob, citizenid = citizenid }
			end
			local ok, reason = Core.inventory.add(c.inventory, item.name, item.count or 1, metadata)
			if not ok then
				print(`config: starting item {item.name} not given: {reason}`)
			end
		end
	end)
	loaded[citizenid], alive[citizenid] = c, c
	return citizenid
end

-- Deleted by its player: nothing in memory may bring it back.
function Characters.forget(citizenid: string)
	loaded[citizenid], alive[citizenid] = nil, nil
	Core.inventory.drop("player:" .. citizenid)
end

---------------------------------------------------------------------------
-- Changes. Each returns true, or nil and why.
---------------------------------------------------------------------------

function Characters.setJob(c, name: any, level: any)
	local def = type(name) == "string" and Core.shared.jobs[name]
	if not def then
		return nil, "unknown_job"
	end
	local old = c.job
	local duty = if old.name == name then old.onDuty else def.defaultDuty
	local job = Core.registry.jobOf(name, LeonidaMP.int(level or 0, 0) or -1, duty)
	if not job then
		return nil, "unknown_grade"
	end
	c.job, c.lostJob = job, nil
	save(c)
	Characters.update(c, "job")
	if c.source then
		emit("leonidamp:jobChanged", c.source, job, old)
	end
	return true
end

-- A job or gang was added or changed while people play: those who had it have it
-- again, and the others see its new labels.
function Characters.reconsider(kind: string, name: string)
	for _, c in loaded do
		if kind == "job" then
			local lost = c.lostJob
			local level = lost and lost.name == name and lost.level or (c.job.name == name and c.job.grade.level)
			local job = level and Core.registry.jobOf(name, level, lost and lost.duty or c.job.onDuty)
			if job and not Core.same(job, c.job) then
				local old = c.job
				c.job, c.lostJob = job, nil
				Characters.update(c, "job")
				if c.source then
					emit("leonidamp:jobChanged", c.source, job, old)
				end
			end
		else
			local lost = c.lostGang
			local level = lost and lost.name == name and lost.level or (c.gang.name == name and c.gang.grade.level)
			local gang = level and Core.registry.gangOf(name, level)
			if gang and not Core.same(gang, c.gang) then
				local old = c.gang
				c.gang, c.lostGang = gang, nil
				Characters.update(c, "gang")
				if c.source then
					emit("leonidamp:gangChanged", c.source, gang, old)
				end
			end
		end
	end
end

function Characters.setDuty(c, on_duty: any)
	if c.job.onDuty == (on_duty == true) then
		return true
	end
	local job = Core.shared.jobs[c.job.name]
	if job and job.duty == false then
		return nil, "no_duty" -- always at work in that job
	end
	local old = table.clone(c.job)
	c.job.onDuty = on_duty == true
	save(c)
	Characters.update(c, "job")
	if c.source then
		emit("leonidamp:jobChanged", c.source, c.job, old)
	end
	return true
end

function Characters.setGang(c, name: any, level: any)
	if type(name) ~= "string" or not Core.shared.gangs[name] then
		return nil, "unknown_gang"
	end
	local gang = Core.registry.gangOf(name, LeonidaMP.int(level or 0, 0) or -1)
	if not gang then
		return nil, "unknown_grade"
	end
	local old = c.gang
	c.gang, c.lostGang = gang, nil
	save(c)
	Characters.update(c, "gang")
	if c.source then
		emit("leonidamp:gangChanged", c.source, gang, old)
	end
	return true
end

-- The staff group belongs to the player, not the character: every character of
-- theirs has it.
function Characters.setGroup(c, group: any)
	if type(group) ~= "string" or not Core.shared.groups[group] then
		return nil, "unknown_group"
	end
	Core.db.touch("group:" .. c.userId, function()
		return "UPDATE leonidamp_users SET staff = ? WHERE id = ?", { group, c.userId }
	end, { "user:" .. c.userId })
	Core.sessionsApi.staffChanged(c.userId, group)
	for _, other in loaded do
		if other.userId == c.userId then
			local s = other.source and Core.sessions[other.source]
			if s and s.character == other and Core.manualGroupChanged then
				Core.manualGroupChanged(other.source, s)
			else
				other.group = group
				Characters.update(other, "group")
			end
		end
	end
	return true
end

function Characters.setModel(c, model: any)
	if type(model) ~= "string" or not model:match("^%x+$") or #model > 16 then
		return nil, "unknown_model"
	end
	model = model:lower()
	if c.model ~= model then
		c.model = model
		-- Our look key belongs to the old body: the game picks a look for the new one, and
		-- the next spawn keeps it (leonidamp:spawned).
		c.preset = nil
		save(c)
		Characters.update(c, "model")
		if c.source then
			net.emit(c.source, "leonidamp:body:look", model)
		end
	end
	return true
end

function Characters.checkMeta(key: any, value: any)
	if type(key) ~= "string" or #key < 1 or #key > 60 then
		return nil, "invalid_metadata"
	end
	if type(value) == "number" and value ~= value then
		return nil, "invalid_metadata"
	end
	local ok, text = pcall(json.encode, { value })
	if not ok or #text > 16000 then
		return nil, "invalid_metadata"
	end
	return true
end

function Characters.setMeta(c, key: any, value: any)
	local ok, why = Characters.checkMeta(key, value)
	if not ok then return nil, why end
	if Core.same(c.metadata[key], value) then
		return true
	end
	c.metadata[key] = value
	save(c)
	Characters.update(c, "metadata")
	return true
end

function Characters.addMeta(c, key: any, delta: any, min: any, max: any)
	if type(delta) ~= "number" or delta ~= delta then
		return nil, "invalid_amount"
	end
	local old = tonumber(c.metadata[key]) or 0
	local value = math.clamp(old + delta, min or 0, math.max(min or 0, max or 100))
	local ok, why = Characters.setMeta(c, key, value)
	if not ok then
		return nil, why
	end
	return value
end

-- Waits. Everyone in a job, connected or not.
function Characters.members(job: any)
	if type(job) ~= "string" or not Core.shared.jobs[job] then
		return nil, "unknown_job"
	end
	local rows, why = Core.db.all(
		[[SELECT citizenid, firstname, lastname, job_grade FROM leonidamp_characters
			WHERE job = ? AND deleted_at IS NULL ORDER BY job_grade DESC, lastname LIMIT 500]],
		{ job },
		{} -- a list to look at; whoever is here is taken from memory below
	)
	if not rows then
		return nil, why
	end
	local out = {}
	for _, row in rows do
		local c = loaded[row.citizenid]
		local level = c and c.job.grade.level or row.job_grade
		local grade = Core.registry.grade(Core.shared.jobs[job].grades, level)
		if not c or c.job.name == job then
			table.insert(out, {
				citizenid = row.citizenid,
				fullname = row.firstname .. " " .. row.lastname,
				grade = level,
				gradeLabel = grade and grade.label or tostring(level),
				online = c ~= nil and c.source ~= nil,
			})
		end
	end
	return out
end
