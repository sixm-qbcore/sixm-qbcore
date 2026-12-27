-- LeonidaMP workshop. Static vehicle catalogs and notices ship alongside this module.
local X,E,N,L=LM.players,LM.events,LM.network,LM.lifecycle
local prefix="leonidamp_mechanic:"
local function emitTo(src,k,...) N.send(src,prefix..k,...) end
local function listen(k,f) N.listen(prefix..k,f) end
local fallback=Config.text.en
local function language() return Config.text[LM.locale(Config.locale)] or fallback end
local say=LM.messages(language,fallback)
local function tr(section,k)
    return (language()[section] or {})[k] or fallback[section][k] or k
end
local function word(k) return tr("page",k) end
local function hash(v)
    if type(v)~="string" or #v>10 then return nil end
    local digits=v:lower():gsub("^0x",""):gsub("^0+","")
    if #digits<=8 then return digits:match("^%x+$") end
end
local function joaat(s)
    local function mix(n,bits) return bit32.band(n+bit32.lshift(n,bits),0xffffffff) end
    local n=0
    for i=1,#s do
        n=mix(n+s:byte(i),10)
        n=bit32.bxor(n,bit32.rshift(n,6))
    end
    n=mix(n,3)
    return string.format("%x",mix(bit32.bxor(n,bit32.rshift(n,11)),15))
end
local function pair(row)
    if type(row)=="table" then return hash(row[1]),hash(row[2]) end
end
local function inspect(value)
    if type(value)~="table" or type(value.parts)~="table" then return nil end
    local kit=hash(value.kit)
    if not kit or #value.parts<1 or #value.parts>256 then return nil end
    local map={}
    for _,row in value.parts do
        local slot,item=pair(row)
        if not slot or not item then return nil end
        if not map[slot] then map[slot]=item end
    end
    return {kit=kit,parts=map}
end

local palette,index,common,blocked={},{},{},{}
local function swatch(row,group)
    local id=row[1]
    table.insert(palette,{id=id,group=group,hex=group and Measured[id] or row[2],fr=row[3],en=not group and row[4] or nil})
    index[id]=#palette
end
for _,family in Colours do for _,item in family.colours do swatch(item,family.id) end end
local paints=#palette
for _,item in Finishes do swatch(item,nil) end
local function colour(i)
    local p=palette[i]
    if LM.locale(Config.locale)=="fr" then return p.fr end
    return p.en or (p.id:gsub("_"," "):gsub("^%l",string.upper))
end
for _,group in Drawers do
    for _,part in group.lines do
        part.key=joaat(part.slot)
        if part.extra then part.extraKey=joaat(part.extra[1]) end
    end
end
for kit,items in Refused do
    blocked[kit]={}
    for h in items:gmatch("%x+") do blocked[kit][h]=true end
end
local function reject(kit,h,id)
    local list=blocked[kit] or {}
    blocked[kit]=list
    if not list[h] then list[h]={id=id}
    elseif list[h]~=true and list[h].id~=id then list[h]=true end
end
local function parts(list,groups,counts)
    for _,group in groups or {} do
        local style=group[1]
        for h in group[2]:gmatch("%x+") do
            counts[style]=(counts[style] or 0)+1
            table.insert(list,{h=h,tag=style,n=counts[style]})
        end
    end
end
local function catalogue(def,kit)
    if def.parts then
        local result,counts={},{}
        parts(result,(Models[kit] or {})[def.parts],counts)
        parts(result,Common[def.parts],counts)
        return result
    end
    if common[def.id] then return common[def.id] end
    local out={}
    local function add(id,row)
        row.h=joaat(def.name..id)
        table.insert(out,row)
    end
    if def.colours then
        for i=1,paints do
            local id=palette[i].id
            add(id,{c=i,x=def.extra and joaat(def.extra[2]..id) or nil})
        end
    elseif def.made then
        local selected={}
        for id in (Made[def.made] or ""):gmatch("[%w_]+") do selected[id]=true end
        for i=paints+1,#palette do
            local id=palette[i].id
            if selected[id] then add(id,{c=i}) end
        end
    elseif def.wraps then
        for _,finish in {"gloss","matte","met","chrome","flip"} do
            for id in (Wraps[finish] or ""):gmatch("[%w_]+") do
                if index[id] then add(finish.."_"..id,{c=index[id],tag=finish}) end
            end
        end
    elseif def.choices then
        for i,v in def.choices do
            local row={n=i,hex=v[2]}
            if not def.numbered and not row.hex then row.label=tr("choices",v[1]) end
            add(v[1],row)
        end
    end
    common[def.id]=out
    return out
end
local function menuLine(group,d,kit,current)
    if not current and (d.colours or d.made or d.under) then return end
    local options,own={},nil
    for _,o in catalogue(d,kit) do
        if current~=o.h and blocked[kit] and blocked[kit][o.h]==true then continue end
        table.insert(options,o)
        if current==o.h then own=#options end
    end
    if not own then table.insert(options,1,{first=true,h=current}) own=1 end
    if #options<2 then return end
    local key=d.under or d.id
    local label=tr("parts",d.id)
    local full=(language().full or fallback.full)[key] or tr("parts",key)
    if d.under then full..=", "..label:lower()
    elseif group=="materials" then full..=", "..tr("drawers",group):lower() end
    return {def=d,drawer=group,options=options,own=own,label=label,full=full,tried={}}
end
local function describe(line,i)
    local o,d=line.options[i],line.def
    if o.first then return word(not o.h and d.parts and "none" or "own") end
    if o.c then return colour(o.c)..(o.tag and ", "..tr("styles",o.tag):lower() or "") end
    if o.hex then
        local k=d.choices[o.n][1]
        local base,n=k:match("^(.-)_(%d+)$")
        if base then return tr("hues",base).." "..tonumber(n).." %" end
        return tr("hues",k)
    end
    if o.tag then return tr("styles",o.tag).." "..o.n end
    return o.label or (word("option"):gsub("{n}",tostring(o.n)))
end
local function encode(line)
    local d,choices=line.def,line.options
    local row={id=d.id,view=d.view,under=d.under,drawer=line.drawer,label=line.label,own=line.own,
        price=LM.currency(d.price),count=#choices,named=d.made~=nil or nil}
    local first=1
    if choices[1].first then row.first=describe(line,1) first=2 end
    local ranges,start,prev,style={},nil,nil,nil
    local function flush() if start then table.insert(ranges,start.."-"..prev) end end
    for i=first,#choices do
        local v=choices[i]
        if v.c then
            if not prev or prev+1~=v.c then flush() start=v.c end
            prev=v.c
        elseif d.choices then
            row.steps=d.numbered
            row.names=row.names or {}
            table.insert(row.names,describe(line,i))
            if v.hex then row.hex=row.hex or {} table.insert(row.hex,v.hex) end
        end
        if v.tag then
            if v.tag~=style then
                style=v.tag
                row.tags=row.tags or {}
                table.insert(row.tags,{label=tr("styles",style),count=0})
            end
            row.tags[#row.tags].count+=1
        end
    end
    flush()
    if #ranges>0 then row.swatches=table.concat(ranges," ") end
    return row
end
local function colours()
    local groups,names,codes={},{},{}
    for i,p in palette do
        names[i]=colour(i)
        codes[i]=p.hex:sub(2)
        if p.group and (not groups[#groups] or groups[#groups].id~=p.group) then
            table.insert(groups,{from=i,id=p.group,label=tr("groups",p.group)})
        end
    end
    return {groups=groups,paints=paints,names=table.concat(names,"|"),hexes=table.concat(codes,"|")}
end

local active,claimed,reserved,ready,papers,offers={},{},{},{},{},{}
local serial,seq=0,0
local function present(p)
    return p.source~=nil and X.getPlayer(p.source)==p and not p.metadata.isDead
end
local function duty(m,place)
    if not present(m) or m.metadata.cuffed then return false end
    local company=place.data.company
    return m.job.type==Config.jobs and m.job.onDuty==true and (company==nil or company==m.job.name)
        and m:isNear(place,Config.distance) and player(m.source).zone==0
end
local function bay(p,place)
    local radius=math.max(Config.bay,3+(tonumber(place.data.radius) or 0))
    return p.pos and LM.sdk.distance(p.pos,place)<=radius
end
local function occupants(vehicle)
    local occupied=false
    for _,p in players() do
        if type(p.car)~="table" or p.car.object~=vehicle then continue end
        occupied=true
        if p.car.driver==true then return p,true end
    end
    return nil,occupied
end
local function driver(j)
    local p=occupants(j.object)
    if not p then return nil,"needDriver" end
    if p.id==j.m.source or p.id==j.client.source then return p.id end
    return nil,"other"
end
local pending,repairs={},{}
local function resolve(pool,id,code,result)
    local item=pool[id]
    if item then pool[id]=nil item.reply(code,result) end
end
local function await(pool,id,src,ms,order)
    return E.await(function(reply)
        local item={reply=reply,src=src}
        pool[id]=item
        if order then emitTo(src,"car",id,order) end
        L.after(ms,function()
            if pool[id]==item then resolve(pool,id,"cant") end
        end)
    end)
end
local function request(src,order)
    seq+=1
    return await(pending,seq,src,6000,order)
end
listen("done",function(src,id,status,payload)
    if type(id)~="number" or not pending[id] or pending[id].src~=src then return end
    local accepted={ok=true,old=true,noCar=true,moving=true,cant=true}
    resolve(pending,id,accepted[status] and status or "cant",payload)
end)
local function repair(src)
    local id=call("leonidamp_repair","repair",src)
    return type(id)=="number" and await(repairs,id,src,9000)== "ok"
end
L.listen("leonidamp_repair:answer",function(id,status) resolve(repairs,id,status) end)
local function price(j)
    local items,total={},0
    local function add(i,label,n)
        table.insert(items,{label=label,line=i,price=n})
        total+=n
    end
    if j.repair then add(nil,say("repair"),j.repairPrice) end
    for i,line in j.lines do
        if line.own==j.at[i] then continue end
        add(i,say("line",{part=line.full,what=describe(line,j.at[i])}),line.def.price)
    end
    return items,total
end
local function driverText(j)
    local p,busy=occupants(j.object)
    local values={name=j.client.fullname}
    if not p then return busy and say("needDriver",values) or word("wheelNone") end
    if p.id==j.m.source then return word("wheelYou") end
    if p.id==j.client.source then return (word("wheel"):gsub("{(name)}",values)) end
    return say("other",values)
end
local function update(j,sheet)
    if j.over or not j.m.source then return end
    local rows,total=price(j)
    for _,r in rows do r.price=LM.currency(r.price) end
    local p=occupants(j.object)
    j.wheel=driverText(j)
    emitTo(j.m.source,"page",{sheet=sheet,state={
        wheel=j.wheel,driver=p and p.id or nil,told=j.told,at=j.at,bill=rows,ready=#rows>0,
        repair=j.repair,labour=j.labour,labourText=LM.currency(j.labour),total=LM.currency(#rows>0 and total+j.labour or 0),
        waiting=j.quote~=nil,fitting=j.fitting==true}})
end
local function display(j)
    local words=table.clone(fallback.page)
    for k,v in language().page or {} do words[k]=v end
    local values={name=j.client.fullname}
    words.waiting=words.waiting:gsub("{(name)}",values)
    local groups={{id="repair",icon="repair",label=tr("drawers","repair")}}
    for _,g in Drawers do table.insert(groups,{id=g.id,label=tr("drawers",g.id),icon=g.icon,view=g.view}) end
    local lines={}
    for i,line in j.lines do lines[i]=encode(line) end
    update(j,{id=j.id,words=words,theme=LM.sdk.shared.config.theme,vehicle=j.label,papers=j.papers,
        client=j.client==j.m and words.self or (words.client:gsub("{(name)}",values)),
        body=j.body and math.floor(j.body*100+0.5),windows=j.windows,doors=j.doors,
        repairPrice=j.repairPrice>0 and LM.currency(j.repairPrice) or nil,readable=j.kit~=nil,spot=j.spot,
        drawers=groups,lines=lines,swatches=colours(),labour=Config.labour})
end

local function slot(line) return line.real or line.def.key end
local function build(j)
    local order={what="fit",kit=j.kit,put={},off=table.clone(j.off)}
    local required,used={},{}
    local function equip(k,v)
        table.insert(order.put,{k,v})
    end
    for i,line in j.lines do
        if j.at[i]==line.own then continue end
        local v=line.options[j.at[i]]
        local k=slot(line)
        used[k]=true
        equip(k,v.h)
        table.insert(required,v.h)
        if v.x then equip(line.def.extraKey,v.x) end
    end
    for i in j.touched do
        local line=j.lines[i]
        local k=slot(line)
        if used[k] then continue end
        if not j.worn[k] then
            for v in line.tried do table.insert(order.off,v) end
        else
            used[k]=true
            equip(k,j.worn[k])
            local extra=line.def.extraKey
            if extra and j.worn[extra] then equip(extra,j.worn[extra]) end
        end
    end
    return order,required
end
local function verify(j,required,reply,preview)
    local installed,missing={},false
    if type(reply)=="table" then
        for _,row in reply do
            local k,v=pair(row)
            if k and v then installed[v]=k end
        end
    end
    for _,v in required do if not installed[v] then missing=true end end
    for i in j.touched do
        local line=j.lines[i]
        if line.own==j.at[i] then continue end
        local v=line.options[j.at[i]].h
        if installed[v] then line.real=installed[v]
        elseif preview and table.find(required,v) then
            reject(j.kit,v,j.client.citizenid)
            j.at[i]=line.own
            j.again=true
            j.told=say("refusedPart")
        end
    end
    return not missing
end
local function apply(object,order)
    if #order.put>0 then return set_car_looks(object,{kit=order.kit,parts=order.put}) end
end
local function preview(j)
    if j.fitting then j.again=true return end
    j.fitting=true
    update(j)
    E.thread(function()
        repeat
            j.again=false
            local order,required=build(j)
            local src,why=driver(j)
            if src then
                local result,reply=request(src,order)
                if j.over then return end
                if result=="ok" then verify(j,required,reply,true) else j.told=say(result) end
            elseif select(2,occupants(j.object)) or #order.put==0 then j.told=say(why,{name=j.client.fullname})
            elseif not apply(j.object,order) then j.told=say("cant") end
        until not j.again
        j.fitting=false
        update(j)
    end)
end
local restoring={}
local function restore(object,order)
    local p=occupants(object)
    if p then emitTo(p.id,"back",order) end
    apply(object,order)
end
local function confirmed(object,order)
    local current=inspect(car_looks(object))
    if not current then return true end
    for _,row in order.put do if current.parts[row[1]]~=row[2] then return false end end
    for _,v in current.parts do if table.find(order.off,v) then return false end end
    return true
end
L.every(3000,function()
    for object,r in table.clone(restoring) do
        if not car_model(object) then restoring[object]=nil
        elseif not confirmed(object,r.order) then
            r.count=0
            restore(object,r.order)
        else
            r.count+=1
            if r.count>=4 then restoring[object]=nil LM.core.holdLooks(object,false) end
        end
    end
end)
local function hood(j,on)
    if on and not j.hood then
        local p=occupants(j.object)
        j.hood=p and p.id or j.m.source
        if j.hood then emitTo(j.hood,"hood",j.object,true) end
    elseif j.hood and not on then
        emitTo(j.hood,"hood",j.object,false)
        j.hood=nil
    end
end
local function close(j)
    hood(j,false)
    j.over=true
    active[j.m.citizenid],claimed[j.client.citizenid],reserved[j.object]=nil,nil,nil
    if j.m.source then emitTo(j.m.source,"page",false) end
end
local function cancel(j,worker,customer)
    if j.over then return end
    if j.paying then j.deferred={worker=worker,customer=customer} return end
    close(j)
    if next(j.touched) or #j.off>0 then
        for i,line in j.lines do j.at[i]=line.own end
        local order=build(j)
        restoring[j.object]={count=0,order=order}
        restore(j.object,order)
    else LM.core.holdLooks(j.object,false) end
    if worker and j.m.source then j.m:notify(say(worker,{name=j.client.fullname}),"warning") end
    if customer and j.m~=j.client and j.client.source then j.client:notify(say(customer),"warning") end
end
L.every(1000,function()
    for _,j in table.clone(active) do
        local p=occupants(j.object)
        if not duty(j.m,j.place) then cancel(j,"overSelf","overMechanic")
        elseif not present(j.client) or not j.client:isNear(j.place,Config.distance) then cancel(j,"overClient","overClientSelf")
        elseif not car_model(j.object) or p and not bay(p,j.place) then cancel(j,"overCar","overCarClient")
        elseif not j.working and driverText(j)~=j.wheel then update(j) end
    end
end)
local function credit(p,w,n,why)
    if n<=0 then return false end
    local paid,err=p:addMoney(w,n,say(why))
    if not paid then print("[mechanic] outstanding credit",p.citizenid,n,w,why,err) end
    return paid==true
end
local function split(j,parts,labour)
    local cfg=Config.money
    local function portion(n,percent) return math.floor(n*math.clamp(percent,0,100)/100) end
    local available=parts-portion(parts,cfg.supplier)+labour
    local org=LM.sdk.shared.jobs[j.company]
    local share=org and org.society and portion(available,cfg.company) or 0
    if share>0 then
        local ok,err=LM.society.add(j.company,share,say("companyReason",{name=j.m.fullname}))
        if not ok then print("[mechanic] company credit outstanding",j.company,share,err) end
    end
    local wage=available-share
    if credit(j.m,cfg.account,wage,"reason") then j.m:notify(say("earned",{amount=LM.currency(wage)}),"success") end
end
local function resume(j)
    j.quote,j.working=nil,nil
    if j.deferred then return cancel(j,j.deferred.worker,j.deferred.customer) end
    display(j)
end
-- The broken parts of a repair that was made and paid.
local function salvage(j)
    local rule=Config.scrap
    if not rule or not LM.sdk.shared.items[rule.item] then return end
    local n=math.floor(rule.body*(1-(j.body or 1))+rule.door*(j.doors or 0)+0.5)
    if n<=0 then return end
    local ok=j.m:addItem(rule.item,n)
    if ok then j.m:notify(say("scrap",{count=n,item=LM.sdk.shared.items[rule.item].label}),"info")
    else j.m:notify(say("scrapLeft"),"warning") end
end
local function complete(j,q,w,src)
    close(j)
    apply(j.object,build(j))
    LM.core.holdLooks(j.object,false)
    local refund=0
    if q.repair>0 and not repair(src) then
        refund=q.repair
        if credit(j.client,w,refund,"backReason") then j.client:notify(say("repairBack",{price=LM.currency(refund)}),"warning") end
    end
    local args={price=LM.currency(q.total-refund)}
    j.client:notify(say("paid",args),"success")
    -- The receipt, in the list of their phone (leonidamp_phone).
    pcall(call,"leonidamp_phone","notify",j.client.citizenid,{app="cars",title=(j.m.job or {}).label or j.m.fullname,text=say("paid",args),quiet=true})
    if j.client~=j.m then j.m:notify(say("done",args),"success") end
    split(j,q.sum-refund,q.labour)
    if q.repair>0 and refund==0 then salvage(j) end
end
local function work(j,q,w)
    local m,p=j.m,j.client
    local replace={name=p.fullname}
    local function abort(message)
        m:notify(message,"warning")
        if m~=p then p:notify(message,"warning") end
        resume(j)
    end
    j.working=true
    if m~=p then
        emitTo(m.source,"page",false)
        m:notify(say("agreed",replace),"info")
    end
    local done=m:progress({ms=Config.ms,label=say("working"),stop=function() return j.over==true end})
    if j.over then return end
    if not done then return abort(say("stopped")) end
    local src,why=driver(j)
    if src and #q.required>0 then
        local status,reply=request(src,q.order)
        if j.over then return end
        if status~="ok" then why=status
        elseif not verify(j,q.required,reply,false) then why="refusedPart"
        else src,why=driver(j) end
    end
    if why then return abort(say("failed").." "..say(why,replace)) end
    j.paying=true
    local paid,err=p:removeMoney(w,q.total,say("reason"))
    j.paying=nil
    if paid then return complete(j,q,w,src) end
    if err=="timeout" then print("[mechanic] unconfirmed payment",p.citizenid,q.total,w) end
    p:notify(say(err=="timeout" and "unsure" or "noMoney"),"error")
    if p~=m then m:notify(say("cantPay",replace),"warning") end
    resume(j)
end
local function quote(j)
    local lines,subtotal=price(j)
    local src,reason=driver(j)
    local p=j.client
    local vars={name=p.fullname}
    j.told=nil
    if #lines==0 then j.told=say("nothing")
    elseif j.fitting then j.told=say("again")
    elseif not src then j.told=say(reason,vars) end
    if j.told then return update(j) end
    local q={sum=subtotal,labour=j.labour,total=subtotal+j.labour,repair=j.repair and j.repairPrice or 0}
    q.order,q.required=build(j)
    j.quote=q
    if j.labour>0 then table.insert(lines,{label=say("labour"),price=j.labour}) end
    local items={}
    for i,row in lines do items[i]={label=row.label,right=LM.currency(row.price),disabled=true} end
    for _,w in Config.accounts do
        local balance=p:getMoney(w)
        table.insert(items,{label=say(w),value=w,description=LM.currency(balance),right=LM.currency(q.total),disabled=balance<q.total})
    end
    if p==j.m then emitTo(p.source,"page",false) else update(j) end
    local account=p:menu({items=items,at=#lines+1,timeout=Config.wait,back=false,hold=true,
        title=say("quoteTitle",{name=j.m.fullname,price=LM.currency(q.total)}),subtitle=say("quoteHelp")})
    if j.over or j.quote~=q then
        if account and p.source then p:notify(say("gone"),"warning") end
    elseif not table.find(Config.accounts,account) then
        j.told=say("no",vars)
        resume(j)
    else work(j,q,account) end
end

local function prepare(j,details)
    local looks=inspect(details.looks)
    local saved=inspect(car_looks(j.object))
    local restoreJob=restoring[j.object]
    restoring[j.object]=nil
    if not looks then return end
    local kit,worn=looks.kit,looks.parts
    j.kit,j.worn=kit,worn
    if saved and saved.kit==kit then
        for k,v in worn do worn[k]=saved.parts[k] or v end
    end
    if restoreJob and restoreJob.order.kit==kit then
        j.off=restoreJob.order.off
        for _,row in restoreJob.order.put do worn[row[1]]=row[2] end
        for k,v in worn do if table.find(j.off,v) then worn[k]=nil end end
    end
    for _,group in Drawers do
        for _,d in group.lines do
            local row=menuLine(group.id,d,kit,worn[d.key])
            if row then table.insert(j.lines,row) table.insert(j.at,row.own) end
        end
    end
end
local function damage(j,details)
    local body=tonumber(details.body)
    if body and body==body then j.body=math.clamp(body,0,1) end
    local mask=LM.sdk.int(details.broken,0,65535) or 0
    mask=call("leonidamp_repair","broken",j.object,mask) or mask
    j.windows,j.doors=0,0
    for bit=0,7 do
        j.windows+=bit32.extract(mask,bit)
        j.doors+=bit32.extract(mask,8+bit)
    end
    local _,err=call("leonidamp_repair","repair",0)
    local rates=Config.repair
    j.repairPrice=0
    if err==nil and j.body and (j.body<0.999 or mask>0) then
        j.repairPrice=math.floor(rates.base+rates.body*(1-j.body)+rates.window*j.windows+rates.door*j.doors)
    end
end
local function begin(m,p,place,object)
    if m~=p then
        m:notify(say("asking",{name=p.fullname}),"info")
        if not p:confirm(say("offerTitle",{name=m.fullname}),say("offer")) then
            return m:notify(say("declined",{name=p.fullname}),"warning")
        end
    end
    if not p.source then return end
    local status,details=request(p.source,{what="read"})
    if not present(p) or not duty(m,place) or not LM.discord.at(m,place) then return end
    if status~="ok" or type(details)~="table" then return m:notify(say(status=="ok" and "cant" or status),"warning") end
    local d=occupants(object)
    if not d or d.id~=p.source or not bay(d,place) then return m:notify(say("empty"),"warning") end
    serial+=1
    local j={m=m,client=p,object=object,company=m.job.name,id=serial,place=place,off={},lines={},at={},worn={},touched={},
        repair=false,labour=math.clamp(Config.labour.usual,Config.labour.min,Config.labour.max),
        spot={x=d.pos.x,y=d.pos.y,z=d.pos.z,heading=tonumber(details.heading) or 0}}
    prepare(j,details)
    damage(j,details)
    local doc=papers[object]
    if LM.core.holdLooks(object,true)~=true then j.papers=say("noPapers")
    elseif doc then j.label=doc.label j.papers=say("papers",{plate=doc.plate}) end
    active[m.citizenid],claimed[p.citizenid],reserved[object]=j,j,j
    if p~=m then p:notify(say("accepted",{name=m.fullname}),"info") end
    display(j)
end
local function selectVehicle(m,place)
    local candidates={}
    for _,d in players() do
        if d.zone~=0 or type(d.car)~="table" or d.car.driver~=true or not bay(d,place) then continue end
        local p=X.getPlayer(d.id)
        if p and present(p) then
            local object=d.car.object
            table.insert(candidates,{label=p.fullname,right=(papers[object] or {}).label,value={client=p,object=object}})
        end
    end
    if #candidates==0 then m:notify(say("empty"),"info") return end
    local pick=if #candidates==1 then candidates[1].value else m:menu({items=candidates,title=say("which")})
    if not pick or not duty(m,place) then return end
    local id,o=pick.client.citizenid,pick.object
    if reserved[o] then return m:notify(say("busyCar"),"warning") end
    if claimed[id] then return m:notify(say("busyClient",{name=pick.client.fullname}),"warning") end
    claimed[id],reserved[o]=true,true
    local ok,err=pcall(begin,m,pick.client,place,o)
    if claimed[id]==true then claimed[id]=nil end
    if reserved[o]==true then reserved[o]=nil end
    if not ok then error(err,0) end
end
provide("atWork",function(src,place)
    local m=X.getPlayer(src)
    if not m or type(place)~="table" or not duty(m,place) then return false end
    if not ready[src] then m:notify(say("noPage"),"warning") return false end
    local id=m.citizenid
    local j=active[id]
    if j then
        if not j.working and (not j.quote or j.client~=m) then display(j) end
    elseif offers[id] or not E.cooldown(src,"desk",2) then m:notify(say("slowDown"),"warning")
    else
        offers[id]=true
        E.thread(function()
            local ok,err=pcall(selectVehicle,m,place)
            offers[id]=nil
            if not ok then error(err,0) end
        end)
    end
    return true
end)
local function pick(j,i,value)
    local line=type(i)=="number" and j.lines[i]
    local n=line and LM.sdk.int(value,1,#line.options)
    if not n or n==j.at[i] then return end
    j.at[i],j.touched[i],j.told=n,true,nil
    if n~=line.own then
        line.tried[line.options[n].h]=true
        for k,other in j.lines do
            if k~=i and slot(other)==slot(line) then j.at[k]=other.own end
        end
    end
    preview(j)
end
listen("do",function(src,id,action,a,b)
    local m=X.getPlayer(src)
    local j=m and active[m.citizenid]
    if not j or id~=j.id or type(action)~="string" then return end
    if action=="hood" then return hood(j,a==true and not j.working) end
    if j.working then return end
    if action=="end" then return cancel(j,nil,"overEnd") end
    if j.quote then
        if action=="withdraw" and j.client~=m then j.quote=nil update(j) end
        return
    end
    if not duty(m,j.place) or not LM.discord.at(m,j.place) then return end
    if action=="pick" then return pick(j,a,b) end
    if action=="quote" then return E.thread(quote,j) end
    if action=="repair" then j.repair=a==true and j.repairPrice>0
    elseif action=="labour" then
        local n=LM.sdk.int(a,Config.labour.min,Config.labour.max)
        if not n then return end
        j.labour=n
    else return end
    j.told=nil
    update(j)
end)
listen("ready",function(src) ready[src]=true end)
L.listen("player_left",function(p)
    ready[p.id]=nil
    for id,item in table.clone(pending) do if item.src==p.id then resolve(pending,id,"noCar") end end
end)
E.on("vehicleEntered",function(_,v)
    if v.object then papers[v.object]={label=v.label,plate=v.plate} end
end)
E.on("playerUnloaded",function(p)
    for id,j in table.clone(active) do
        if id==p.citizenid then cancel(j,nil,"overMechanic")
        elseif j.client.citizenid==p.citizenid then cancel(j,"overClient") end
    end
end)
L.listen("resource_stopping",function()
    for _,j in table.clone(active) do
        if not j.paying then cancel(j) LM.core.holdLooks(j.object,false) end
    end
end)