local enabled=type(SendNUIMessage)=="function" and type(SetNuiFocus)=="function"
local current
local function release()
    if current and current.interactive then SetNuiFocus(false,false) end
    current=nil
end
local function hide()
    if not enabled then return end
    release()
    SendNUIMessage({card=false})
end
local function show(data,owned,duration,hints)
    if not enabled or type(data)~="table" then return end
    hide()
    local view={interactive=owned==true}
    current=view
    SendNUIMessage({mine=view.interactive,card=data,hints=hints})
    if view.interactive then
        SetNuiFocus(true,true)
    else
        LM.lifecycle.after(1000*(tonumber(duration) or 20),function()
            if current==view then hide() end
        end)
    end
end
LM.network.listen("leonidamp_id:card",show)
LM.network.listen("leonidamp_id:away",hide)
LM.network.listen("leonidamp:client:unload",hide)
if enabled then
    LM.lifecycle.listen("resource_started",function() SendNUIMessage({card=false}) end)
    LM.lifecycle.listen("resource_stopping",release)
    RegisterNUICallback("close",function(_,respond) respond({ok=true}) hide() end)
    RegisterNUICallback("ready",function(_,respond) respond({ok=true}) LM.network.send("leonidamp_id:hello") end)
end
