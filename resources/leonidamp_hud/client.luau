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

register_command("frhud", function()
    compass.visible = not compass.visible
    if compass.visible then render() else hide() end
end, {help = "Toggle compass and detailed meters or return to the standard HUD"})
on("resource_started", render)
on("resource_stopping", hide)
set_interval(150, render)
