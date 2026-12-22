Kinds={}
KindOrder={"go","do","gather","turn","load","unload","deliver","sell"}
local K=Kinds
local function fields(extra,manual)
    local names=string.split("label spots map pick count level xp pay perKm marker markerColour markerSize by"," ")
    if manual then
        for _,k in {"prompt","seconds","gesture","prop","tool","wear"} do table.insert(names,k) end
    end
    for _,k in extra or {} do table.insert(names,k) end
    return names
end
function ItemLabel(k)
    return (LM.sdk.shared.items[k] or {}).label or k
end
function Listed(items)
    local names={}
    for i,v in items do names[i]=(v.count>1 and v.count.." x " or "")..ItemLabel(v.name) end
    return table.concat(names,", ")
end
local function simple() return {} end
K.go={fields=fields({"radius"}),defaults={by="both"},auto=true,act=simple}
K["do"]={fields=fields(nil,true),act=simple}
K.gather={fields=fields({"items","draw","stock","back"},true),defaults={pick="free"}}
function K.gather.missing(s)
    if #s.items+#s.draw==0 then return "noItems" end
end
function K.gather.ready(_,m,s)
    local v=s.items[1]
    if v and not m.player:canCarry(v.name,v.count) then return "noRoom" end
end
local function reward(pool,level)
    local total,last=0,nil
    for _,v in pool do if v.level<=level then total+=v.weight end end
    local cursor=math.random()*total
    for _,v in pool do
        if v.level>level then continue end
        last=v
        cursor-=v.weight
        if cursor<0 then return v end
    end
    return last
end
function K.gather.act(_,m,s)
    local items=table.clone(s.items)
    local extra=#s.draw>0 and reward(s.draw,m.level)
    if extra and extra.name~="" then table.insert(items,{name=extra.name,count=extra.count}) end
    if not items[1] then return {said={"gotNothing"}} end
    return {give=items,said={"found",{items=Listed(items)}}}
end
local function batch(m,s)
    for _,row in s.recipes do
        if #row.take==0 then continue end
        local n=s.batch
        for _,item in row.take do n=math.min(n,m.player:itemCount(item.name)//item.count) end
        if n>0 then return row,n end
    end
    return nil,0
end
local function scale(entries,n)
    local out={}
    for i,row in entries do out[i]={count=n*row.count,name=row.name} end
    return out
end
K.turn={fields=fields({"recipes","batch"},true),defaults={seconds=6,pick="free"},open=true}
function K.turn.missing(s)
    if not s.recipes[1] then return "noRecipes" end
    for _,row in s.recipes do if not row.take[1] then return "noItems" end end
end
function K.turn.pending(_,m,s) return batch(m,s)~=nil end
function K.turn.ready(_,m,s) if not batch(m,s) then return "nothingToTurn" end end
function K.turn.act(_,m,s)
    local recipe,n=batch(m,s)
    if not recipe then return nil end
    return {times=n,give=scale(recipe.give,n),take=scale(recipe.take,n)}
end
local function vehicle(r,m,s)
    if s.into=="car" and r.job.car~="" and not Rounds.carNear(r,m) then return "bringCar" end
    return nil
end
local function stock(r,m,s)
    if s.item and s.item~="" then return m.player:itemCount(s.item) end
    return r.cargo[s.cargo] or 0
end
local function cargo(s)
    if s.cargo=="" and (not s.item or s.item=="") then return "noCargo" end
end
local function available(r,m,s) return stock(r,m,s)>0 end
K.load={fields=fields({"cargo","per","into"},true),defaults={pick="free",count=1,gesture="pickup",pay=0},ready=vehicle,missing=cargo}
function K.load.act(_,_,s)
    return {said={"loaded",{count=s.per,cargo=s.cargo}},cargo={[s.cargo]=s.per}}
end
K.unload={fields=fields({"cargo","per","into"},true),defaults={pick="free",gesture="putdown"},
    open=true,ready=vehicle,pending=available,missing=cargo}
function K.unload.act(r,m,s)
    local count=math.min(stock(r,m,s),s.per)
    return {times=count,cargo={[s.cargo]=-count}}
end
K.deliver={fields=fields({"cargo","item","per","into","tip","limit","late","damage"},true),
    defaults={pick="random",seconds=3,gesture="putdown"},pending=available,missing=cargo}
function K.deliver.ready(r,m,s)
    if not available(r,m,s) then return "nothingToDeliver" end
    if s.item=="" then return vehicle(r,m,s) end
    return nil
end
function K.deliver.act(r,m,s)
    local n=math.min(stock(r,m,s),s.per)
    local result={times=n,tip=s.tip,part=1}
    if s.item=="" then result.cargo={[s.cargo]=-n} else result.take={{name=s.item,count=n}} end
    local message="delivered"
    if s.limit>0 then
        local remaining=s.limit-(now()-r.since)
        if remaining>=0 then result.tip=math.floor(s.tip*(0.25+0.75*remaining/s.limit))
        else result.tip=0 result.part=1-s.late/100 message="deliveredLate" end
    end
    if r.object then result.part*=1-s.damage/100*(1-r.health) end
    result.said={message,{tip=LM.currency(result.tip)}}
    return result
end

local market={}
local function quote(r,price)
    local id=table.concat({r.job.id,r.step,price.name},"/")
    local last=market[id]
    local count=last and math.max(0,last.volume-(now()-last.time)/60*price.back) or 0
    return count,id
end
function K.offers(r,m,s)
    local rows={}
    for _,rate in s.prices do
        local n=math.min(500,m.player:itemCount(rate.name))
        if n<=0 then continue end
        local volume=quote(r,rate)
        local value=0
        for k=0,n-1 do
            local unit=rate.max*(1-rate.drop/100*(volume+k))
            value+=math.max(rate.min,unit)
        end
        table.insert(rows,{price=rate,name=rate.name,count=n,worth=math.floor(value+0.001)})
    end
    return rows
end
function K.noteSale(r,entries,sign)
    for _,offer in entries do
        local volume,id=quote(r,offer.price)
        market[id]={time=now(),volume=math.max(0,volume+offer.count*sign)}
    end
end
function K.forgetSales()
    local cutoff=now()-21600
    for id,record in market do if record.time<cutoff then market[id]=nil end end
end
K.sell={fields=fields({"prompt","prices"}),defaults={pick="free"},open=true,menu=true}
function K.sell.missing(s) if #s.prices==0 then return "noPrices" end end
function K.sell.pending(r,m,s) return #K.offers(r,m,s)>0 end
function K.sell.ready(r,m,s) if not K.sell.pending(r,m,s) then return "nothingToSell" end end
local function customFields(list)
    local out={}
    if type(list)~="table" or #list>12 then return out end
    for _,f in list do
        if type(f)~="table" or type(f.name)~="string" or #f.name>30 or not table.find({"text","number","check"},f.type) then continue end
        table.insert(out,{name=f.name,type=f.type,label=tostring(f.label or f.name):sub(1,60),default=f.default,
            min=tonumber(f.min),max=tonumber(f.max) or (f.type=="text" and 100 or nil)})
    end
    return out
end
local function register(def)
    if type(def)~="table" or type(def.resource)~="string" or type(def.name)~="string" then return false end
    local id=def.resource..":"..def.name
    if #id>60 or not id:match("^[%w_-]+:[%w_-]+$") then return false end
    local handler={resource=def.resource,fields=fields(nil,true),ownFields=customFields(def.fields),
        label=tostring(def.label or def.name):sub(1,60),open=def.untilDone==true}
    function handler.act(r,m,s,point)
        local request={kind=def.name,job=r.job.id,step=r.step,round=r.loop,test=r.test,level=m.level,
            citizenid=m.player.citizenid,source=m.player.source,own=s.own,spot={x=point[1],y=point[2],z=point[3]}}
        local ok,reply=call(handler.resource,"farmStep",request)
        if ok==true then return {done=type(reply)=="table" and reply.done==true} end
        return nil,type(reply)=="string" and reply:sub(1,200) or nil
    end
    if not table.find(KindOrder,id) then table.insert(KindOrder,id) end
    K[id]=handler
    return true
end
if type(provide)=="function" then
    provide("addStepKind",register)
    provide("round",function(id) return Rounds.about(id) end)
    provide("jobs",function()
        local rows={}
        for i,j in Jobs.sorted() do rows[i]={label=j.label,live=j.live,id=j.id} end
        return rows
    end)
end
