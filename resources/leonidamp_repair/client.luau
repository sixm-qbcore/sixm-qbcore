local supported = type(car)=="table" and type(car.health)=="function" and type(car.repair)=="function"
local function inspect(operation)
    if not supported then return "old" end
    local snapshot=car.health()
    if not snapshot then return "noCar" end
    if operation=="look" then
        if snapshot.parts~=0 or snapshot.body<0.999 then return "ok" end
        return "whole"
    end
    if operation~="repair" then return "cant" end
    local fixed,errorText=car.repair()
    if fixed then return "ok" end
    if type(errorText)=="string" then
        if string.find(errorText,"not damaged",1,true) then return "whole" end
        if string.find(errorText,"Stop the car",1,true) then return "moving" end
    end
    return "cant"
end

local function reportWindows(vehicle)
    if not vehicle or vehicle~=car.model() then return false end
    local status=car.health()
    if not status then return false end
    LM.network.send("leonidamp_repair:glass",status.parts)
    return true
end

LM.network.listen("leonidamp_repair:do",function(ticket,operation)
    local code=inspect(operation)
    local after=supported and car.health()
    LM.network.send("leonidamp_repair:done",ticket,code,after and after.body,after and after.parts)
    if operation~="repair" or code~="ok" then return end
    local original=type(car.model)=="function" and car.model()
    LM.lifecycle.after(1500,function() reportWindows(original) end)
end)

if supported and type(car.model)=="function" then
    local last
    LM.lifecycle.every(2000,function()
        local vehicle=car.model()
        if vehicle==last then return end
        if not vehicle or reportWindows(vehicle) then last=vehicle end
    end)
end
