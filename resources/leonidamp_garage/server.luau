local function locale() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say=LM.messages(locale,Config.text.en)
local vehicles=LM.vehicles
local function message(p,key,kind,fields,ms) LM.ui.notify(p,say(key,fields),kind,ms) end
local function failure(p,reason,kind)
    local reasons=locale().reasons or {}
    local defaults=Config.text.en.reasons
    local key=tostring(reason)
    local line=reasons[key] or defaults[key]
    if not line then print("refused: "..key) end
    LM.ui.notify(p,line or reasons.other or defaults.other,kind or "error")
end
local function hasRole(p,location)
    local job=location.data.job
    return not job or LM.roles.hasJob(p,job,tonumber(location.data.grade))
end
-- `requires` of a garage or impound: a right from Discord. The words for it when they lack it, or nil.
local function barred(p,location) return LM.discord.missing(p,location.data.requires) end
-- Up and with free hands. Checked again after every wait: a menu may have been open since before.
local function able(p)
    local state=p.metadata or {}
    return not state.cuffed and not state.isDead
end
local function near(p,location,quiet)
    if not able(p) then
        if not quiet then message(p,"unable","error") end
        return false
    end
    local distance=math.max(3+(tonumber(location.data.radius) or 0),Config.reach)
    if LM.character.isNear(p,location,distance) then return true end
    if not quiet then message(p,"walkedAway","warning") end
    return false
end
local function access(p,location,quiet)
    if not near(p,location,quiet) then return false end
    if not hasRole(p,location) then
        message(p,"jobOnly","error")
        return false
    end
    local why=barred(p,location)
    if why then LM.ui.notify(p,why,"error") end
    return not why
end
local function throttle(p)
    if LM.events.cooldown(p.source,"vehicle",Config.pause) then return true end
    message(p,"slowDown","warning")
    return false
end
local function lookup(p,id)
    local fleet=LM.garage.getVehicles(p) or {}
    for _,v in fleet do
        if v.id==id then return v,fleet end
    end
end
local function occupied(v)
    for _,driver in players() do
        if type(driver.car)=="table" and driver.car.object==v.object then return true end
    end
    return false
end
local function locations()
    local nodes=LM.registry.getPlaces("garage")
    if not nodes then return nil end
    local map={}
    for _,node in nodes do map[node.name]=map[node.name] or node end
    return map
end
local function pretty(node)
    local kind=say(node.type)
    if node.label~=kind and node.label~=node.type then return node.label end
    return kind.." ("..node.name..")"
end
-- The garage of a home of leonidamp_residence that they may use, by the name a vehicle is stored under: its label.
local function atHome(p,name)
    if type(call)~="function" then return nil end
    local ok,label=pcall(call,"leonidamp_residence","garageOf",name,p.citizenid)
    return if ok and type(label)=="string" then label else nil
end
local function available(p,v,place,map)
    if v.state~="stored" then return false end
    if Config.anyGarage or v.garage==place.name then return true end
    if not map then return false end
    local assigned=map[v.garage]
    if not assigned then return not atHome(p,v.garage) end
    -- One they may not enter any more keeps nobody's vehicle: it comes out anywhere.
    return not hasRole(p,assigned) or barred(p,assigned)~=nil
end
local function locationText(p,v,map)
    if v.state=="out" then return say("out") end
    if v.state=="impound" then return say("impounded") end
    local assigned=map and map[v.garage]
    return say("stored",{garage=if assigned then pretty(assigned) else atHome(p,v.garage) or v.garage})
end
-- The spots of a place: its own name, then name-2, name-3...
local function spawnPoints(place)
    local result={}
    local prefix=place.name.."-"
    for _,spot in LM.registry.getPlaces("vehiclespawn") or {} do
        if spot.name~=place.name then
            if spot.name:sub(1,#prefix)~=prefix or not spot.name:sub(#prefix+1):match("^%d+$") then continue end
        end
        local entry={name=spot.name,at={x=spot.x,y=spot.y,z=spot.z},heading=tonumber(spot.data.heading) or spot.heading,
            label=if spot.ownLabel~="" then spot.ownLabel else nil,index=tonumber(spot.name:match("%-(%d+)$")) or 1}
        table.insert(result,entry)
    end
    table.sort(result,function(a,b)return a.index<b.index end)
    return result
end
-- What stands on a spot: "vehicle" and which, "taken" (somebody else), "self" (only the one who asks) or nil.
-- Their own empty vehicle doesn't count: the core puts it away as the next one comes out.
local function blocker(p,at,fleet)
    local entity=player(p.source)
    local zone=entity and entity.zone
    local margin=math.clamp(tonumber(Config.spotRoom) or 3.5,0,150)
    local own={}
    for _,v in fleet or {} do
        if v.state=="out" and v.object and not occupied(v) then own[v.object]=true end
    end
    if type(objects)=="function" then
        for _,o in objects() do
            if o.kind=="vehicle" and not own[o.id] and o.pos and o.zone==zone and LM.sdk.distance(o.pos,at)<margin then return "vehicle",o.id end
        end
    end
    local found
    for _,peer in players() do
        if peer.pos and peer.zone==zone and LM.sdk.distance(peer.pos,at)<margin then
            if peer.id~=p.source then return "taken" end
            found="self"
        end
    end
    return found
end
local held={} -- spots a vehicle is on its way to, by name
-- Whether the spot its owner picked may be used as it is now. They saw what was there, so that is no reason against
-- it, and people move; a vehicle that came since is.
local function picked(p,point,fleet)
    if not point.chosen then return false end
    local what,object=blocker(p,point.at,fleet)
    return what~="vehicle" or object==point.seen
end
-- Waits. Brings it out on the spot its owner picked, else on the first free one, on the one they stand on if no other
-- is. All taken and none picked: in front of them, so that nobody can close a garage by standing or parking there.
local function spawn(p,place,id,points,fleet)
    if #points==0 then return vehicles.takeOut(p,id,{expectedOwner=p.citizenid}) end
    local tried,choice={},false
    for _,wanted in {"chosen","free","self"} do
        for _,point in points do
            choice=choice or point.chosen==true
            if held[point.name] or tried[point] then continue end
            if wanted=="chosen" then
                if not picked(p,point,fleet) then continue end
            elseif (blocker(p,point.at,fleet) or "free")~=wanted then continue end
            if not access(p,place,true) then return nil,"too_far" end
            held[point.name],tried[point]=true,true
            local called,v,why=pcall(vehicles.takeOut,p,id,{expectedOwner=p.citizenid,heading=point.heading,at=point.at})
            held[point.name]=nil
            if not called then error(v,0) end
            if v or why~="no_space" then return v,why end
        end
    end
    if choice or next(tried) or not access(p,place,true) then return nil,"no_space" end
    return vehicles.takeOut(p,id,{expectedOwner=p.citizenid})
end
local function retrieve(p,place,id)
    if not access(p,place) or not throttle(p) then return false end
    local map=locations()
    local points=spawnPoints(place)
    local v,fleet=lookup(p,id)
    if not access(p,place) then return false end
    if not v or not available(p,v,place,map) then message(p,"moved","error") return false end
    local ok,reason=spawn(p,place,id,points,fleet)
    if not ok then failure(p,reason) return false end
    message(p,"takenOut","success",{label=v.label})
    return true
end
local function park(p,place,object,id)
    if not near(p,place) or not throttle(p) then return end
    local v
    if id then
        v=vehicles.get(id)
        if v and v.citizenid~=p.citizenid then v=nil end
    else
        local fleet,why=LM.garage.getVehicles(p)
        if not fleet then return failure(p,why) end
        for _,candidate in fleet do if candidate.object==object then v=candidate end end
    end
    if not v then return message(p,"notYours","error") end
    if not access(p,place) then return end
    local ok,why=vehicles.store(p,place.name,v.id)
    if ok then message(p,"putAway","success",{label=v.label}) else failure(p,why) end
end

local function garage(p,place)
    if not access(p,place) then return end
    local entity=player(p.source)
    if entity and type(entity.car)=="table" then return park(p,place,entity.car.object) end
    while near(p,place,true) do
        local map=locations()
        local fleet,reason=LM.garage.getVehicles(p)
        if not fleet then return failure(p,reason) end
        local main,remote={},{}
        for _,v in fleet do
            local row={label=v.label,right=v.plate}
            if v.state=="out" and v.position and LM.sdk.distance(v.position,place)<=25 and not occupied(v) then
                row.label=say("storeThis",{label=v.label})
                row.value={store=v.id,label=v.label}
                table.insert(main,1,row)
            elseif available(p,v,place,map) then
                row.value=v.id
                table.insert(main,row)
            else
                row.description=locationText(p,v,map)
                table.insert(remote,row)
            end
        end
        if #main==0 then main[1]={disabled=true,label=say("nothingHere")} end
        if #remote>0 then table.insert(main,{label=say("elsewhere"),right=tostring(#remote),value="others"}) end
        local selected=LM.ui.menu(p,{title=place.label,subtitle=say("pickOne"),items=main})
        if not selected then return end
        if type(selected)=="table" then return park(p,place,nil,selected.store) end
        if selected=="others" then LM.ui.menu(p,{title=say("elsewhere"),items=remote})
        elseif retrieve(p,place,selected) then return end
    end
end

local function rank(p,points,home,fleet)
    if #points<2 then return points end
    local origin=LM.character.position(p)
    local rows={}
    for i,point in points do
        point.distance=origin and LM.sdk.distance(origin,point.at) or 0
        local what,object=blocker(p,point.at,fleet)
        point.busy,point.seen=what~=nil,object
        rows[i]={value=i,label=point.label or say("spot",{n=i}),right=math.floor(point.distance).." m",
            description=if point.busy then say("spotTaken") else nil}
    end
    table.insert(rows,{value="garage",label=say("leaveIt",{garage=home})})
    local selected=LM.ui.menu(p,{title=say("whereTitle"),subtitle=say("whereHelp"),items=rows})
    if selected=="garage" then return nil end
    local preferred=points[selected]
    if preferred then preferred.chosen=true end
    table.sort(points,function(a,b)
        if a==b then return false end
        if a==preferred or b==preferred then return a==preferred end
        if a.busy~=b.busy then return not a.busy end
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.name<b.name
    end)
    return points
end
local function deliver(p,place,id,home)
    local points=spawnPoints(place)
    local fleet=LM.garage.getVehicles(p)
    if not near(p,place,true) then return false end
    local order=rank(p,points,home,fleet)
    if not order then return false end
    local car=vehicles.get(id)
    if not car or car.state~="stored" or car.citizenid~=p.citizenid then return nil end
    if not access(p,place,true) then return false end
    local ok,why=spawn(p,place,id,order,fleet)
    if ok then return true end
    if why~="no_space" then failure(p,why,"warning") end
    return false
end
local function cost(v)
    if v.state=="out" then return Config.towFee end
    if v.state=="impound" then return v.fee or 0 end
    return nil
end
local function recover(p,place,row,account)
    if not near(p,place) or not throttle(p) then return end
    local destination,distance=nil,math.huge
    for _,node in locations() or {} do
        if node.data.job or node.data.requires then continue end
        local d=LM.sdk.distance(place,node)
        if d<distance then destination,distance=node,d end
    end
    local v=lookup(p,row.value)
    if not access(p,place) then return end
    local fee=v and cost(v)
    if not fee then return failure(p,"not_impounded") end
    if fee~=row.fee then return message(p,"feeChanged","warning") end
    local tow=v.state=="out"
    if tow and occupied(v) then return message(p,"inUse","error") end
    local labels={label=v.label}
    if fee>0 then
        local charged,why=LM.economy.removeMoney(p,account,fee,say("impoundReason",labels))
        if not charged then return failure(p,why) end
    end
    local operation=if tow then vehicles.recall else vehicles.release
    local ok,why=operation(v.id,destination and destination.name)
    if not ok and why=="timeout" then
        local fresh=vehicles.get(v.id)
        ok=fresh and fresh.state=="stored"
    end
    if not ok then
        failure(p,why)
        if fee>0 then
            local refunded,problem=p:addMoney(account,fee,say("refundReason",labels))
            if refunded then message(p,"refunded","info")
            else print("owed: "..fee.." ("..account..") to "..p.fullname.." "..p.citizenid..", vehicle "..v.plate..": "..tostring(problem)) end
        end
        return
    end
    labels.garage=if destination then pretty(destination) else v.garage
    local delivered=deliver(p,place,v.id,labels.garage)
    if delivered==nil then message(p,"moved","warning")
    elseif delivered then message(p,"takenOut","success",labels)
    else message(p,"released","success",labels,8000) end
end
local function impound(p,place)
    if not access(p,place) then return end
    local fleet,err=LM.garage.getVehicles(p)
    if not fleet then return failure(p,err) end
    local list={}
    for _,v in fleet do
        local fee=cost(v)
        if not fee then continue end
        table.insert(list,{label=v.label.." ("..v.plate..")",value=v.id,fee=fee,name=v.label,
            description=if v.state=="out" then say("tow") else v.note,right=if fee>0 then LM.currency(fee) else say("free")})
    end
    if #list==0 then list[1]={disabled=true,label=say("nothingImpounded")} end
    while true do
        local id,item=LM.ui.menu(p,{title=place.label,subtitle=say("impoundHelp"),items=list})
        if not id or not near(p,place) then return end
        local options={}
        if item.fee==0 then options[1]={value=Config.accounts[1],label=say("take")}
        else
            for _,account in Config.accounts do
                local amount=LM.economy.getMoney(p,account)
                table.insert(options,{value=account,label=say(account),right=LM.currency(amount),disabled=amount<item.fee})
            end
        end
        local account=LM.ui.menu(p,{title=say("payTitle",{label=item.name,fee=item.right}),items=options})
        if account then return recover(p,place,item,account) end
    end
end
local function title(key) return function()return say(key)end end
local function register(key,icon,radius,action,jobs)
    LM.registry.registerPlaceType(key,{label=title(key),prompt=title(key.."Prompt"),group="garages",
        fields={job="only for people with this job",grade="with job: from this grade up"},
        radius=radius,icon=icon,colour="teal",next="vehiclespawn",need=true,jobs=jobs},action)
end
register("garage","blip_garage",4,garage,"optional")
register("impound","blip_car",3,impound)
LM.registry.registerPlaceType("vehiclespawn",{label=title("vehiclespawn"),hidden=true,group="garages",
    fields={heading="the way vehicles face, in degrees: 0 north, 90 west"}},function()end)
