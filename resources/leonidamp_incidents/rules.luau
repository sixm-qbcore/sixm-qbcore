-- What makes a valid incident, and how many a resource may raise. No player, no network: tested by themselves.
Rules = {}

-- One line of plain text of at most `most` characters, or nil. A letter is never cut in half.
function Rules.line(value, most)
	if type(value) ~= "string" or #value > 4000 or not utf8.len(value) then return nil end
	local text = value:gsub("%c", " "):match("^%s*(.-)%s*$")
	if text == "" then return nil end
	local past = utf8.offset(text, most + 1)
	return past and text:sub(1, past - 1) or text
end

local function within(value, default, low, high)
	if value == nil then return default end
	if type(value) ~= "number" or value ~= value then return nil end
	return math.clamp(value, low, high)
end

local function coordinate(value)
	return type(value) == "number" and value == value and math.abs(value) <= 100000
end

-- The set of jobs, or nil: each has to be one the owner allows.
local function audience(list, allowed)
	if type(list) ~= "table" or #list == 0 or #list > 16 then return nil end
	local set = {}
	for at, job in list do
		if type(at) ~= "number" or type(job) ~= "string" or not table.find(allowed, job) then return nil end
		set[job] = true
	end
	return set
end

-- The incident as it will be kept, or nil and why.
function Rules.incident(def, config)
	if type(def) ~= "table" then return nil, "invalid_alert" end
	local title = Rules.line(def.title, 60)
	if not title or (def.kind ~= nil and type(def.kind) ~= "string") then return nil, "invalid_alert" end
	if not (coordinate(def.x) and coordinate(def.y) and coordinate(def.z)) then return nil, "invalid_place" end
	local look = config.kinds[def.kind or "default"] or config.kinds.default
	local jobs = audience(if def.jobs == nil then look.jobs else def.jobs, config.jobs)
	if not jobs then return nil, "unknown_job" end
	local radius = within(def.radius, look.radius or config.radius, 0, 500)
	local seconds = within(def.expires, config.expires, 5, 3600)
	if not radius or not seconds then return nil, "invalid_alert" end
	if def.except ~= nil and type(def.except) ~= "number" then return nil, "invalid_alert" end
	if def.text ~= nil and type(def.text) ~= "string" then return nil, "invalid_alert" end
	local from
	if def.from ~= nil then
		if type(def.from) ~= "table" or type(def.from.id) ~= "number" then return nil, "invalid_alert" end
		from = { name = Rules.line(def.from.name, 60), id = def.from.id }
		if not from.name then return nil, "invalid_alert" end
	end
	return {
		title = title,
		place = Rules.line(def.place, 60),
		text = Rules.line(def.text, 150),
		from = from,
		kind = if def.kind and config.kinds[def.kind] then def.kind else "default",
		jobs = jobs,
		x = def.x, y = def.y, z = def.z,
		radius = radius,
		seconds = seconds,
		icon = look.icon,
		colour = look.colour,
	}
end

-- Title and full text in one line. A title that already begins the text ("Jo Reed: help, there") is completed by it.
function Rules.headline(incident)
	local title, text = incident.title, incident.text
	if not text then return title end
	for at = 1, #title do
		if (at == 1 or title:sub(at - 1, at - 1) == " ") and text:sub(1, #title - at + 1) == title:sub(at) then
			return title:sub(1, at - 1) .. text
		end
	end
	return title:find(text, 1, true) and title or title .. ": " .. text
end

-- Whether this job, as the core knows it now, gets it.
function Rules.hears(job, incident)
	return job ~= nil and job.onDuty == true
		and (incident.jobs[job.type or ""] == true or incident.jobs[job.name or ""] == true)
end

-- A sliding window: true while fewer than `most` came in the last `seconds`.
function Rules.window(most, seconds)
	local seen = {}
	return function(who, at)
		local mine, kept = seen[who] or {}, {}
		for _, t in mine do
			if at - t < seconds then table.insert(kept, t) end
		end
		seen[who] = kept
		if #kept >= most then return false end
		table.insert(kept, at)
		return true
	end
end
