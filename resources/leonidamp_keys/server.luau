local function dictionary()return Config.text[LM.locale(Config.locale)] or Config.text.en end
local word=LM.messages(dictionary,Config.text.en)
local function notice(p,key,kind,args,duration) LM.ui.notify(p,word(key,args),kind,duration) end
local function active(p)
    return p.source and LM.player(p.source)==p and not (p.metadata.isDead or p.metadata.cuffed)
end
local function driving(p)
    local entity=p.source and player(p.source)
    local car=entity and entity.car
    if type(car)=="table" and car.driver==true then return car.object end
    return nil
end

-- A grant belongs to one combination of registration, owner and spawned object.
local registry,fleet,driver,attempts={},{},{},{}
local function remember(v)
    if v.state~="out" or not v.object then return nil end
    local entry=registry[v.object]
    if not entry or entry.owner~=v.citizenid or entry.id~=v.id then
        entry={id=v.id,owner=v.citizenid,access={}}
        registry[v.object]=entry
    end
    entry.vehicle=v
    return entry
end
local function reload(object)
    local entry=registry[object]
    if not entry then return nil end
    local v,why=LM.vehicles.get(entry.id)
    if registry[object]~=entry then return registry[object] end
    if not v and why~="not_found" then return entry end
    if not v or v.object~=object or v.state~="out" then registry[object]=nil return nil end
    return remember(v)
end
provide("fleet",function(object,owner,job)
    if type(object)~="number" then return false end
    fleet[object]=nil
    if type(owner)=="string" and type(job)=="string" then fleet[object]={owner=owner,job=job} end
    return true
end)
-- A key to one vehicle that its owner gave for longer: leonidamp_residence keeps those, and ends them with a sale.
local function given(p,entry)
    if type(call)~="function" then return false end
    local ok,has=pcall(call,"leonidamp_residence","carKey",p.citizenid,entry.id,entry.owner)
    return ok and has==true
end
local function authorized(p,object)
    local role=p.job
    if role.onDuty==true and role.type and Config.jobs[role.type]==true then return true end
    local entry=registry[object]
    if entry then return entry.owner==p.citizenid or entry.access[p.citizenid]~=nil or given(p,entry) end
    local loan=fleet[object]
    return not loan or loan.owner==p.citizenid or (role.onDuty==true and role.name==loan.job)
end
-- For other resources: whether player `source` has a key for shared vehicle `object`, without the rule for jobs.
-- True or false, then the vehicle's id and the owner this answer is about: a sale is noticed here a moment late, so
-- compare that owner with the papers. Nil and "unknown": no papers known here and no service vehicle.
-- Changes nothing.
provide("hasKey",function(source,object)
    local p=type(source)=="number" and LM.player(source)
    if not p or type(object)~="number" then return nil end
    local entry=registry[object]
    if entry then return entry.owner==p.citizenid or entry.access[p.citizenid]~=nil or given(p,entry),entry.id,entry.owner end
    local loan=fleet[object]
    if not loan then return nil,"unknown" end
    return loan.owner==p.citizenid or (p.job.onDuty==true and p.job.name==loan.job)
end)
local function light(id,enabled)
    if type(call)=="function" then LM.core.vehicleHud(id,{engine=enabled}) end
end
local function update(p)
    local id,object=p.source,driving(p)
    if not id then return end
    local state=driver[id]
    if state and state.object~=object then
        if state.blocked then LM.network.send(id,"leonidamp_keys:hold",false) light(id,true) end
        state=nil
        driver[id]=nil
    end
    if not object then return end
    if not state then
        state={object=object,blocked=false,nextSend=0}
        driver[id]=state
    end
    local blocked=not authorized(p,object)
    if blocked and not state.warned then
        state.warned=true
        notice(p,"noKey","warning")
    end
    if state.blocked~=blocked then light(id,not blocked)
    elseif not blocked or now()<state.nextSend then return end
    state.blocked=blocked
    state.nextSend=now()+1
    LM.network.send(id,"leonidamp_keys:hold",blocked)
end
LM.lifecycle.every(500,function()
    for _,p in LM.players.getPlayers() do update(p) end
end)
local cycle,refreshing=0,false
local function scan()
    local work={}
    cycle=(cycle+1)%20
    if cycle==0 then
        for object in registry do work[object]=true end
    else
        for _,state in driver do work[state.object]=true end
    end
    for object in work do reload(object) end
end
LM.lifecycle.every(3000,function()
    if refreshing then return end
    refreshing=true
    LM.events.thread(function()
        local ok,err=pcall(scan)
        refreshing=false
        if not ok then error(err,0) end
    end)
end)
LM.events.on("ready",function()table.clear(registry)end)
LM.events.on("playerLoaded",function(p)
    for _,v in LM.garage.getVehicles(p) or {} do remember(v) end
end)
LM.events.on("vehicleEntered",function(p,v) remember(v) update(p) end)
LM.events.on("playerUnloaded",function(_,_,id)
    local state=driver[id]
    driver[id],attempts[id]=nil,nil
    if state and state.blocked then LM.network.send(id,"leonidamp_keys:hold",false) end
end)
LM.network.listen("leonidamp_keys:old",function(id)
    if LM.player(id) and LM.events.cooldown(id,"old",60) then notice(id,"old","error",nil,10000) end
end)

local function owned(p,id)
    local v=LM.vehicles.get(id)
    if not active(p) then notice(p,"unable","error") return nil end
    local entry=v and v.citizenid==p.citizenid and remember(v)
    if not entry then notice(p,"notOut","warning") end
    return entry
end
local function share(p,id)
    local function nearby()return LM.players.nearbyPlayers(p.source,Config.reach)end
    local rows={}
    for _,peer in nearby() do
        table.insert(rows,{label=peer.fullname,right="#"..peer.source,value=peer})
    end
    if #rows==0 then rows[1]={label=word("nobodyNear"),disabled=true} end
    local peer=LM.ui.menu(p,{title=word("lendTo"),items=rows})
    if not peer then return end
    local entry=owned(p,id)
    if not entry then return end
    local fields={name=peer.fullname,label=entry.vehicle.label}
    if not table.find(nearby(),peer) then return notice(p,"tooFar","error",fields) end
    local existing=entry.access[peer.citizenid]
    if existing and existing.loan then return notice(p,"hasOne","info",fields) end
    entry.access[peer.citizenid]={loan=true,name=peer.fullname}
    notice(p,"lent","success",fields)
    notice(peer,"borrowed","success",{name=p.fullname,label=entry.vehicle.label})
end
local function revoke(p,id,citizen)
    local entry=owned(p,id)
    local grant=entry and entry.access[citizen]
    if not grant then return end
    entry.access[citizen]=nil
    notice(p,"takenBack","success",{name=grant.name})
    local peer=LM.players.getPlayerByCitizenId(citizen)
    if peer then notice(peer,"lost","warning",{name=p.fullname,label=entry.vehicle.label}) end
end
local function manage(p,id)
    while active(p) do
        local entry=owned(p,id)
        if not entry then return end
        local rows={{value="lend",label=word("lend"),description=word("lendHelp")}}
        for citizen,grant in entry.access do
            if grant.loan then table.insert(rows,{label=word("takeBack",{name=grant.name}),value={back=citizen}}) end
        end
        local v=entry.vehicle
        local choice=LM.ui.menu(p,{title=v.label,subtitle=v.plate,items=rows})
        if not choice then return end
        if choice=="lend" then share(p,id) else revoke(p,id,choice.back) end
    end
end
-- For leonidamp_spotlight: who has the key of shared vehicle `object`, for its owner alone. True when the menu opens.
provide("manage",function(source,object)
    local p=type(source)=="number" and LM.player(source)
    local entry=p and registry[object]
    if not entry or entry.owner~=p.citizenid or not active(p) then return false end
    LM.events.thread(manage,p,entry.id)
    return true
end)
LM.events.registerCommand(Config.command,{playersOnly=true,help=function()return word("help")end},function(ctx)
    local p=ctx.player
    if not active(p) then return notice(p,"unable","error") end
    while active(p) do
        local cars=LM.garage.getVehicles(p)
        if not cars then return notice(p,"failed","error") end
        local rows={}
        for _,v in cars do
            if v.state=="out" then table.insert(rows,{label=v.label,right=v.plate,value=v.id}) end
        end
        if #rows==0 then rows[1]={disabled=true,label=word("noneOut")} end
        local id=LM.ui.menu(p,{items=rows,title=word("title"),subtitle=word("pickOne")})
        if not id then return end
        manage(p,id)
    end
end)

local function bearing(peer,p)
    local a,b=player(peer.source),p.source and player(p.source)
    if not a or not b or not a.pos or not b.pos or a.zone~=b.zone then return word("whereUnknown") end
    local degrees=math.deg(math.atan2(b.pos.x-a.pos.x,b.pos.y-a.pos.y))
    local compass=dictionary().directions or Config.text.en.directions
    return word("whereKnown",{direction=compass[math.floor(degrees/45+0.5)%8+1],
        distance=10*math.floor(LM.sdk.distance(a.pos,b.pos)/10+0.5)})
end
local function alert(p,v)
    emit("leonidamp_keys:alarm",p.source,{id=v.id,plate=v.plate,label=v.label,citizenid=v.citizenid})
    local job=Config.lockpick.tells
    if job=="" then return end
    for _,peer in LM.players.getPlayers() do
        if peer==p or not peer.job.onDuty or peer.job.type~=job then continue end
        local line=word("alarm",{plate=v.plate,label=v.label,where=bearing(peer,p)})
        LM.ui.notify(peer,line,"warning",12000)
        LM.network.send(peer.source,"chat:add",{text=line,kind="system"})
    end
end
local function candidate(p)
    if not active(p) then return nil,"unable" end
    local id=driving(p)
    if not id then return nil,"notAtWheel" end
    if not registry[id] or authorized(p,id) then return nil,"noNeed" end
    return id
end
local function roll(percent) return math.random()*100<percent end
LM.registry.registerUsableItem("lockpick",function(p)
    local id,rule=p.source,Config.lockpick
    if attempts[id] then return end
    local object,why=candidate(p)
    if not object then return notice(p,why,"warning") end
    if not LM.events.cooldown(id,"lockpick",rule.pause) then return notice(p,"slowDown","warning") end
    local initial=registry[object]
    if roll(rule.alarm) then alert(p,initial.vehicle) end
    attempts[id]=p
    local ok,finished=pcall(LM.ui.progress,p,{label=word("picking"),ms=rule.ms})
    if attempts[id]==p then attempts[id]=nil end
    if not ok then error(finished,0) end
    if not finished then return notice(p,"stopped","warning") end
    local current,problem=candidate(p)
    if current~=object or registry[object]~=initial then return notice(p,problem or "notAtWheel","warning") end
    if roll(rule.breaks) then
        if not LM.inventory.removeItem(p,"lockpick",1) then return notice(p,"failed","error") end
        notice(p,"broke","warning")
    elseif not LM.inventory.hasItem(p,"lockpick") then return notice(p,"failed","error") end
    if not roll(rule.chance) then return notice(p,"notPicked","error") end
    local entry=reload(object)
    if entry~=initial or not active(p) or driving(p)~=object then return end
    entry.access[p.citizenid]=entry.access[p.citizenid] or {name=p.fullname,loan=false}
    notice(p,"picked","success")
end)
