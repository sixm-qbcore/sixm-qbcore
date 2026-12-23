if type(SetNuiFocus)~="function" or type(RegisterNUICallback)~="function" or type(SendNUIMessage)~="function" then return end
local current
-- Kept from the game while a table is open. The page hears the controller from the platform itself: while a page has the
-- focus no button is told to a script.
local keys={"a","b","x","y","up","down","left","right","lb","rb"}
local function hud(active)
    if type(call)=="function" then LM.core.clearScreen("leonidamp_casino",active) end
end
local function switch(id)
    current=id
    local active=id~=nil
    hud(active)
    SetNuiFocus(active,active)
    if type(input.hide_pad)=="function" then
        for _,k in keys do pcall(input.hide_pad,k,active) end
    end
end
local function hide()
    if current then switch(nil) end
    SendNUIMessage({close=true})
end
LM.lifecycle.every(1000,function() if current then hud(true) end end)
LM.network.listen("leonidamp_casino:page",function(data)
    if type(data)~="table" then return hide() end
    if not data.open then
        if current then SendNUIMessage(data) end
    elseif type(data.open)=="table" and type(data.open.id)=="string" then
        SendNUIMessage(data)
        switch(data.open.id)
    end
end)
RegisterNUICallback("do",function(msg,reply)
    reply({ok=true})
    if current and type(msg)=="table" and current==msg.id and type(msg.what)=="string" then
        LM.network.send("leonidamp_casino:do",current,msg.what,msg.a,msg.b)
        if msg.what=="leave" then hide() end
    end
end)
RegisterNUICallback("ready",function(_,reply)
    reply({ok=true})
    LM.network.send("leonidamp_casino:ready")
end)
LM.lifecycle.every(700,function()
    if not current or type(IsNuiFocused)~="function" or IsNuiFocused() then return end
    if type(input.overlay_busy)=="function" and input.overlay_busy() then return end
    SetNuiFocus(true,true)
end)
LM.lifecycle.listen("resource_stopping",hide)
LM.events.on("playerUnloaded",hide)
LM.lifecycle.listen("resource_started",function() SendNUIMessage({close=true}) end)
