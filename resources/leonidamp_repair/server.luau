local shop=Config.shop
local function dictionary()return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say=LM.messages(dictionary,Config.text.en)
local function send(p,key,kind,args,ms) LM.ui.notify(p,say(key,args),kind or "warning",ms) end
local function errorMessage(p,code)
    local key=tostring(code)
    local list=dictionary().reasons or Config.text.en.reasons
    LM.ui.notify(p,list[key] or Config.text.en.reasons[key] or list.other,"error")
end
local function active(p)
    return p.source and LM.player(p.source)==p and not p.metadata.isDead and not p.metadata.cuffed
end
local function location(p)
    local entity=p.source and player(p.source)
    if not entity then return nil end
    if type(entity.car)~="table" then return 0,entity.pos end
    if entity.car.driver==true then return entity.car.object,entity.pos end
    return nil
end
-- A missing glass bit that has ever been intact is real damage.
local missing={}
local snapshot=store.get("absent")
if type(snapshot)=="table" then
    for model,mask in snapshot do missing[model]=LM.sdk.int(mask,0,255) end
end
local function damage(object,parts)
    local bits=LM.sdk.int(parts,0,65535)
    if not bits or type(object)~="number" or object<=0 or type(car_model)~="function" then return bits end
    local model=car_model(object)
    if not model then return bits end
    local ignored=bit32.band(missing[model] or 255,bits)
    if ignored~=missing[model] then
        missing[model]=ignored
        store.set("absent",missing)
    end
    return bit32.band(bits,bit32.bnot(ignored))
end
LM.network.listen("leonidamp_repair:glass",function(id,mask)
    local entity=player(id)
    local car=entity and entity.car
    if type(car)=="table" and car.driver==true then damage(car.object,mask) end
end)

local requests,sequence={},0
local recognized={whole=true,old=true,cant=true,moving=true,ok=true,noCar=true}
local function ask(p,action)
    if not p.source then return "cant" end
    return (LM.events.await(function(done)
        sequence+=1
        local id=sequence
        requests[id]={actor=p,source=p.source,action=action,done=done}
        LM.network.send(p.source,"leonidamp_repair:do",id,action)
        LM.lifecycle.after(6000,function()
            if not requests[id] then return end
            requests[id]=nil
            done("cant")
        end)
    end))
end
LM.network.listen("leonidamp_repair:done",function(source,id,reply,body,mask)
    local job=type(id)=="number" and requests[id]
    if not job or job.source~=source or LM.player(source)~=job.actor then return end
    requests[id]=nil
    local result=if type(reply)=="string" and recognized[reply] then reply else "cant"
    if job.action=="look" and result=="ok" and type(body)=="number" and body>=0.999 then
        local entity=player(source)
        if entity and type(entity.car)=="table" and damage(entity.car.object,mask)==0 then result="whole" end
    end
    job.done(result)
end)
if type(provide)=="function" then
    local serial=0
    provide("broken",damage)
    provide("repair",function(id)
        local actor=LM.player(id)
        if not actor then return nil end
        serial+=1
        local ticket=serial
        LM.events.thread(function()
            local status=ask(actor,"repair")
            emit("leonidamp_repair:answer",ticket,status)
        end)
        return ticket
    end)
end
local working,offers={},{}
local function validate(task)
    local p,place=task.customer,task.shop
    local car,pos=location(p)
    local reason
    if not active(p) then reason="unable"
    elseif car~=task.car then reason="changed"
    elseif LM.sdk.distance(pos,task.start)>2 then reason="moving"
    elseif place and not LM.character.isNear(p,place,math.max(Config.reach,3+(tonumber(place.data.radius) or 0))) then
        reason="walkedAway"
    end
    if not reason then return LM.discord.at(p,place) end
    send(p,reason)
    return false
end
local function work(p,ms)
    return LM.ui.progress(p,{label=say("repairing"),ms=ms})
end
local function kit(task)
    local p=task.customer
    if not work(p,Config.kit.ms) then return send(p,"stopped") end
    if not validate(task) then return end
    local taken,problem=LM.inventory.removeItem(p,"repairkit",1)
    if not taken then return errorMessage(p,problem) end
    local reply=ask(p,"repair")
    if reply=="ok" then return send(p,"repaired","success") end
    local back,reason=p:addItem("repairkit",1)
    if back then LM.ui.notify(p,say(reply).." "..say("kitKept"),"warning")
    else print("owed: a repairkit to "..p.fullname.." "..p.citizenid..": "..tostring(reason)) end
end

local function qualifies(p,site)
    local company=site.data.company
    return p.job.type==shop.type and p.job.onDuty==true and (not company or company==p.job.name)
end
local function present(p,site)
    if not active(p) or not qualifies(p,site) or not LM.character.isNear(p,site,shop.distance) then return false end
    local entity=player(p.source)
    return entity and entity.zone==0
end
local function credit(p,account,amount,reason)
    if amount<=0 then return true end
    local paid,problem=p:addMoney(account,amount,reason)
    if not paid then
        print("owed: "..amount.." ("..account..") to "..p.fullname.." "..p.citizenid..", "..reason..": "..tostring(problem))
    end
    return paid==true
end
local function invoice(p,account,total)
    local paid,problem=LM.economy.removeMoney(p,account,total,say("reason"))
    if not paid then
        if problem=="timeout" then print("no answer: "..total.." ("..account..") of "..p.fullname.." "..p.citizenid.." for a repair may have been taken") end
        errorMessage(p,problem)
        return false
    end
    local status=ask(p,"repair")
    if status=="ok" then
        LM.ui.notify(p,say("repaired").." "..say("paid",{price=LM.currency(total)}),"success")
        return true
    end
    if credit(p,account,total,say("refundReason")) then LM.ui.notify(p,say(status).." "..say("refunded"),"warning") end
    return false
end
local function distribute(p,job,price)
    local role=LM.sdk.shared.jobs[job]
    local share=0
    if role and role.society then share=math.floor(price*math.clamp(shop.share,0,100)/100) end
    if share>0 then
        local ok,reason=LM.society.add(job,share,say("companyReason",{name=p.fullname}))
        if not ok then print("owed: "..share.." to the company "..job..", repair by "..p.fullname..": "..tostring(reason)) end
    end
    local salary=price-share
    if salary>0 and credit(p,shop.account,salary,say("reason")) then send(p,"earned","success",{amount=LM.currency(salary)}) end
end
local function checkout(task,m,total)
    local p=task.customer
    local job=m and m.job.name
    local options={}
    for _,account in Config.accounts do
        local cash=LM.economy.getMoney(p,account)
        table.insert(options,{value=account,label=say(account),disabled=cash<total,right=LM.currency(cash)})
    end
    local details={name=p.fullname}
    local kind=if m then "quote" else "auto"
    local title=say(kind.."Title",{price=LM.currency(total),name=m and m.fullname})
    local account=LM.ui.menu(p,{title=title,subtitle=say(kind.."Help"),items=options,timeout=shop.wait})
    if not account or not validate(task) then
        if m then send(m,"refused","warning",details) end
        return
    end
    if m then
        if not present(m,task.shop) then send(m,"walkedAway") return send(p,"mechanicGone") end
        send(m,"agreed","info",details)
    end
    local finished=work(m or p,if m then shop.ms else Config.auto.ms)
    if not finished or (m and not present(m,task.shop)) then
        send(m or p,"stopped")
        if m then send(p,"mechanicGone") end
        return
    end
    local done=validate(task) and invoice(p,account,total)
    if not m then return end
    if done then distribute(m,job,total) else send(m,"notRepaired") end
end
local function invite(task,team)
    local p=task.customer
    return LM.events.await(function(resolve)
        local left,winner=#team,nil
        for _,m in team do
            local id=m.citizenid
            offers[id]=true
            LM.events.thread(function()
                local form={title=say("offerTitle"),timeout=shop.wait,
                    text=say("offer",{name=p.fullname,min=LM.currency(shop.min),max=LM.currency(shop.max)}),
                    fields={{name="price",label=say("price"),type="number",min=shop.min,max=shop.max,default=shop.usual,required=true}}}
                local ok,value=pcall(LM.ui.input,m,form)
                left-=1
                offers[id]=nil
                if ok and value then
                    if winner or not p.source then send(m,"taken")
                    elseif not present(m,task.shop) then send(m,"walkedAway")
                    else
                        winner=m
                        offers[id]=true
                        resolve(m,value.price)
                    end
                end
                if left==0 and not winner then resolve(nil) end
            end)
        end
    end)
end
local function visit(task)
    if not validate(task) then return end
    local owner,site=task.customer,task.shop
    local free,remote,occupied={},{},false
    for _,m in LM.players.getPlayers() do
        if m==owner or not qualifies(m,site) then continue end
        if not present(m,site) then table.insert(remote,m)
        elseif offers[m.citizenid] then occupied=true
        else table.insert(free,m) end
    end
    local staffed=occupied or #free+#remote>0
    if staffed and not LM.events.cooldown(owner.source,"mechanics",shop.pause) then return send(owner,"slowDown") end
    if #free>0 then
        send(owner,"asked","info")
        local m,total=invite(task,free)
        if m then
            local ok,err=pcall(checkout,task,m,total)
            offers[m.citizenid]=nil
            if not ok then error(err,0) end
            return
        end
        send(owner,"nobody")
    elseif occupied then send(owner,"busy")
    elseif #remote>0 then
        for _,m in remote do send(m,"waiting","info",{name=owner.fullname,place=site.label},10000) end
        send(owner,"away","info")
    end
    if Config.auto.enabled and (not staffed or Config.auto.always) and validate(task) then
        checkout(task,nil,Config.auto.price)
    elseif not staffed then send(owner,"nobody") end
end
local function inspect(p,site)
    if not active(p) then return send(p,"unable","error") end
    local object,start=location(p)
    if not object then return send(p,"notDriver") end
    local status=ask(p,"look")
    if status~="ok" then return send(p,status) end
    local task={customer=p,shop=site,car=object,start=start}
    if site then visit(task) else kit(task) end
end
local function begin(p,site)
    local id=p.citizenid
    if working[id] then return send(p,"slowDown") end
    working[id]=true
    local ok,err=pcall(inspect,p,site)
    working[id]=nil
    if not ok then error(err,0) end
end
LM.registry.registerUsableItem("repairkit",function(p)begin(p,nil)end)
LM.registry.registerPlaceType("repair_shop",{
    group="repair",need=true,radius=8,icon="blip_store_mod_vehicle",
    fields={company="the job whose mechanics work here (else all of them)"},
    label=function()return say("place")end,prompt=function()return say("prompt")end
},function(p,site)
    if type(call)=="function" and qualifies(p,site) and call("leonidamp_mechanic","atWork",p.source,site)==true then return end
    begin(p,site)
end)
