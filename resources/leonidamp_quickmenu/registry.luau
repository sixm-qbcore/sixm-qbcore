-- The lines of both menus, and who may use them. Other resources add theirs with
--     call("leonidamp_quickmenu", "register", { id = "herbs", label = "Pick herbs", target = { resource = resource, export = "pick" } })
-- `call` doesn't say who asks, so a line may only lead to an export of the resource that owns it, and that one must run.

Registry = {}

local entries, count = {}, 0
local MENUS = { actions = true, job = true }

local function is_name(value: any, most: number): boolean
	return type(value) == "string" and #value <= most and value:match("^[%w_%-]+$") ~= nil
end

-- A call for something nobody provides: the reason says whether the resource runs.
function Registry.running(name: string): boolean
	local _, why = call(name, "leonidamp_is_it_there")
	return not (type(why) == "string" and why:find("is not running", 1, true))
end

local function text(value: any, most: number): string?
	if type(value) ~= "string" or #value > most * 4 then
		return nil
	end
	value = value:gsub("%c", " ")
	local length = utf8.len(value)
	return length and length <= most and value:match("%S") and value or nil
end

local function whole(value: any, least: number, most: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= least and value <= most
end

-- {"police"} -> {police = true}; nil for none, false when it is wrong.
local function set(list: any)
	if list == nil then
		return nil
	end
	if type(list) == "string" then
		list = { list }
	end
	if type(list) ~= "table" then
		return false
	end
	local out, n = {}, 0
	for i, name in list do
		if type(i) ~= "number" or not is_name(name, 48) then
			return false
		end
		n += 1
		out[name] = true
	end
	return n > 0 and n <= 32 and out or false
end

local function forget(id: string)
	if entries[id] then
		entries[id] = nil
		count -= 1
	end
end

-- True, or false and why: "bad_id", "bad_label", "bad_icon", "bad_menu", "bad_jobs", "bad_grade", "bad_duty",
-- "bad_order", "bad_target", "bad_owner", "not_running", "taken", "full".
function Registry.add(def: any)
	if type(def) ~= "table" or not is_name(def.id, 48) then
		return false, "bad_id"
	end
	local menu, target = def.menu or "actions", def.target
	local label = text(def.label, 60)
	if not label then
		return false, "bad_label"
	elseif def.icon ~= nil and not is_name(def.icon, 24) then
		return false, "bad_icon"
	elseif not MENUS[menu] then
		return false, "bad_menu"
	elseif def.minGrade ~= nil and not whole(def.minGrade, 0, 100) then
		return false, "bad_grade"
	elseif def.duty ~= nil and type(def.duty) ~= "boolean" then
		return false, "bad_duty"
	elseif def.order ~= nil and not whole(def.order, -1000, 1000) then
		return false, "bad_order"
	elseif type(target) ~= "table" or not is_name(target.resource, 48)
		or type(target.export) ~= "string" or #target.export > 64 or not target.export:match("^[%w_%.%-]+$") then
		return false, "bad_target"
	elseif def.owner ~= nil and def.owner ~= target.resource then
		return false, "bad_owner"
	end
	local jobs, types = set(def.jobs), set(def.jobTypes)
	if jobs == false or types == false then
		return false, "bad_jobs"
	end
	local owner, old = target.resource, entries[def.id]
	if owner == resource then
		return false, "bad_owner"
	elseif not Registry.running(owner) then
		return false, "not_running"
	elseif old and old.owner ~= owner then
		return false, "taken"
	end
	if not old then
		local mine = 0
		for _, entry in entries do
			mine += entry.owner == owner and 1 or 0
		end
		if mine >= Config.mostPerResource or count >= Config.most then
			return false, "full"
		end
		count += 1
	end
	entries[def.id] = {
		id = def.id, label = label, icon = def.icon or "star", menu = menu, owner = owner,
		jobs = jobs, types = types, minGrade = def.minGrade or 0,
		-- A line of the job menu is for people at work unless it says otherwise.
		duty = if def.duty == nil then menu == "job" else def.duty,
		order = def.order or 50, target = { resource = owner, export = target.export },
	}
	return true
end

-- The owner's name goes with it, as nobody else can tell who asks.
function Registry.remove(id: any, owner: any)
	local entry = type(id) == "string" and entries[id]
	if not entry then
		return false, "unknown"
	elseif entry.owner ~= owner then
		return false, "bad_owner"
	end
	forget(id)
	return true
end

function Registry.dropOwner(owner: string)
	for id, entry in table.clone(entries) do
		if entry.owner == owner then
			forget(id)
		end
	end
end

-- Whether this person's job lets them use a line now. Being down or tied up is asked apart.
function Registry.suits(entry, job): boolean
	if entry.jobs and not entry.jobs[job.name] then
		return false
	elseif entry.types and not entry.types[job.type or ""] then
		return false
	elseif entry.menu == "job" and job.name == "unemployed" then
		return false
	end
	return job.grade.level >= entry.minGrade and (not entry.duty or job.onDuty == true)
end

function Registry.get(id: string)
	return entries[id]
end

function Registry.all()
	return entries
end
