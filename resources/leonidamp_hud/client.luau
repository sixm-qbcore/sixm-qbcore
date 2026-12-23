-- The compass is sampled locally. Refresh periodically even after a UI reload.
local compass = {visible = true, last = nil, expires = 0}

local function heading()
    local owner = me()
    local entity = owner and player(owner.id)
    local degrees = entity and tonumber(entity.heading)
    if not degrees or not (math.abs(degrees) < math.huge) then return false end
    return math.floor(360.5 - (degrees % 360)) % 360
end

local function render()
    if not compass.visible or type(call) ~= "function" then return end
    local value, time = heading(), now()
    if value ~= compass.last or time >= compass.expires then
        LM.core.roadHud(true, value)
        compass.last = value
        compass.expires = time + 3
    end
end

local function hide()
    compass.last = nil
    if type(call) == "function" then LM.core.roadHud(false, false) end
end

-- Whether they bleed: leonidamp_bodycare keeps it in the character's own data. The core draws the mark by their health.
local BODY = "leonidamp_bodycare"
local bleeding, latest = false, nil
local gone = false -- leonidamp_bodycare is stopping: it still answers at that moment
local function heeds()
    if gone or type(call) ~= "function" then return false end
    local _, why = call(BODY, "leonidamp_is_it_there")
    return not (type(why) == "string" and string.find(why, "is not running", 1, true))
end
local function follow()
    local wounds, any = type(latest) == "table" and latest.wounds, false
    for _, wound in type(wounds) == "table" and wounds or {} do
        any = any or (type(wound) == "table" and wound.bleeding == true)
    end
    any = any and heeds()
    if any == bleeding then return end
    bleeding = any
    if type(call) == "function" then LM.core.vitals({bleeding = any}) end
end
LM.network.listen("leonidamp:client:load", function(data) latest = type(data) == "table" and data.metadata follow() end)
LM.network.listen("leonidamp:client:update", function(key, value) if key == "metadata" then latest = value follow() end end)
LM.network.listen("leonidamp:client:unload", function() latest = nil follow() end)
on("other_resource_started", function(name) if name == BODY then gone = false follow() end end)
on("other_resource_stopping", function(name) if name == BODY then gone = true follow() end end)

register_command("frhud", function()
    compass.visible = not compass.visible
    if compass.visible then render() else hide() end
end, {help = "Toggle compass and detailed meters or return to the standard HUD"})
on("resource_started", render)
on("resource_stopping", hide)
set_interval(150, render)
