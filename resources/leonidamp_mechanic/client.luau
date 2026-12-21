-- LeonidaMP workshop client. Keep catalog and camera presets compatible.
local N,L,E=LM.network,LM.lifecycle,LM.events
local prefix="leonidamp_mechanic:"
local function onMessage(key,fn) N.listen(prefix..key,fn) end
local function send(key,...) N.send(prefix..key,...) end
local supported=type(car)=="table" and type(car.fit)=="function" and type(car.looks)=="function"
local generation,raised=0,nil
local function normalize(item)
    return (tostring(item):lower():gsub("^0x",""):gsub("^0+(%x)","%1"))
end
local function plan(raw)
    if type(raw)~="table" then return nil end
    for _,k in {"put","off"} do if type(raw[k])~="table" then raw[k]={} end end
    return raw
end
local function check(order)
    local state=car.looks()
    if not state then return nil,false end
    local slots,found={},{}
    for _,pair in state.parts do slots[normalize(pair[2])]=normalize(pair[1]) end
    for _,pair in order.put do
        local item=pair[2]
        if slots[item] then table.insert(found,{slots[item],item}) end
    end
    for _,item in order.off do if slots[item] then return found,false end end
    return found,#found==#order.put
end
local function fit(spec)
    local change=#spec.put==0 and {} or {parts=spec.put,kit=spec.kit}
    local ok,why=car.fit(change,#spec.off>0 and spec.off or nil)
    if not ok then
        if type(why)=="string" and why:find("Stop the car",1,true) then return "moving" end
        return "cant"
    end
    local found,complete
    for i=1,25 do
        E.wait(100)
        found,complete=check(spec)
        if complete then break end
    end
    if not found then return "cant" end
    return "ok",found,complete
end
onMessage("car",function(id,spec)
    if not plan(spec) then return end
    generation+=1
    E.thread(function()
        if not supported then return send("done",id,"old") end
        local status=car.health()
        if not status then return send("done",id,"noCar") end
        if spec.what~="read" then
            local result,slots=fit(spec)
            return send("done",id,result,slots)
        end
        local who=me()
        local p=who and player(who.id)
        send("done",id,"ok",{looks=car.looks(),body=status.body,broken=status.parts,heading=p and p.heading})
    end)
end)
onMessage("back",function(spec)
    if not supported or not plan(spec) then return end
    generation+=1
    local token,vehicle=generation,car.model()
    E.thread(function()
        local remaining=900
        while generation==token and vehicle and remaining>0 and vehicle==car.model() do
            local status,_,applied=fit(spec)
            if status=="ok" and applied then break end
            remaining-=1
            E.wait(700)
        end
    end)
end)
local function shut()
    if raised then pcall(car.door,raised,"hood",false) raised=nil end
end
onMessage("hood",function(id,on)
    if type(id)~="number" or type(car)~="table" or type(car.door)~="function" or type(car.doors)~="function" then return end
    if on~=true then return shut() end
    if raised==id then return end
    shut()
    local doors=car.doors(id)
    if doors and not table.find(doors,"hood") and car.door(id,"hood",true) then raised=id end
end)
local VIEWS = {
	front34 = { yaw = 38, up = 14, far = 6.2, fov = 45, ahead = 0.2, side = 0, high = 0 },
	front = { yaw = 14, up = 9, far = 5, fov = 42, ahead = 1, side = 0, high = -0.1 },
	engine = { yaw = 12, up = 30, far = 3.9, fov = 40, ahead = 1.5, side = 0, high = 0.15 },
	bonnet = { yaw = 20, up = 34, far = 4.6, fov = 42, ahead = 1.2, side = 0, high = 0.1 },
	side = { yaw = 90, up = 8, far = 6.4, fov = 45, ahead = 0, side = 0, high = -0.05 },
	wheel = { yaw = 68, up = 5, far = 3.6, fov = 38, ahead = 1.3, side = 0.6, high = -0.35 },
	rear34 = { yaw = 146, up = 14, far = 6.2, fov = 45, ahead = -0.2, side = 0, high = 0.05 },
	rear = { yaw = 170, up = 9, far = 5, fov = 42, ahead = -1, side = 0, high = -0.1 },
	roof = { yaw = 120, up = 38, far = 6, fov = 42, ahead = 0, side = 0, high = 0.3 },
	-- Behind the front seats looking at the dashboard, and from the dashboard looking back.
	inside = { yaw = 180, up = 9, far = 1.35, fov = 68, ahead = 0.75, side = 0, high = 0.12, close = true },
	seats = { yaw = 8, up = 12, far = 1.25, fov = 72, ahead = -0.55, side = 0, high = 0.05, close = true },
}
local eye
local function hide(flag)
    if type(ped)=="table" and type(ped.hide)=="function" then ped.hide(flag) end
end
local function release()
    if not eye then return end
    eye=nil
    camera.clear(500)
    hide(false)
end
local function choose(name)
    if not eye then return end
    local base=VIEWS[name] or VIEWS.front34
    local goal=table.clone(base)
    if eye.current then
        local yaw=eye.current.yaw
        goal.yaw=yaw+(goal.yaw-yaw+180)%360-180
    else
        eye.current=table.clone(goal)
        eye.current.far+=1.2
    end
    eye.goal,eye.base=goal,base
end
local function render(e)
    local p=e.driver and player(e.driver)
    if p and p.pos then e.spot={x=p.pos.x,y=p.pos.y,z=p.pos.z,heading=p.heading or e.spot.heading} end
    local s,v=e.spot,e.current
    local h=math.rad(s.heading)
    local a,b=h+math.rad(v.yaw),math.rad(v.up)
    local offset=if e.goal.close then 0 else 0.17*v.far*math.tan(math.rad(v.fov/2))*16/9
    local dx,dy=math.cos(a),math.sin(a)
    local x=s.x-math.sin(h)*v.ahead+math.cos(h)*(0.37-v.side)+dx*offset
    local y=s.y+math.cos(h)*v.ahead+math.sin(h)*(0.37-v.side)+dy*offset
    local z=s.z+v.high
    local distance=math.cos(b)*v.far
    return camera.set({x=x-dy*distance,y=y+dx*distance,z=z+v.far*math.sin(b)},{x=x,y=y,z=z},v.fov,0)
end
L.listen("tick",function()
    if not eye then return end
    local t=now()
    local blend=1-math.exp(-6*(t-eye.time))
    eye.time=t
    local dirty=t-eye.last>0.5
    for _,k in {"yaw","up","far","fov","ahead","side","high"} do
        local delta=eye.goal[k]-eye.current[k]
        if math.abs(delta)>0.002 then
            eye.current[k]+=delta*blend
            dirty=true
        end
    end
    if dirty then eye.last=t if not render(eye) then release() end end
end)
local function adjust(op,x,y)
    if not eye then return end
    local g=eye.goal
    if op=="turn" then
        g.yaw+=math.clamp(x,-180,180)
        g.up=math.clamp(g.up+math.clamp(y,-60,60),g.close and -5 or 2,g.close and 35 or 70)
    else
        local radius=eye.base.far
        g.far=math.clamp(g.far*(x>0 and 1.12 or 0.89),radius*0.45,radius*(g.close and 1.3 or 1.8))
    end
end
local visible,job,hood=false,nil,false
local nui=type(SendNUIMessage)=="function" and type(SetNuiFocus)=="function"
local buttons={"a","b","x","y","up","down","left","right","lb","rb"}
local function request(flag)
    if job and flag~=hood then hood=flag send("do",job,"hood",flag) end
end
local function hud(flag)
    if type(call)=="function" then LM.core.clearScreen("leonidamp_mechanic",flag) end
end
local function focus(flag)
    if visible==flag then return end
    visible=flag
    hud(flag)
    SetNuiFocus(flag,flag)
    if type(input.hide_pad)=="function" then
        for _,key in buttons do pcall(input.hide_pad,key,flag) end
    end
end
local function close()
    release()
    request(false)
    focus(false)
    if nui then SendNUIMessage({close=true}) end
end
L.every(1000,function() if visible then hud(true) end end)
onMessage("page",function(m)
    if not nui then return end
    if type(m)~="table" then return close() end
    local sheet=type(m.sheet)=="table" and m.sheet
    if not visible and not sheet then return end
    local state=type(m.state)=="table" and m.state or {}
    if sheet then job,hood=sheet.id,false end
    if eye and m.state then eye.driver=state.driver
    elseif not eye and sheet and type(sheet.spot)=="table" and type(camera)=="table" and type(camera.set)=="function" then
        eye={spot=sheet.spot,driver=state.driver,time=now(),last=0}
        choose("front34")
        hide(true)
    end
    SendNUIMessage(m)
    focus(true)
end)
if nui then
    RegisterNUICallback("do",function(d,reply)
        reply({ok=true})
        if type(d)~="table" then return end
        local op=d.what
        if op=="fold" then close()
        elseif op=="view" then request(d.b=="power") choose(d.a)
        elseif op=="turn" or op=="zoom" then adjust(op,tonumber(d.a) or 0,tonumber(d.b) or 0)
        else send("do",d.id,op,d.a,d.b) end
    end)
    RegisterNUICallback("ready",function(_,reply) reply({ok=true}) send("ready") end)
    L.listen("tick",function()
        if not visible or type(input.pad_pressed)~="function" then return end
        for _,key in buttons do if input.pad_pressed(key) then SendNUIMessage({pad=key}) end end
    end)
    L.every(700,function()
        if not visible or type(IsNuiFocused)~="function" or IsNuiFocused() then return end
        if not (type(input.overlay_busy)=="function" and input.overlay_busy()) then SetNuiFocus(true,true) end
    end)
end
L.listen("resource_stopping",function()
    generation+=1
    release()
    shut()
    focus(false)
end)
E.on("playerUnloaded",function() generation+=1 shut() close() end)
L.listen("resource_started",function() if nui then SendNUIMessage({close=true}) end end)
