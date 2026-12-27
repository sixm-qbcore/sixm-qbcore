local function language() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local word=LM.messages(language,Config.text.en)
local function warnUser(p,key) LM.ui.notify(p,word(key),"warning") end
local function problem(p,code)
    local fallback=Config.text.en.reasons
    local messages=language().reasons or fallback
    local key=tostring(code)
    LM.ui.notify(p,messages[key] or fallback[key] or messages.other,"error")
end
local function gaugeText(t)
    return word("gauge",{level=tostring(math.floor(t.level+0.5)),tank=Config.tank})
end

-- Persistent rows belong to registered vehicles. Street cars stay in memory.
local objects,levels,loading,busy={},{},{},{}
db.run("CREATE TABLE IF NOT EXISTS leonidamp_fuel(id INTEGER PRIMARY KEY, plate TEXT NOT NULL, level DOUBLE PRECISION NOT NULL)",{},function(_,err)
    if err then print("the levels can't be kept: "..tostring(err)) end
end)
local function tank(v)
    local id=v.id
    if levels[id] or loading[id] then return levels[id] end
    if v.street then
        levels[id]={street=true,plate="",level=Config.tank*math.random(Config.street.low,Config.street.high)/100}
        return levels[id]
    end
    loading[id]=true
    db.all("SELECT plate, level FROM leonidamp_fuel WHERE id = ?",{id},function(rows,err)
        loading[id]=nil
        if err or not rows then
            print("the tank of vehicle "..id.." can't be read: "..tostring(err))
            return
        end
        local row=rows[1]
        local saved=if row and row.plate==v.plate then tonumber(row.level) else nil
        levels[id]={plate=v.plate,saved=saved,level=math.clamp(saved or Config.tank*Config.fresh/100,0,Config.tank)}
    end)
    return nil
end
local upsert="INSERT INTO leonidamp_fuel(id, plate, level) VALUES(?, ?, ?) ON CONFLICT(id) DO UPDATE SET plate = excluded.plate, level = excluded.level"
local function commit(batch)
    db.transaction(batch,function(ok,reason)
        if not ok then print("levels not saved: "..tostring(reason)) return end
        for _,command in batch do
            local id,plate,amount=table.unpack(command.values)
            local current=levels[id]
            if current and current.plate==plate then current.saved=amount end
        end
    end)
end
local function save(id)
    local batch={}
    local function include(key,t)
        if not t or t.street or (t.saved and math.abs(t.level-t.saved)<=0.01) then return end
        table.insert(batch,{query=upsert,values={key,t.plate,t.level}})
        if #batch==50 then commit(batch) batch={} end
    end
    if id then include(id,levels[id])
    else for key,t in levels do include(key,t) end end
    if #batch>0 then commit(batch) end
end
local function observe(v)
    if not v.object or v.state~="out" or Config.without[v.model:lower()] then return end
    local previous=objects[v.object]
    if previous and not previous.street then return end
    objects[v.object]=v
    tank(v)
end
local function exists(v)
    if objects[v.object]~=v then return false end
    if v.street then
        if car_model(v.object)==v.model then return true end
        levels[v.id]=nil
    else
        local current,why=LM.vehicles.get(v.id)
        if objects[v.object]~=v then return false end
        if current then
            if current.object==v.object then return true end
        elseif why~="not_found" then return true end
    end
    objects[v.object]=nil
    return false
end
local function purge()
    local keep={}
    for _,v in table.clone(objects) do if exists(v) then keep[v.id]=true end end
    for id,t in levels do
        if not keep[id] and not busy[id] and (t.street or t.level==t.saved) then levels[id]=nil end
    end
end

local rides,driver,probes,display={},{},{},{}
local function leave(id)
    local trip=rides[id]
    if not trip then return end
    rides[id]=nil
    if driver[trip.object]==id then driver[trip.object]=nil end
    if trip.empty then LM.network.send(id,"leonidamp_fuel:hold",false) end
    local v=objects[trip.object]
    if v then save(v.id) end
end
local function street(id,object,time)
    local prev=probes[id]
    if not prev or prev.object~=object then
        probes[id]={object=object,start=time}
    elseif time-prev.start>=2 and type(car_model)=="function" then
        local model=car_model(object)
        if model and not Config.without[model:lower()] then
            objects[object]={object=object,id=-object,plate="",street=true,model=model}
        end
    end
end
local function dashboard(p,trip,t)
    local empty=t.level<=0
    if empty and trip.warning~="empty" then
        trip.warning="empty"
        LM.ui.notify(p,word("empty"),"error")
    elseif t.level>Config.tank*Config.low/100 then trip.warning=nil
    elseif not trip.warning then
        trip.warning="low"
        LM.ui.notify(p,word("low",{level=tostring(math.floor(t.level+0.5))}),"warning")
    end
    if empty or trip.empty then
        trip.empty=empty
        LM.network.send(p.source,"leonidamp_fuel:hold",empty)
    end
end
local function travel(p,entity,object)
    local id,time=p.source,now()
    local trip=rides[id]
    if trip and trip.object~=object then leave(id) trip=nil end
    if not object then return end
    if not objects[object] and Config.street then street(id,object,time) end
    local v=objects[object]
    if not v or (driver[object] and driver[object]~=id) then return end
    driver[object]=id
    local t=tank(v)
    if not trip then
        trip={object=object}
        rides[id]=trip
    elseif t and trip.zone==entity.zone then
        local metres=LM.sdk.distance(trip.last,entity.pos)
        if metres<=Config.fastest*(time-trip.time)+5 then
            t.level=math.max(0,t.level-metres/1000*Config.perKm)
        end
    end
    trip.last,trip.zone,trip.time=entity.pos,entity.zone,time
    v.position,v.zone=entity.pos,entity.zone
    if t then dashboard(p,trip,t) end
end
LM.lifecycle.every(1000,function()
    for _,p in LM.players.getPlayers() do
        local id=p.source
        local entity=player(id)
        local car=entity and entity.car
        local object=if type(car)=="table" then car.object else nil
        travel(p,entity,if object and car.driver==true and entity.pos then object else nil)
        local v=object and objects[object]
        local t=v and levels[v.id]
        local value=if t then math.ceil(t.level/Config.tank*100) else nil
        if display[id]~=value and type(call)=="function" then
            display[id]=value
            LM.core.vehicleHud(id,{fuel=value or false})
        end
    end
end)
LM.lifecycle.every(30000,function() save() end)
LM.lifecycle.every(60000,function() LM.events.thread(purge) end)
LM.events.on("vehicleEntered",function(_,v) observe(v) end)
LM.events.on("playerLoaded",function(p)
    for _,v in LM.garage.getVehicles(p) or {} do observe(v) end
end)
LM.events.on("ready",function() table.clear(objects) table.clear(display) end)
LM.events.on("playerUnloaded",function(_,_,id) leave(id) probes[id],display[id]=nil,nil end)
LM.lifecycle.listen("resource_stopping",function()
    save()
    for id in display do LM.core.vehicleHud(id,{fuel=false}) end
end)
LM.network.listen("leonidamp_fuel:old",function(id)
    if LM.player(id) and LM.events.cooldown(id,"old",60) then LM.ui.notify(id,word("old"),"error",10000) end
end)

local function able(p)
    return p.source and LM.player(p.source)==p and not p.metadata.cuffed and not p.metadata.isDead
end
local function vehicle(p,onFoot)
    local entity=p.source and player(p.source)
    if not entity then return nil,"noCar" end
    if type(entity.car)=="table" then
        if not entity.car.driver then return nil,"notDriver" end
        local v=objects[entity.car.object]
        if v then return v end
        return nil,"noFuel"
    end
    local best,limit=nil,Config.jerrycan.reach
    if onFoot then
        for _,v in objects do
            local d=LM.sdk.distance(v.position,entity.pos)
            if d<=limit and (v.zone or 0)==entity.zone then best,limit=v,d end
        end
    end
    return best,"noCar"
end
local function at(p,place)
    if not able(p) then warnUser(p,"unable") return false end
    local limit=math.max(Config.pump.reach,3+(tonumber(place.data.radius) or 0))
    if LM.character.isNear(p,place,limit) then return LM.discord.at(p,place) end
    warnUser(p,"walkedAway")
    return false
end
local function account(p,title,cost)
    local methods={}
    for _,key in Config.accounts do
        local value=LM.economy.getMoney(p,key)
        table.insert(methods,{label=word(key),right=LM.currency(value),value=key,disabled=value<cost})
    end
    return LM.ui.menu(p,{title=title,subtitle=LM.currency(cost),items=methods})
end
local function dispense(p,v,quantity,order)
    local fuel=tank(v)
    if not order then
        if not fuel then return warnUser(p,"wait") end
        if Config.tank-fuel.level<quantity then return warnUser(p,"full") end
    end
    local position=if order then player(p.source).pos else v.position
    local duration=if order then math.max(1500,Config.pump.ms*quantity) else Config.jerrycan.ms
    if not LM.ui.progress(p,{label=word("filling"),ms=duration}) then return warnUser(p,"stopped") end
    local paid,reason
    if order then
        if not at(p,order.place) then return end
        if vehicle(p,false)~=v or LM.sdk.distance(position,player(p.source).pos)>2 then return warnUser(p,"moved") end
        fuel=tank(v)
        if not fuel or Config.tank-fuel.level<quantity then return warnUser(p,"full") end
        paid,reason=LM.economy.removeMoney(p,order.account,order.total,word("reason"))
    else
        if not exists(v) or not able(p) or vehicle(p,true)~=v or LM.sdk.distance(v.position,position)>2 then
            return warnUser(p,"moved")
        end
        paid,reason=LM.inventory.removeItem(p,"jerrycan",1)
    end
    if not paid then return problem(p,reason) end
    fuel.level=math.min(Config.tank,fuel.level+quantity)
    levels[v.id]=fuel
    save(v.id)
    local values={litres=quantity,price=order and LM.currency(order.total)}
    LM.ui.notify(p,word(if order then "filled" else "poured",values),"success")
end
local function fill(p,v,amount,order)
    if busy[v.id] then return warnUser(p,"busy") end
    busy[v.id]=true
    local ok,err=pcall(dispense,p,v,amount,order)
    busy[v.id]=nil
    if not ok then error(err,0) end
end
local function pump(p,place)
    local price=tonumber(place.data.price)
    if not price or not (price>0 and price<=1000000) then price=Config.pump.price end
    local v,reason=vehicle(p,false)
    local t=v and tank(v)
    if v and not t then return warnUser(p,"wait") end
    if reason and reason~="noCar" then return warnUser(p,reason) end
    local rows={}
    if t then
        local space=math.floor(Config.tank-t.level)
        if space>0 then
            rows[1]={label=word("fill",{litres=space}),right=LM.currency(math.ceil(space*price)),icon="fuel",value=space}
            rows[2]={label=word("some"),icon="drop",value="some"}
        else rows[1]={label=word("full"),disabled=true} end
    end
    local can=Config.jerrycan.price
    if can then table.insert(rows,{label=word("buyCan"),right=LM.currency(can),value="can"}) end
    if #rows==0 then return warnUser(p,reason or "full") end
    local unit=if price%1==0 then LM.currency(price) else (LM.sdk.shared.config.currency or "$")..string.format("%.2f",price)
    local caption=(if t then gaugeText(t).." " else "")..word("priceHelp",{price=unit})
    local selected=LM.ui.menu(p,{title=place.label,subtitle=caption,items=rows})
    if not selected or not at(p,place) then return end
    if selected=="can" then
        local pay=account(p,word("buyCan"),can)
        if not pay then return true end
        if not at(p,place) then return end
        local ok,why=LM.inventory.buy(p,{{name="jerrycan",count=1,price=can}},pay,word("can"))
        if ok then LM.ui.notify(p,word("bought"),"success") else problem(p,why) end
        return
    end
    if selected=="some" then
        local space=math.floor(Config.tank-t.level)
        if space<1 then return warnUser(p,"full") end
        local input=LM.ui.input(p,{title=word("some"),fields={{name="litres",label=word("litres",{price=unit}),
            type="number",required=true,min=1,max=space,default=math.min(10,space)}}})
        if not input then return true end
        if not at(p,place) then return end
        selected=input.litres
    end
    local total=math.ceil(selected*price)
    local pay=account(p,word("fill",{litres=selected}),total)
    if not pay then return true end
    if at(p,place) then fill(p,v,selected,{place=place,account=pay,total=total}) end
end
LM.registry.registerPlaceType("fuel",{
    group="fuel",radius=6,icon="blip_store_gas_station",fields={price="what a litre costs here (else pump.price)"},
    label=function()return word("place")end,prompt=function()return word("prompt")end
},function(p,place) repeat local retry=pump(p,place) until not retry end)
LM.registry.registerItem("jerrycan",{weight=Config.jerrycan.weight,label=function()return word("can")end,
    description=function()return word("canHelp",{litres=Config.jerrycan.litres})end})
LM.registry.registerUsableItem("jerrycan",function(p)
    if not able(p) then return warnUser(p,"unable") end
    local v,reason=vehicle(p,true)
    if not v then return warnUser(p,reason) end
    if not exists(v) then return warnUser(p,"noCar") end
    fill(p,v,Config.jerrycan.litres,nil)
end)
LM.events.registerCommand(Config.command,{playersOnly=true,help=function()return word("help")end},function(ctx)
    local entity=player(ctx.source)
    local v=entity and type(entity.car)=="table" and objects[entity.car.object]
    local t=v and tank(v)
    LM.ui.notify(ctx.player,if t then gaugeText(t) else word("noFuel"),"info")
end)
