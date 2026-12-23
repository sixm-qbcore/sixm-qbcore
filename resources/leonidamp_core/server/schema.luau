-- The tables, and how an older database becomes a newer one. Never change a step
-- that was released: add one at the end.

local STEPS = {
	{
		[[CREATE TABLE leonidamp_users(
			id INTEGER PRIMARY KEY,
			license TEXT NOT NULL UNIQUE,
			name TEXT NOT NULL,
			staff TEXT NOT NULL DEFAULT 'user',
			created_at INTEGER NOT NULL,
			last_seen INTEGER NOT NULL)]],
		[[CREATE TABLE leonidamp_characters(
			id INTEGER PRIMARY KEY,
			user_id INTEGER NOT NULL,
			citizenid TEXT NOT NULL UNIQUE,
			firstname TEXT NOT NULL,
			lastname TEXT NOT NULL,
			dob TEXT NOT NULL,
			sex TEXT NOT NULL,
			nationality TEXT NOT NULL,
			model TEXT,
			job TEXT NOT NULL,
			job_grade INTEGER NOT NULL,
			on_duty INTEGER NOT NULL,
			gang TEXT NOT NULL,
			gang_grade INTEGER NOT NULL,
			x REAL, y REAL, z REAL,
			metadata TEXT NOT NULL,
			created_at INTEGER NOT NULL,
			last_played INTEGER,
			deleted_at INTEGER)]],
		"CREATE INDEX leonidamp_characters_user ON leonidamp_characters(user_id)",
		"CREATE INDEX leonidamp_characters_job ON leonidamp_characters(job)",
		"CREATE INDEX leonidamp_characters_gang ON leonidamp_characters(gang)",
		[[CREATE TABLE leonidamp_accounts(
			citizenid TEXT NOT NULL,
			account TEXT NOT NULL,
			balance INTEGER NOT NULL CHECK(balance >= 0),
			PRIMARY KEY(citizenid, account))]],
		[[CREATE TABLE leonidamp_transactions(
			id TEXT PRIMARY KEY,
			holder TEXT NOT NULL,
			account TEXT NOT NULL,
			delta INTEGER NOT NULL,
			balance INTEGER NOT NULL,
			reason TEXT NOT NULL,
			source TEXT NOT NULL,
			at INTEGER NOT NULL)]],
		"CREATE INDEX leonidamp_transactions_holder ON leonidamp_transactions(holder, at)",
		"CREATE INDEX leonidamp_transactions_at ON leonidamp_transactions(at)",
		[[CREATE TABLE leonidamp_inventories(
			id TEXT PRIMARY KEY,
			items TEXT NOT NULL,
			updated_at INTEGER NOT NULL)]],
		[[CREATE TABLE leonidamp_vehicles(
			id INTEGER PRIMARY KEY,
			plate TEXT NOT NULL UNIQUE,
			citizenid TEXT NOT NULL,
			model TEXT NOT NULL,
			label TEXT NOT NULL,
			garage TEXT NOT NULL,
			state TEXT NOT NULL CHECK(state IN ('stored', 'out', 'impound')),
			fee INTEGER NOT NULL DEFAULT 0,
			note TEXT,
			created_at INTEGER NOT NULL)]],
		"CREATE INDEX leonidamp_vehicles_owner ON leonidamp_vehicles(citizenid)",
		[[CREATE TABLE leonidamp_places(
			id INTEGER PRIMARY KEY,
			type TEXT NOT NULL,
			name TEXT NOT NULL,
			label TEXT NOT NULL,
			x REAL NOT NULL, y REAL NOT NULL, z REAL NOT NULL,
			heading REAL NOT NULL DEFAULT 0,
			data TEXT NOT NULL,
			created_at INTEGER NOT NULL,
			UNIQUE(type, name))]],
		[[CREATE TABLE leonidamp_societies(
			name TEXT PRIMARY KEY,
			balance INTEGER NOT NULL CHECK(balance >= 0))]],
	},
	{
		"ALTER TABLE leonidamp_vehicles ADD COLUMN looks TEXT",
	},
	-- The key of the look the game made the character's model with: the same clothes and face again.
	{
		"ALTER TABLE leonidamp_characters ADD COLUMN preset TEXT",
	},
	-- The way each owned vehicle has gone, in metres.
	{
		"ALTER TABLE leonidamp_vehicles ADD COLUMN odometer REAL NOT NULL DEFAULT 0",
	},
	-- Step 5. Keep the original account and journal intact if a merge
	-- exceeds the configured limit or a place cannot be decoded.
	{
		"UPDATE leonidamp_characters SET job = 'cardealer' WHERE job = 'dealer'",
		[[INSERT INTO leonidamp_societies(name, balance)
			SELECT 'cardealer', balance FROM leonidamp_societies WHERE name = 'dealer'
			ON CONFLICT(name) DO UPDATE SET balance = leonidamp_societies.balance + excluded.balance]],
		"DELETE FROM leonidamp_societies WHERE name = 'dealer'",
		"UPDATE leonidamp_transactions SET holder = 'society:cardealer' WHERE holder = 'society:dealer'",
		-- Only the two top-level references are job identifiers. Preserve
		-- labels, custom nested data, place names and unrelated strings.
		if Core.db.postgres then
			[[UPDATE leonidamp_places SET data = jsonb_set(data::jsonb, '{job}', '"cardealer"')::text
				WHERE data::jsonb ->> 'job' = 'dealer']]
		else
			[[UPDATE leonidamp_places SET data = json_set(data, '$.job', 'cardealer')
				WHERE json_extract(data, '$.job') = 'dealer']],
		if Core.db.postgres then
			[[UPDATE leonidamp_places SET data = jsonb_set(data::jsonb, '{company}', '"cardealer"')::text
				WHERE data::jsonb ->> 'company' = 'dealer']]
		else
			[[UPDATE leonidamp_places SET data = json_set(data, '$.company', 'cardealer')
				WHERE json_extract(data, '$.company') = 'dealer']],
	},
	-- Step 6. Build the name mapping once, inside this transaction. For
	-- each clash there is a repeated name, hence at least one free decimal
	-- name among 1..N where N counts all three kinds, including repeats.
	{
		[[CREATE TABLE leonidamp_schema6_moves AS
			WITH points AS (
				SELECT id, name, type, x, y, z FROM leonidamp_places
				WHERE type IN ('garage','dealerdelivery','vehiclespawn')
			), numbers AS (
				SELECT ROW_NUMBER() OVER (ORDER BY id) AS n FROM points
			), available AS (
				SELECT CAST(n AS TEXT) AS fresh, ROW_NUMBER() OVER (ORDER BY n) AS ordinal
				FROM numbers WHERE CAST(n AS TEXT) NOT IN (SELECT name FROM points)
			), conflicts AS (
				SELECT d.id AS delivery, d.name AS original,
					ROW_NUMBER() OVER (ORDER BY d.id) AS ordinal,
					CASE WHEN (s.x-d.x)*(s.x-d.x)+(s.y-d.y)*(s.y-d.y)+(s.z-d.z)*(s.z-d.z)
						< (s.x-g.x)*(s.x-g.x)+(s.y-g.y)*(s.y-g.y)+(s.z-g.z)*(s.z-g.z)
						THEN s.id END AS spawn
				FROM points d JOIN points g ON g.name = d.name AND g.type = 'garage'
				LEFT JOIN points s ON s.name = d.name AND s.type = 'vehiclespawn'
				WHERE d.type = 'dealerdelivery'
			)
			SELECT delivery, original, spawn, fresh FROM conflicts JOIN available USING (ordinal)]],
		[[UPDATE leonidamp_vehicles SET garage = m.fresh FROM leonidamp_schema6_moves m
			WHERE garage = m.original]],
		[[UPDATE leonidamp_places SET name = m.fresh FROM leonidamp_schema6_moves m
			WHERE id = m.spawn OR id = m.delivery]],
		"UPDATE leonidamp_places SET type = 'garage' WHERE type = 'dealerdelivery'",
		"DROP TABLE leonidamp_schema6_moves",
	},
}

-- The steps are written for SQLite. On PostgreSQL its names for whole numbers and
-- fractions are too small, and the journal numbers its lines in a column of its own.
local function for_this(sql: string): string
	if not Core.db.postgres then
		return sql
	end
	sql = sql:gsub("INTEGER", "BIGINT"):gsub("REAL", "DOUBLE PRECISION")
	return (sql:gsub("(CREATE TABLE leonidamp_transactions%()", "%1seq BIGINT GENERATED ALWAYS AS IDENTITY, "))
end

local function dealerReady()
	if Config.jobs.dealer then
		print("database: merge the dealer job configuration into cardealer before upgrading")
		return false
	end
	for _, place in Config.places do
		local data = place.data
		if type(data) == "table" and (data.job == "dealer" or data.company == "dealer") then
			print("database: update the dealer reference in config/places.luau before upgrading")
			return false
		end
	end
	local total, reason = db.scalar.await([[SELECT CAST(COALESCE(SUM(balance), 0) AS BIGINT)
		FROM leonidamp_societies WHERE name IN ('dealer','cardealer')]])
	if reason or not LeonidaMP.int(total, 0, Config.money.max) then
		print("database: check dealer and cardealer balances against the money limit before upgrading")
		return false
	end
	return true
end

-- Waits. True when the database is ready to use.
function Core.migrate(): boolean
	local _, reason = db.run.await("CREATE TABLE IF NOT EXISTS leonidamp_meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)")
	if reason then
		print("database: can't open it: " .. tostring(reason))
		return false
	end
	local found
	found, reason = db.scalar.await("SELECT value FROM leonidamp_meta WHERE key = 'schema'")
	if reason then
		print("database: " .. tostring(reason))
		return false
	end
	local version = tonumber(found) or 0
	for _, place in Config.places do
		if place.type == "dealerdelivery" then
			print("database: change dealerdelivery to garage in config/places.luau and verify the spawn name")
			return false
		end
	end
	if version > #STEPS then
		print(`database: made by a newer leonidamp_core (schema {version}, this one knows {#STEPS}). Update leonidamp_core.`)
		return false
	end
	-- What the last run couldn't save goes in first, into the tables it was written for.
	if not Core.db.recover() then
		return false
	end
	Core.db.recovered()
	for step = version + 1, #STEPS do
		if step == 5 and not dealerReady() then return false end
		local list = {}
		for i, sql in STEPS[step] do
			list[i] = for_this(sql)
		end
		table.insert(list, {
			query = "INSERT INTO leonidamp_meta(key, value) VALUES('schema', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
			values = { tostring(step) },
		})
		local ok
		ok, reason = db.transaction.await(list)
		if not ok then
			print(`database: step {step} failed, nothing was changed: {reason}`)
			return false
		end
		print(`database: now at schema {step}`)
	end
	return true
end

-- Small settings admins change in game (the spawn point).
function Core.setSetting(key: string, value)
	Core.db.touch("meta:" .. key, function()
		return "INSERT INTO leonidamp_meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
			{ "set:" .. key, json.encode({ value = value }) }
	end)
end

function Core.getSetting(key: string)
	local text = Core.db.scalar("SELECT value FROM leonidamp_meta WHERE key = ?", { "set:" .. key })
	return type(text) == "string" and json.decode(text).value or nil
end
