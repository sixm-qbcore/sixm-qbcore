-- Core: the framework's own table. Other resources never see it; they use the SDK.

Core = {
	version = LeonidaMP.version,
	ready = false, -- true once the database is open and up to date
	sessions = {}, -- player number -> session (server/sessions.luau)
	shared = { jobs = {}, gangs = {}, items = {}, groups = {}, config = {} },
}

function Core.debug(...)
	if Config.debug then
		print(...)
	end
end

-- Text in the server's language: L("paid", { amount = "$50" }).
function L(key: string, vars): string
	local mine = Locales[Config.locale] or Locales.en
	local text = mine[key] or Locales.en[key] or key
	if vars then
		text = text:gsub("{(%w+)}", function(name)
			return vars[name] ~= nil and tostring(vars[name]) or nil
		end)
	end
	return text
end

-- The name something of the config has in the server's language, if the language has
-- one for that very text; else as it is written there.
function Core.name(text: any)
	local mine = Locales[Config.locale]
	return text ~= nil and mine and mine.names and mine.names[text] or text
end

function Core.copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = Core.copy(v)
	end
	return out
end

function Core.same(a, b): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not Core.same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- Letters and digits nobody mistakes for one another on a screen.
local LETTERS = "ABCDEFGHJKLMNPRSTUVWXYZ"
local CLEAR = "ABCDEFGHJKLMNPRSTUVWXYZ23456789"

local function pick(set: string): string
	local i = math.random(1, #set)
	return set:sub(i, i)
end

function Core.randomCode(length: number): string
	local out = {}
	for i = 1, length do
		out[i] = pick(CLEAR)
	end
	return table.concat(out)
end

-- "AAA 000" -> "KTR 482"
function Core.randomPlate(): string
	return (Config.vehicles.plate:gsub("[A0]", function(c)
		return c == "A" and pick(LETTERS) or tostring(math.random(0, 9))
	end))
end

local run = string.format("%x%04x", os.time(), math.random(0, 0xFFFF))
local count = 0
-- An id for a line of the money journal: writing the same one twice does nothing.
function Core.uniqueId(): string
	count += 1
	return run .. "-" .. count
end

-- Text a player typed, as it may be kept: no control characters, trimmed, and
-- within the length; nil otherwise.
function Core.cleanText(text: any, min: number, max: number): string?
	if type(text) ~= "string" or #text > max * 4 then
		return nil
	end
	text = LeonidaMP.trim((text:gsub("%c", "")))
	local length = utf8.len(text)
	if not length or length < min or length > max then
		return nil
	end
	return text
end

-- A whole amount of money above zero, or nil.
function Core.amount(value: any): number?
	if type(value) ~= "number" then
		return nil
	end
	return LeonidaMP.int(value, 1, Config.money.max)
end

-- A point a script or a player gave: three finite numbers the map can hold.
function Core.point(value: any)
	if type(value) ~= "table" then
		return nil
	end
	local out = {}
	for _, axis in { "x", "y", "z" } do
		local n = value[axis]
		if type(n) ~= "number" or n ~= n or math.abs(n) >= 100000 then
			return nil
		end
		out[axis] = n
	end
	return out
end

-- A notice to a player, in the server's language.
function Core.tell(source: number?, key: string, vars, kind: string?)
	if source and source ~= 0 then
		LeonidaMP.notify(source, L(key, vars), kind)
	end
end
