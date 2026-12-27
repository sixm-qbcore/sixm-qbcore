-- The audience query is read-only. All state changes stay with the core.
local function activeIds()
    return call("leonidamp_core", "getSources")
end

provide("audience", function(origin: number, radius: number)
    local ids = {origin}
    local anchor = player(origin)
    if not anchor or not anchor.pos or radius < 0 then return ids end
    local sources, reason = activeIds()
    if type(sources) ~= "table" then return nil, reason or "core unavailable" end
    local p = anchor.pos
    for _, id in sources do
        if id == origin then continue end
        local peer = player(id)
        if not peer or peer.zone ~= anchor.zone or not peer.pos then continue end
        local q = peer.pos
        local dx, dy, dz = q.x - p.x, q.y - p.y, q.z - p.z
        if math.sqrt(dx*dx + dy*dy + dz*dz) <= radius then
            table.insert(ids, id)
        end
    end
    return ids
end)

-- Discord, with the names FiveM scripts know. The answers are those of leonidamp_lib: no while leonidamp_discord is away.
for name, export in {getDiscordRoles = "discordRoles", hasDiscordRole = "discordHasRole",
    hasAnyDiscordRole = "discordHasAnyRole", hasAllDiscordRoles = "discordHasAllRoles", isDiscordLinked = "discordIsLinked",
    isDiscordMember = "discordIsMember", refreshDiscordRoles = "discordRefresh", getDiscordPermissions = "discordPermissions",
    hasDiscordPermission = "discordCan", getDiscordSyncStatus = "discordStatus"} do
    local key = export
    provide(name, function(...) return call("leonidamp_lib", key, ...) end)
end
-- As GetPlayerIdentifierByType(source, "discord"): "discord:<id>", or nil. The other kinds stay with the platform.
provide("getPlayerIdentifierByType", function(source, kind)
    if kind ~= "discord" then return nil end
    local id = call("leonidamp_lib", "discordIdentifier", tonumber(source))
    return if type(id) == "string" then "discord:" .. id else nil
end)

-- Explicit side-specific exports. No dynamic dispatch or arbitrary resource calls.
for _, name in {"version", "isReady", "getPlayer", "getLeaveReason", "getPlayerByCitizenId", "getSources",
    "getItemCount", "hasPermission", "getPlaces", "holdLooks", "vehicleModels",
    "gesture", "vehicleHud", "dropsAgain", "lmstaff", "stowWeapon",
    "inventoryTab", "inventoryTabShow", "inventoryTabRemove"} do
    local key = name
    provide(key, function(...)
        return call("leonidamp_core", key, ...)
    end)
end
