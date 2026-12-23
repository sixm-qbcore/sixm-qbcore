-- What both sides know: how a thing is described, what it is on, and who may use Focus at all.

Focus = {}

-- How near the line of sight the game counts a thing, and so how much is added to a distance for its size (metres).
Focus.SIZE = { npc = 0.6, player = 0.6, model = 0.6, vehicle = 1.8 }
local KINDS = { zone = true, model = true, vehicle = true, player = true, npc = true }
local MOST_OPTIONS = 12

local function finite(n: any, most: number): boolean
	return type(n) == "number" and n == n and math.abs(n) <= most
end
function Focus.whole(n: any): boolean
	return finite(n, 9007199254740991) and n >= 0 and n % 1 == 0
end
local whole = Focus.whole

local function name(value: any, most: number): boolean
	return type(value) == "string" and #value <= most and value:match("^[%w_%-:%.]+$") ~= nil
end
Focus.isName = name

-- Words without line breaks, `most` letters at most. Nil when it is not that.
local function words(value: any, most: number): string?
	if type(value) ~= "string" or #value > most * 4 then
		return nil
	end
	value = value:gsub("%c", " ")
	local length = utf8.len(value)
	return if length and length <= most and value:match("%S") then value else nil
end

-- Cut to `most` letters, or nil for no words at all.
function Focus.short(text: any, most: number): string?
	local cut = type(text) == "string" and utf8.len(text) and utf8.offset(text, most + 1)
	return words(if cut then text:sub(1, cut - 1) else text, most)
end

function Focus.point(at: any, most: number?)
	if type(at) ~= "table" then
		return nil
	end
	for _, axis in { "x", "y", "z" } do
		if not finite(at[axis], most or 100000) then
			return nil
		end
	end
	return { x = at.x, y = at.y, z = at.z }
end

function Focus.gap(a, b): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- A list of player numbers, or one, as a set. Nil: everybody. False: not that.
function Focus.players(list: any)
	if list == nil then
		return nil
	elseif type(list) == "number" then
		list = { list }
	elseif type(list) ~= "table" then
		return false
	end
	local out = {}
	for _, id in list do
		if not whole(id) then
			return false
		end
		out[id] = true
	end
	return out
end

local function options_of(list: any)
	if type(list) ~= "table" or #list < 1 or #list > MOST_OPTIONS then
		return nil, "bad_options"
	end
	local out, seen = {}, {}
	for i, o in ipairs(list) do
		if type(o) ~= "table" or not name(o.id, 48) or seen[o.id] then
			return nil, "bad_options"
		end
		seen[o.id] = true
		local label = words(o.label, 60)
		if not label then
			return nil, "bad_label"
		elseif o.icon ~= nil and not name(o.icon, 24) then
			return nil, "bad_icon"
		elseif o.description ~= nil and not words(o.description, 120) then
			return nil, "bad_description"
		elseif o.when ~= nil and type(o.when) ~= "function" then
			return nil, "bad_when"
		end
		out[i] = { id = o.id, label = label, icon = o.icon, description = words(o.description, 120), when = o.when }
	end
	return out
end

-- Reads what a resource gave to `add`. The thing, or nil and why.
function Focus.read(spec: any)
	if type(spec) ~= "table" then
		return nil, "bad_spec"
	elseif not name(spec.id, 64) then
		return nil, "bad_id"
	elseif not KINDS[spec.kind] then
		return nil, "bad_kind"
	end
	local row = { id = spec.id, kind = spec.kind, data = spec.data, handler = spec.handler }
	if row.kind == "zone" then
		row.at, row.radius = Focus.point(spec.at), if spec.radius == nil then 1 else spec.radius
		if not row.at or not finite(row.radius, 50) or row.radius <= 0 then
			return nil, "bad_place"
		end
	elseif row.kind == "model" then
		local model = type(spec.model) == "string" and spec.model:lower():gsub("^0x", "") or ""
		if #model > 16 or not model:match("^%x+$") or model:match("^0+$") then
			return nil, "bad_model"
		end
		row.model = string.rep("0", 16 - #model) .. model
		-- Where such objects stand, for a script that knows: then the word of a player's game is not enough.
		if spec.places ~= nil then
			if type(spec.places) ~= "table" or #spec.places < 1 or #spec.places > 512 then
				return nil, "bad_places"
			end
			row.places = {}
			for i, at in ipairs(spec.places) do
				row.places[i] = Focus.point(at)
				if not row.places[i] then
					return nil, "bad_places"
				end
			end
		end
	else
		-- Without a number: every vehicle, everybody else. A person of the server is always one of them.
		local which = spec[row.kind]
		if which == true and row.kind ~= "npc" then
			which = nil
		end
		if (which == nil and row.kind == "npc") or (which ~= nil and not whole(which)) then
			return nil, "bad_target"
		end
		row[row.kind] = which
	end
	row.distance = if spec.distance == nil then 2.5 else spec.distance
	if not finite(row.distance, 10) or row.distance < 0.5 then
		return nil, "bad_distance"
	end
	row.title = words(spec.title, 40)
	if spec.title ~= nil and not row.title then
		return nil, "bad_title"
	elseif spec.bucket ~= nil and not whole(spec.bucket) then
		return nil, "bad_bucket"
	elseif type(spec.handler) ~= "function" then
		return nil, "bad_handler"
	end
	row.bucket = spec.bucket
	row.players = Focus.players(spec.players)
	if row.players == false then
		return nil, "bad_players"
	end
	local why
	row.options, why = options_of(spec.options)
	if not row.options then
		return nil, why
	end
	return row
end

-- What a player's game is told of it, in one text: the same again is no news.
function Focus.mark(row): string
	local parts = { row.kind, row.title or "", row.distance, row.bucket or "", row.model or row.npc or row.vehicle or row.player or "" }
	if row.at then
		for _, v in { row.at.x, row.at.y, row.at.z, row.radius } do table.insert(parts, v) end
	end
	for _, at in row.places or {} do
		for _, v in { at.x, at.y, at.z } do table.insert(parts, v) end
	end
	for _, o in row.options do
		for _, v in { o.id, o.label, o.icon or "", o.description or "", if o.when then "?" else "" } do table.insert(parts, v) end
	end
	return table.concat(parts, "\n")
end

function Focus.size(row): number
	return row.radius or Focus.SIZE[row.kind]
end

function Focus.option(row, id: any)
	for _, o in row.options do
		if o.id == id then
			return o
		end
	end
	return nil
end

-- What keeps somebody from using Focus: "down", "cuffed", "jailed", or nil.
function Focus.blocked(metadata): string?
	if type(metadata) ~= "table" then
		return "down"
	elseif metadata.isDead and not Config.allow.down then
		return "down"
	elseif metadata.cuffed and not Config.allow.cuffed then
		return "cuffed"
	elseif metadata.leonidamp_jail and not Config.allow.jailed then
		return "jailed"
	end
	return nil
end

-- The built-in lines that enter a command of their owner, with the citizen id of the person looked at. The server says
-- the line; the words of the command are only ever these.
Focus.COMMANDS = {
	givecash = "givecash", untie = "untie", cuff = "cuff", uncuff = "uncuff", search = "search", fine = "fine", lead = "lead",
	putin = "putin", takeout = "takeout", licence = "licence", rescue = "rescue", treat = "treat",
}

function Focus.dictionary()
	return Config.text[LM.locale(Config.locale)] or Config.text.en
end
Focus.word = LM.messages(Focus.dictionary, Config.text.en)
