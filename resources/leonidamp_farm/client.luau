-- Project farm session updates into map, task and world UI.
local net,life,api=LM.network,LM.lifecycle,LM.core
local resource="leonidamp_farm"
local channel=resource..":"
local connected=type(call)=="function"
local function supports(obj,key)
    return type(obj)=="table" and type(obj[key])=="function"
end
local function object(v) return type(v)=="table" and v or nil end
local function location()
    local info=me()
    local entity=info and player(info.id)
    if entity then return entity.pos,entity.heading end
end
local function distance(s,p)
    local x,y,z=s[1]-p.x,s[2]-p.y,s[3]-p.z
    return math.sqrt(x*x+y*y+z*z)
end
local function shorten(s,limit)
    local endAt=utf8.offset(s,limit+1)
    if endAt then return s:sub(1,endAt-1) end
    return s
end
local job,layout,placement,deadline,vehicle
local condition=1
local mapKey,retry="",nil
local function mapLayer(sorted)
    if not supports(map,"marks") then return end
    local title=job and job.text or ""
    local pins={}
    local signature={title}
    if job and vehicle then
        table.insert(pins,{kind="place",icon="blip_car",label=shorten(job.carLabel or title,32),
            x=vehicle.x,y=vehicle.y,z=vehicle.z})
        table.insert(signature,1,`car {vehicle.x},{vehicle.y},{vehicle.z},{job.carLabel}|`)
    end
    for i,entry in sorted do
        if i>20 then break end
        local s=entry.point
        local first=i==1 and job~=nil
        table.insert(signature,`|{s[1]},{s[2]},{s[3]},{first},{s[4]}`)
        table.insert(pins,{x=s[1],y=s[2],z=s[3],label=shorten(s[4] or title,32),kind=first and "next" or "place"})
    end
    local key=table.concat(signature)
    if key==mapKey and (not retry or now()<retry) then return end
    mapKey,retry=key,nil
    local ok,why=pcall(map.marks,pins)
    if ok then return end
    if tostring(why):find("marks left",1,true) then retry=now()+5 end
    local small={}
    for i,pin in pins do
        if i>4 then break end
        small[i]=table.clone(pin)
        small[i].icon=nil
        if pin.kind=="place" then small[i].kind="after" end
    end
    if not pcall(map.marks,small) then retry=now()+4 end
end
local scales={small=0.6,large=1.8}
local function surface(s)
    local base=object(LM.sdk.shared.config.markers) or {}
    local custom=object(if layout then s[5] else job and job.mark) or {}
    local shape=custom.kind or (base.enabled==false and "none") or base.kind or "cylinder"
    if shape=="none" then return end
    local size=(tonumber(base.scale) or 0.3)*(scales[custom.size] or 1)
    return {x=s[1],y=s[2],z=s[3]-0.95,kind=shape,colour=custom.colour or base.colour or "blue",
        scale=math.clamp(size,0.1,10)}
end
local function drawLayer(layer,updates)
    local kept={}
    if supports(layer,"set") and supports(layer,"clear") then
        for _,entry in updates do
            if pcall(layer.set,entry[1],entry[2]) then kept[entry[1]]=true end
        end

    end
    return kept
end
local ground,names,page={},{},false
local function half(x) return math.round(2*x)/2 end
-- Points less than half a metre apart are one spot. Measured from the first of them in the list, which doesn't change as
-- one walks: on a grid, two points a hand apart fall on either side of a line and get a mark each.
local function gather(list,pos)
    local spots={}
    for _,s in list do
        local range,spot=distance(s,pos),nil
        for _,other in spots do
            local o=other.point
            if math.abs(o[1]-s[1])<0.5 and math.abs(o[2]-s[2])<0.5 and math.abs(o[3]-s[3])<0.5 then spot=other break end
        end
        if not spot then
            spot={point=s,range=range,entries={}}
            table.insert(spots,spot)
        end
        spot.range=math.min(spot.range,range)
        if s[5]==false then spot.marked=true end -- a place of the map has its own mark there
        table.insert(spot.entries,{point=s,range=range})
    end
    local function nearer(a,b) return a.range<b.range end
    for _,spot in spots do table.sort(spot.entries,nearer) end
    table.sort(spots,nearer)
    return spots
end
local function render()
    local pos=location()
    local sorted={}
    local list=layout or (job and job.spots) or {}
    if pos then
        for _,s in list do
            table.insert(sorted,{point=s,range=distance(s,pos)})
        end
        table.sort(sorted,function(a,b) return a.range<b.range end)
    end
    mapLayer(sorted)
    local words,marks={}, {}
    for i,spot in pos and gather(list,pos) or {} do
        if i>12 then break end
        local s=spot.point
        local key=`{half(s[1])},{half(s[2])},{half(s[3])}`
        if spot.range<70 and not spot.marked then
            local style=surface(s)
            if style then table.insert(marks,{key,style}) end
        end
        if spot.range>=45 then continue end
        local text
        for _,entry in spot.entries do
            local title=entry.point[4] or (job and job.text)
            if title and not text then text=title
            elseif title and not text:find(title,1,true) then text..=" / "..title end
        end
        if text then
            table.insert(words,{id=key,x=s[1],y=s[2],z=s[3]+0.6,range=layout and 45 or 20,text=shorten(text,64)})
        end
    end
    local nextGround=drawLayer(marker,marks)
    if connected and (page or #words>0) then page=api.worldLabels(resource,#words>0 and words or false)==true end
    local fallback={}
    if not page then
        for i,w in words do
            fallback[i]={w.id,{x=w.x,y=w.y,z=w.z,text=w.text,range=w.range}}
        end
    end
    local nextNames=drawLayer(label,fallback)
    for id in ground do if not nextGround[id] then marker.clear(id) end end
    for id in names do if not nextNames[id] then label.clear(id) end end
    ground,names=nextGround,nextNames
end
life.every(1000,function()
    if job or layout or next(ground) or next(names) or page or mapKey~="" then render() end
end)
local last
local function taskPanel()
    if not connected then return end
    if not job then last=nil api.task(resource,false) return end
    local card={seconds=deadline and math.max(0,deadline-now())}
    for _,field in {"title","text","note","done","count"} do card[field]=job[field] end
    if api.task(resource,card)~=false then return end
    local line=card.title..": "..card.text
    if card.count then line..=` {card.done}/{card.count}` end
    if line~=last then last=line ui.notify(line,6000) end
end
life.every(1000,function() if job then taskPanel() end end)
local prompting=false
local function dismiss()
    if prompting then prompting=false api.prompt(resource,false) end
end
local function hint()
    if placement then return placement end
    if not job or not job.prompt then return end
    local pos=location()
    if not pos then return end
    local reach=job.reach
    if type(job.carReach)=="number" and supports(car,"health") and car.health() then reach=job.carReach end
    for _,s in job.spots do if distance(s,pos)<=reach then return job.prompt end end
end
life.every(100,function()
    if not connected then return end
    local text=hint()
    if not text then return dismiss() end
    prompting=true
    if api.prompt(resource,text)~=true then return end
    if not placement then net.send(channel.."use") return end
    local _,angle=location()
    net.send(channel.."spot",angle)
end)
life.listen("tick",function()
    if not placement then return end
    local skip=(LM.sdk.shared.config.keys or {}).cancel
    if type(skip)=="string" and #skip>0 and input.pressed(skip) and not input.overlay_busy() then
        net.send(channel.."spot","next")
    end
end)
net.listen(channel.."carAt",function(pos)
    vehicle=object(pos) and type(pos.x)=="number" and pos or nil
    render()
end)
net.listen(channel.."state",function(data)
    local prior=job and job.car
    job=object(data)
    if not job or job.car~=prior then condition,vehicle=1,nil end
    if job then job.spots=object(job.spots) or {} end
    deadline=job and type(job.seconds)=="number" and now()+job.seconds or nil
    taskPanel()
    render()
end)
net.listen(channel.."plan",function(data) layout=object(data) render() end)
net.listen(channel.."placing",function(value) placement=type(value)=="string" and value or nil end)
local active=false
net.listen(channel.."gesture",function(dict,name,duration,model)
    if not supports(anim,"play") then return end
    active=type(dict)=="string"
    if not active then anim.stop() return end
    local settings={duration=duration,mode="loop"}
    if type(model)=="string" then settings.prop={model=model,bone=371} end
    if not pcall(anim.play,dict,name,settings) and settings.prop then
        pcall(anim.play,dict,name,{mode="loop",duration=duration})
    end
end)
local personal,work
local function apply(set)
    local ok,worn=pcall(skin.outfit,{replace=true,items=set.items,variants=set.variants})
    return ok and worn==true
end
local function loan(flag)
    if connected then call("leonidamp_clothing","lend",flag) end
end
local function resetLook()
    personal,work=nil,nil
    loan(false)
end
net.listen(channel.."outfit",function(data)
    if not supports(skin,"outfit") or not object(data) or not object(data.items) then return end
    personal=personal or skin.outfit()
    if not personal then return end
    work={items=data.items,variants=object(data.variants) or {}}
    loan(true)
    apply(work)
end)
life.every(1000,function()
    if not job then
        if personal and apply(personal) then resetLook() end
    elseif work then
        loan(true)
        local applied,total=skin.outfit_done()
        if total==0 or applied<total then apply(work) end
    end
end)
net.listen(channel.."wearing",function()
    net.send(channel.."worn",supports(skin,"outfit") and skin.outfit() or false)
end)
life.every(1000,function()
    if not job or not job.car then condition=1 return end
    if not supports(car,"health") then return end
    local health=car.health()
    if health and health.body<condition-0.01 then
        condition=health.body
        net.send(channel.."car",condition)
    end
end)
local function close(restore)
    job,layout,placement,deadline,vehicle,condition=nil,nil,nil,nil,nil,1
    dismiss()
    if active then active=false pcall(anim.stop) end
    if personal then
        if restore then apply(personal) end
        resetLook()
    end
    taskPanel()
    render()
end
LM.events.on("playerUnloaded",function() close(false) end)
life.listen("resource_stopping",function() close(true) end)
life.listen("resource_started",function() net.send(channel.."hello") end)
