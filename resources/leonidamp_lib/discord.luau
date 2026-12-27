-- Server. What leonidamp_discord knows of a player, for every resource: LM.discord in lm_compat.luau comes here.
--
-- Each answer is asked for at that moment and never kept. While leonidamp_discord is absent, stopped or switched off, every
-- question is answered with no, and nothing raises an error: a right that can't be checked is a right nobody has.

local DISCORD = "leonidamp_discord"

-- `call` gives nil and why when the resource or the export isn't there.
local function ask(export: string, id: any, ...): (any, any)
	if type(id) == "string" and #id <= 10 and id:match("^%d+$") then id = tonumber(id) end
	if type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > 4294967295 then return nil, "no player" end
	local ok, value, why = pcall(call, DISCORD, export, id, ...)
	if not ok then return nil, "failed" end
	return value, why
end

local function yes(export: string)
	return function(...) return (ask(export, ...)) == true end
end
-- Only a value of this kind, else nil.
local function only(kind: string, export: string)
	return function(...)
		local value = ask(export, ...)
		return if type(value) == kind then value else nil
	end
end

local may = yes("HasDiscordPermission")
local status = only("table", "GetDiscordSyncStatus")
provide("discordIdentifier", only("string", "GetDiscordIdentifier"))
provide("discordRoles", only("table", "GetDiscordRoles"))
provide("discordPermissions", only("table", "GetDiscordPermissions"))
provide("discordStatus", status)
provide("discordHasRole", yes("HasDiscordRole"))
provide("discordHasAnyRole", yes("HasAnyDiscordRole"))
provide("discordHasAllRoles", yes("HasAllDiscordRoles"))
provide("discordIsLinked", yes("IsDiscordLinked"))
provide("discordIsMember", yes("IsDiscordMember"))
provide("discordCan", may)
provide("discordRefresh", function(id)
	local done, why = ask("RefreshDiscordRoles", id)
	if done == true then return true end
	return false, why
end)

-- A setting that names no right is the owner's mistake: said once for each resource and name.
local told = {}
local function complain(right: any)
	local owner = invoking and invoking() or "?"
	local name = tostring(right):sub(1, 80)
	local key = owner .. "\n" .. name
	if told[key] then return end
	told[key] = true
	print(`{owner}: requires = "{name}" is no right of [discord.permissions] in server.toml. It is refused to everybody`)
end

-- discordAllows(id, right, locale, name?) -> true, or false and the words that say what is missing.
-- `name`: said of that person to somebody else, without a word on why they lack it.
provide("discordAllows", function(id, right, locale, name)
	local words = Config.text[locale] or Config.text.en
	local function no(key: string)
		if name ~= nil then key = "missingOf" end
		local fields = { right = Config.rights[right] or tostring(right), name = tostring(name) }
		return false, (string.gsub(words[key] or Config.text.en[key], "{(%w+)}", fields))
	end
	if type(right) ~= "string" or not right:match("%S") then
		complain(right)
		return no("wrong")
	end
	local allowed, why = ask("HasDiscordPermission", id, right)
	if allowed == true then return true end
	if why == "unknown_permission" then
		complain(right)
		return no("wrong")
	end
	local now_ = status(id)
	if not now_ or now_.status == "off" then return no("off") end
	if now_.status == "pending" then return no("pending") end
	if now_.status == "unavailable" then return no("stale") end
	if now_.linked ~= true then return no("notLinked") end
	return no(if now_.fresh == false then "stale" else "missing")
end)
