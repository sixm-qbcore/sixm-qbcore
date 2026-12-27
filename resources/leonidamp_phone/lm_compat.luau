-- Canonical local binding. Sync with packaging/tests/bridge_audit.py --sync.
-- Each resource runs its own VM. Keep live objects, callback functions and awaits here.
local sdk = LeonidaMP
local function proxy(resourceName, names)
    local api = {}
    for _, name in names do
        local key = name
        api[key] = function(...) return call(resourceName, key, ...) end
    end
    return table.freeze(api)
end

local shared = proxy("leonidamp_lib", {"format", "boundedPair", "int", "trim", "comma",
    "money", "distance", "translate"})
local client = {"prompt", "blipKinds", "roadHud", "clearScreen", "task", "loadingScreen",
    "vitals", "voicePulse", "vehicleHud", "worldLabels", "keeperPose", "keeperAimed", "holdNumbers"}
local server = {"version", "isReady", "getPlayer", "getLeaveReason", "getPlayerByCitizenId", "getSources",
    "getItemCount", "hasPermission", "getPlaces", "holdLooks", "vehicleModels",
    "gesture", "vehicleHud", "dropsAgain", "lmstaff", "stowWeapon", "audience",
    "inventoryTab", "inventoryTabShow", "inventoryTabRemove",
    "getPlayerIdentifierByType", "getDiscordRoles", "hasDiscordRole", "hasAnyDiscordRole", "hasAllDiscordRoles",
    "isDiscordLinked", "isDiscordMember", "refreshDiscordRoles", "getDiscordPermissions", "hasDiscordPermission",
    "getDiscordSyncStatus"}

-- Local-only operations. Never serialize functions or turn mutations into public RPCs.
-- A held player object must still represent the active session.
local function playerService(names)
    if CLIENT or not sdk then return nil end
    local methods = {}
    for _, name in names do
        local key = name
        methods[key] = function(ref, ...)
            local id = if type(ref) == "table" then ref.source else ref
            local current = if type(id) == "number" then sdk.getPlayer(id) else nil
            if not current or (type(ref) == "table" and ref ~= current) then
                return nil, "inactive_character"
            end
            return current[key](current, ...)
        end
    end
    return table.freeze(methods)
end

local function localService(names)
    if not sdk then return nil end
    local methods = {}
    for _, name in names do methods[name] = sdk[name] end
    return table.freeze(methods)
end

-- Rights from Discord, server only. `ref`: a player or their number. Asked anew each time; no leonidamp_discord: no.
local discord = nil
if not CLIENT then
    local function number(ref) return if type(ref) == "table" then ref.source else ref end
    local methods = {}
    for key, export in {identifier = "discordIdentifier", roles = "discordRoles", permissions = "discordPermissions",
        status = "discordStatus", refresh = "discordRefresh"} do
        methods[key] = function(ref, ...) return call("leonidamp_lib", export, number(ref), ...) end
    end
    for key, export in {hasRole = "discordHasRole", hasAnyRole = "discordHasAnyRole", hasAllRoles = "discordHasAllRoles",
        isLinked = "discordIsLinked", isMember = "discordIsMember", can = "discordCan"} do
        methods[key] = function(ref, ...) return call("leonidamp_lib", export, number(ref), ...) == true end
    end
    -- For a setting `requires`: nil when it is unset or they have that right, else the words that say what is missing.
    -- With `name` these are about that person, for somebody else to read.
    methods.missing = function(ref, requires, name)
        if requires == nil then return nil end
        local language = if sdk then sdk.language() else "en"
        local allowed, words = call("leonidamp_lib", "discordAllows", number(ref), requires, language, name)
        if allowed == true then return nil end
        return if allowed == false and words then words else "This can't be checked right now."
    end
    -- Whether they may use this place now, by its `requires`. Ask it after the last wait, right before anything changes
    -- hands: a menu can be open for long. They are told why not, unless `quiet`.
    methods.at = function(p, place, quiet)
        local why = methods.missing(p, place and place.data and place.data.requires)
        if why and not quiet then p:notify(why, "error") end
        return why == nil
    end
    discord = table.freeze(methods)
end

-- Any place can ask for a right: /place set <number> requires <right>, or data.requires in config/places.luau.
-- `own`: the resource asks by itself, also at the start, for a place that has something to give back without the right.
local function registry(names)
    local service = localService(names)
    if CLIENT or not service then return service end
    local methods = table.clone(service)
    methods.registerPlaceType = function(kind, def, fn, own)
        return sdk.registerPlaceType(kind, def, if own then fn else fn and function(p, place, ...)
            if not discord.at(p, place) then return end
            return fn(p, place, ...)
        end)
    end
    return table.freeze(methods)
end

-- Resolve the dictionary per request so changing language never needs a reload.
local function messages(selectText, defaults)
    return function(key, fields)
        local dictionary = selectText() or defaults
        local pattern = dictionary[key] or defaults[key] or key
        if not fields or not string.find(pattern, "{", 1, true) then return pattern end
        return shared.format(pattern, fields)
    end
end

-- Keep handlers in their owning VM. The engine removes them on resource stop.
local function listen(name, callback, ...)
    return net.on(name, callback, ...)
end
local function send(...)
    return net.emit(...)
end
-- A second request needs a free frame before applying the hold again.
-- Never force another resource's engine on.
local function engineLock(channel)
    local available = type(car) == "table" and type(car.engine) == "function"
    local locked, refresh = false, false
    listen(channel .. ":hold", function(requested)
        if not available then
            if requested then send(channel .. ":old") end
            return
        end
        if requested ~= true then
            if locked then car.engine() end
            locked = false
            return
        end
        refresh = locked
        locked = true
    end)
    on("tick", function()
        if refresh then
            refresh = false
            car.engine()
        elseif locked and not car.engine(false) then
            locked = false
            car.engine()
        end
    end)
end

LM = table.freeze({
    engineLock = if CLIENT then engineLock else nil,
    messages = messages,
    network = table.freeze({ listen = listen, send = send,
        limit = function(...) return net.limit(...) end }),
    lifecycle = table.freeze({
        listen = function(...) return on(...) end,
        after = function(...) return set_timeout(...) end,
        every = function(...) return set_interval(...) end,
    }),
    players = localService({"getPlayer", "getPlayers", "getPlayerByCitizenId", "getPlayersByJob",
        "getCharacter", "nearbyPlayers", "findPlayer", "isLoaded"}),
    events = localService({"on", "thread", "wait", "await", "registerCallback", "callback",
        "registerCommand", "cooldown", "notify"}),
    registry = registry({"registerItem", "registerJob", "registerGang", "registerUsableItem",
        "registerPlaceType", "addPlace", "removePlace", "getPlaces"}),
    economy = playerService({"getMoney", "addMoney", "removeMoney", "setMoney",
        "transferMoney", "moveMoney", "getTransactions"}),
    inventory = playerService({"itemCount", "hasItem", "addItem", "removeItem", "giveItem",
        "canCarry", "getInventory", "buy", "exchange", "openStash"}),
    roles = playerService({"setJob", "setDuty", "hasJob", "setGang", "hasGang", "setGroup", "can", "isAtLeast"}),
    character = playerService({"position", "isNear", "setModel", "getMeta", "setMeta", "addMeta",
        "revive", "heal", "teleport", "kick"}),
    garage = playerService({"getVehicles", "giveVehicle", "buyVehicle"}),
    ui = playerService({"notify", "menu", "input", "confirm", "progress"}),
    vehicles = sdk and sdk.vehicles,
    society = sdk and sdk.society,
    lib = shared,
    discord = discord,
    core = proxy("leonidamp_bridge", if CLIENT then client else server),
    sdk = sdk,
    -- Never cache a character across disconnect or character selection.
    player = function(id)
        if not sdk then return nil, "SDK not loaded on this side" end
        if CLIENT then return sdk.player end
        return sdk.getPlayer(id)
    end,
    ready = function() return sdk ~= nil and (if CLIENT then sdk.isLoaded() else sdk.isReady == true) end,
    locale = function(override)
        if sdk then return sdk.language(override) end
        return override or "en"
    end,
    currency = function(n)
        local sign = sdk and sdk.shared and sdk.shared.config and sdk.shared.config.currency
        return shared.money(n, sign or "$")
    end,
})
