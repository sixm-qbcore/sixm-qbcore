-- LeonidaMP Staff. Keep the resource licence and attribution with this client.
local prefix="leonidamp:staff:"
local net,life=LM.network,LM.lifecycle
local visible,sequence=false,0
local pending,flags={},{noclip=false,godmode=false}
local function signal(k,fn) net.listen(prefix..k,fn) end
local function render(k,payload) SendNUIMessage({action=k,data=payload}) end
local function focus(on) SetNuiFocus(on,on) end
local function dismiss()
    visible=false
    focus(false)
    render("close")
end
local function fail(message) return {ok=false,message=message} end
local function complete(n,r)
    local reply=pending[n]
    if reply then pending[n]=nil reply(r) end
end
signal("reply",complete)
local function request(channel,key,args,reply)
    sequence+=1
    local n=sequence
    pending[n]=reply
    net.send(prefix..channel,n,key,args or {})
    if channel=="call" then life.after(15000,function() complete(n,fail("The server didn't answer.")) end) end
end
-- After a fault in a long flight the platform can stop moving people: noclip still says it is on and holds them in the
-- air. So: a key that flies them held for a while, and nothing moved. Only Space and Ctrl count, which are the same on
-- every keyboard. A step into a part of the world that still loads takes up to three seconds.
local STUCK=6
local held,look -- since when and where, and when to look again
local function pushing()
    if type(input)~="table" or type(input.down)~="function" then return false end
    if type(input.overlay_busy)=="function" and input.overlay_busy() then return false end
    if type(IsNuiFocused)=="function" and IsNuiFocused() then return false end
    return input.down("space")==true or input.down("ctrl")==true
end
local function watchNoclip()
    local t=now()
    if look and t<look then return end
    look=t+0.25
    local self=me()
    local entity=self and player(self.id)
    local at=entity and entity.pos
    if not at or not pushing() then held=nil return end
    if held then
        local x,y,z=at.x-held.x,at.y-held.y,at.z-held.z
        if x*x+y*y+z*z>0.25 then held=nil end
    end
    if not held then held={t=t,x=at.x,y=at.y,z=at.z} return end
    if t-held.t<STUCK then return end
    held=nil
    flags.noclip=false
    noclip.set(false)
    ui.notify("Noclip was stuck, so it is off. /noclip turns it on again.",6000)
    net.send(prefix.."noclipped",false,"stuck")
    render("tools",table.clone(flags))
end
local tools={}
function tools.noclip(task,r)
    flags.noclip=task.on==true
    noclip.set(flags.noclip)
    r.data.on=flags.noclip
end
function tools.godmode(task,r)
    flags.godmode=task.on==true
    ped.set({invincible=flags.godmode})
    r.data.on=flags.godmode
end
function tools.waypoint(_,r)
    local x,y,z=waypoint()
    if not x then r.ok=false r.message="Set a waypoint on your map first." return end
    teleport.to(x,y,z or 300,true)
    r.message="Going to your waypoint."
end
function tools.coords(task,r)
    if not task.z then teleport.to(task.x,task.y,300,true)
    else teleport.to(task.x,task.y,task.z,false,{direct=true}) end
    r.message="On your way."
end
function tools.spectate(task,r)
    execute(task.target and "spectate #"..tostring(task.target) or "spectate")
    r.message=task.target and "Spectating. Open the panel again and press Spectate on yourself or /spectate to stop." or "Stopped spectating."
end
local function apply(r)
    if type(r)~="table" or type(r.data)~="table" then return end
    local task=r.data.run
    if type(task)~="table" then return end
    if tools[task.kind] then tools[task.kind](task,r) end
    r.data.run=nil
end
signal("ran",function(r)
    if type(r)~="table" then return end
    apply(r)
    if r.message then pcall(ui.notify,(r.ok and "" or "LeonidaMP Staff: ")..tostring(r.message),4000) end
end)
signal("fw",function(op,value)
    if op=="heal" then pcall(health.set,100000)
    elseif op=="revive" then pcall(health.revive)
    elseif op=="repair" then
        local ok,repaired,why=pcall(car.repair)
        if ok and repaired==false and why then pcall(ui.notify,"Repair: "..tostring(why),3000) end
    elseif op=="freeze" then
        local locked=value==true
        pcall(ped.set,{frozen=locked})
        pcall(ui.notify,locked and "Staff froze you." or "Staff let you go.",3000)
    elseif op=="tp" and type(value)=="table" and tonumber(value.x) then
        pcall(teleport.to,value.x,value.y,value.z,true,{direct=true})
    end
end)
signal("slap",function()
    local angle=math.rad(math.random(0,359))
    ped.ragdoll(1600,{push={x=7*math.cos(angle),y=7*math.sin(angle),z=4}})
end)
signal("noclip",function()
    local previous=flags.noclip
    if type(noclip.on)=="function" then previous=noclip.on()==true end
    flags.noclip=not previous
    noclip.set(flags.noclip)
    ui.notify(previous and "Noclip off." or "Noclip on: W A S D, Space up, Ctrl down, Shift faster. /noclip again to stop.",3500)
    net.send(prefix.."noclipped",flags.noclip)
    render("tools",table.clone(flags))
end)
-- After build 196 (noclip.luau). They hold for whoever turns noclip on in this game, until this resource stops.
if type(noclip)=="table" and type(noclip.set_speeds)=="function" then
    local ok,why=pcall(noclip.set_speeds,FlightSpeeds)
    if not ok then print("noclip.luau: "..tostring(why)) end
end
signal("revoked",function()
    local cancelled=pending
    pending={}
    for _,reply in cancelled do pcall(reply,fail("Access changed.")) end
    if visible then dismiss() end
    if flags.noclip then noclip.set(false) end
    if flags.godmode then ped.set(nil) end
    flags.noclip,flags.godmode=false,false
end)
signal("open",function(payload)
    if type(payload)~="table" then return end
    payload.tools=flags
    visible=true
    render("open",payload)
    focus(true)
end)
signal("nui",function(m)
    if type(m)=="table" and type(m.action)=="string" then render(m.action,m.data) end
end)
signal("pmenu",function(m) render("pmenu",m) focus(true) end)
signal("pmine",function(m) render("pmine",m) end)
for _,mode in {"call","tool","p"} do
    RegisterNUICallback(mode,function(msg,reply)
        local key=type(msg)=="table" and msg[mode=="p" and "op" or "name"]
        if type(key)~="string" then return reply(fail("Bad request.")) end
        if mode=="p" then return request("p",key,msg.args,reply) end
        local args=type(msg.args)=="table" and msg.args or {}
        if mode=="tool" and key=="toggle" then args.on=not flags[args.tool] end
        request("call",mode=="tool" and "tools."..key or key,args,function(r)
            if mode=="tool" then
                local ok,err=pcall(apply,r)
                if not ok then return reply(fail("Your game couldn't do that: "..tostring(err))) end
            end
            if type(r)=="table" and type(r.data)=="table" then
                if mode=="call" and r.data.close or mode=="tool" and key=="spectate" and r.ok then dismiss() end
            end
            reply(r)
        end)
    end)
end
for _,action in {"close","pclose"} do
    RegisterNUICallback(action,function(_,reply)
        if action=="close" then visible=false end
        if not visible then focus(false) end
        reply({ok=true})
    end)
end
local bound=type(input)=="table" and type(input.has_key)=="function" and input.has_key("home")
life.listen("tick",function()
    if flags.noclip then watchNoclip() end
    if not bound or visible then return end
    if type(input.overlay_busy)=="function" and input.overlay_busy() then return end
    if input.pressed("home") then net.send(prefix.."key") end
end)
life.listen("resource_stopping",function()
    if flags.noclip then noclip.set(false) end
    if flags.godmode then ped.set(nil) end
    if visible then focus(false) end
end)
