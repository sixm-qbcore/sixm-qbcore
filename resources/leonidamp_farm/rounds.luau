-- Crew state stays server-side. Metadata and inventory changes share one exchange.
Rounds={of={}}
local R,E,N,L=Rounds,LM.events,LM.network,LM.lifecycle
local key="leonidamp_farm"
local books,supply,retired={},{},{}
local function send(p,k,...)
    if p.source then N.send(p.source,key..":"..k,...) end
end
local function point(s) return {x=s[1],y=s[2],z=s[3]} end
local function xyz(v) return {x=v.x,y=v.y,z=v.z} end
local function copy(v) return type(v)=="table" and table.clone(v) or {} end
function R.book(p)
    local id=p.citizenid
    if not books[id] then
        local raw=copy(p:getMeta(key))
        books[id]={xp=copy(raw.xp),last=copy(raw.last),due=type(raw.due)=="table" and raw.due or nil}
    end
    return books[id]
end
local function snapshot(b,due)
    return {[key]={last=copy(b.last),xp=copy(b.xp),due=due or b.due}}
end
function R.level(p,j)
    if j.levelXp<=0 then return 50 end
    local xp=R.book(p).xp[j.id] or 0
    return math.min(1+xp//j.levelXp,j.levelMax)
end
function R.wait(p,j)
    local last=tonumber(R.book(p).last[j.id]) or 0
    return math.max(0,last+j.cooldown*60-os.time())
end
local function refund(p,b)
    local due=b.due
    if not due then return 0 end
    b.refunding,b.due=true,nil
    local ok,err=p:exchange({money=due.amount,account=due.account,meta=snapshot(b)},Say("depositReason"))
    b.refunding=err=="timeout"
    if ok then
        p:notify(Say("depositBack",{price=LM.currency(due.amount)}),"info",8000)
        return due.amount
    end
    if not b.refunding then b.due=due end
    print("[farm] deposit credit pending",p.citizenid,due.amount,err)
    return 0
end
function R.able(p,drive)
    local session=p.source and player(p.source)
    if not session or session.zone~=0 or (not drive and type(session.car)=="table") then return false end
    return LM.players.getPlayer(p.source)==p and not p.metadata.cuffed and not p.metadata.isDead
end
function R.inCar(p)
    local who=p.source and player(p.source)
    return who~=nil and type(who.car)=="table"
end
-- Why they can't work at a point of this step the way they are now, or nil. A step says how: on foot, in a vehicle, both.
function R.unfit(p,s)
    if not R.able(p,true) then return "unable" end
    local by,seated=s.by or "foot",R.inCar(p)
    if by=="foot" and seated then return "getOut" end
    if by=="vehicle" and not seated then return "getIn" end
    return nil
end
-- Someone in a vehicle can't stand as close as someone on foot.
function R.reach(p,s)
    return Config.reach+(if (s.by or "foot")~="foot" and R.inCar(p) then 2 else 0)
end
function R.allowed(p,j) return j.job=="" or p.job.onDuty==true and p:hasJob(j.job,j.grade) end
function R.carNear(r,m)
    local pos=m.player:position()
    if not r.object or not pos or not r.carAt then return false end
    return LM.sdk.distance(r.carAt,pos)<=Config.vehicleReach
end
local function each(r,fn)
    for _,id in table.clone(r.order) do
        local m=r.members[id]
        if m then fn(m) end
    end
end
local function unique(fn)
    local seen={}
    for _,r in table.clone(R.of) do
        if seen[r] then continue end
        seen[r]=true
        fn(r)
    end
end
local function broadcast(r,k,args,style)
    each(r,function(m) m.player:notify(Say(k,args),style,8000) end)
end
local function remaining(r,s,i)
    if not s.stock or s.stock==0 then return nil end
    local id=table.concat({r.job.id,r.step,i},"/")
    local bucket=supply[id]
    if bucket and bucket.untilTime>now() then return bucket.qty,id,bucket.untilTime end
    return s.stock,id,now()+s.back*60
end
local function reserve(r,s,i,items,sign)
    for k,n in items or {} do r.cargo[k]=math.max(0,(r.cargo[k] or 0)+sign*n) end
    local qty,id,expiry=remaining(r,s,i)
    if qty then supply[id]={qty=math.clamp(qty-sign,0,s.stock),untilTime=expiry} end
end
local function view(r)
    local j=r.job
    local s=j.steps[r.step]
    local def=s and Kinds[s.kind]
    if not def then return false end
    local ui={title=j.label,text=StepName(s),spots={},mark=Jobs.markOf(j,s),car=r.object,
        carReach=if not def.auto and s.by~="foot" then Config.reach+2 else nil,
        prompt=not def.auto and PromptOf(s) or nil,reach=def.auto and s.radius or Config.reach}
    if r.test then ui.title..=" ("..Say("test")..")" end
    if r.object then ui.carLabel=j.carLabel~="" and j.carLabel or Say("car") end
    if r.left then ui.count=r.total ui.done=r.total-r.left end
    local seconds=r.till and r.till-now()
    if (s.limit or 0)>0 then seconds=math.min(seconds or math.huge,s.limit-(now()-r.since)) end
    if seconds then ui.seconds=math.max(0,math.floor(seconds)) end
    local labels={}
    for k,n in r.cargo do if n>0 then table.insert(labels,k..": "..n) end end
    table.sort(labels)
    if #labels>0 then ui.note=table.concat(labels,", ") end
    r.empty=0
    for i in r.todo do
        if remaining(r,s,i)==0 then r.empty+=1 continue end
        local v=r.spots[i]
        local row={v[1],v[2],v[3],v.label or false}
        if v.marked or Jobs.marked(j,v) then row[5]=false end
        table.insert(ui.spots,row)
    end
    return ui
end
-- The round beside the camera of their phone (leonidamp_phone). Without one nothing happens; `on` false: it is over for them.
local function phone(r,m,on)
    local p,s=m.player,r.job.steps[r.step]
    if not p.source then return end
    local spec
    if on and s then
        local steps=#r.job.steps
        local text=r.step.."/"..steps.."  "..StepName(s)
        if #r.order>1 then text=Say("crewOf",{count=#r.order}).."  ·  "..text end
        spec={app="trades",icon="briefcase",title=r.job.label,text=text,right=if r.test then nil else LM.currency(m.earned),
            progress=math.clamp((r.step-1+(if r.left and r.total>0 then 1-r.left/r.total else 0))/steps,0,1)}
    end
    pcall(call,"leonidamp_phone","island",p.source,"farm",spec)
end
local function show(r)
    if not r.started or r.over then return end
    local state=view(r)
    each(r,function(m) send(m.player,"state",state) phone(r,m,true) end)
end
local function endMember(r,m,lost)
    local p=m.player
    local b=R.book(p)
    E.thread(function()
        local save=r.worked==true
        if save then b.last[r.job.id]=os.time() end
        if m.cid==r.leader and b.due then
            if not lost then return refund(p,b) end
            b.due=nil
            save=true
        end
        if save then p:setMeta(key,snapshot(b)[key]) end
    end)
end
local function finish(r,reason,args,style,lost)
    if r.over then return end
    r.over=true
    each(r,function(m)
        local p=m.player
        R.of[m.cid]=nil
        if p.source then
            send(p,"state",false)
            phone(r,m)
            p:notify(Say(reason,args),style,8000)
            if m.earned>0 then p:notify(Say("earned",{price=LM.currency(m.earned)}),"success",8000) end
        end
        if not r.test then endMember(r,m,lost) end
    end)
    if not r.started then Desk.renew(r.job.id) end -- nobody can join it any more
    local vehicle=r.object
    if vehicle then
        retired[vehicle]=true
        L.after(1000*Config.carStays,function() retired[vehicle]=nil remove_object(vehicle) end)
    end
end
function R.dissolve(r) finish(r,"crewOver",nil,"warning") end
function R.leave(p,why)
    local id=p.citizenid
    local r=R.of[id]
    if not r then return end
    local args={job=r.job.label}
    if r.leader==id then
        if why and p.source then p:notify(Say(why,args),"warning",8000) end
        return finish(r,"stoppedBy",{name=p.fullname})
    end
    phone(r,r.members[id])
    R.of[id],r.members[id],r.carShown=nil,nil,nil
    local index=table.find(r.order,id)
    if index then table.remove(r.order,index) end
    if p.source then send(p,"state",false) p:notify(Say(why or "youLeft",args)) end
    broadcast(r,"leftCrew",{name=p.fullname},"warning")
    if not r.started then Desk.crewChanged(r) end
    show(r)
end
function R.changed(id)
    unique(function(r) if r.job.id==id then finish(r,"jobChanged",{job=r.job.label},"warning") end end)
    for k in supply do if k:sub(1,#id+1)==id.."/" then supply[k]=nil end end
end
local function pending(r,s)
    local check=Kinds[s.kind].pending
    if not check then return true end
    local more=false
    each(r,function(m) if not more then more=check(r,m,s)==true end end)
    return more
end
local function deadline(r)
    r.till=r.job.minutes>0 and now()+60*r.job.minutes or nil
end
local function stage(r,s)
    local spots=table.clone(s.spots)
    if s.map then for _,v in r.mapSpots do table.insert(spots,v) end end
    if #spots==0 then spots[1]=r.start end
    local n=#spots
    r.stamp+=1
    r.doing,r.busy,r.since,r.spots,r.todo=0,{},now(),spots,{}
    local open=Kinds[s.kind].open
    local random=s.pick=="random" and not open
    local count=s.count
    if not open and count==0 then count=n end
    if random then count=math.min(count,n) end
    r.total,r.left=count,count>0 and count or nil
    if s.pick=="order" then r.todo[1]=true return end
    local indices={}
    for i=1,n do indices[i]=i end
    if random then
        for i=n,2,-1 do
            local k=math.random(1,i)
            indices[k],indices[i]=indices[i],indices[k]
        end
    end
    for i=1,(random and count or n) do r.todo[indices[i]]=true end
end
local function reason(j) return Say("payReason",{job=j.label}) end
local function completed(r)
    local j=r.job
    local amount=if r.test then 0 else math.floor(math.min(j.bonus,Config.maxPay)/#r.order)
    if amount>0 then
        each(r,function(m)
            m.earned+=amount
            E.thread(function()
                local ok,err=m.player:addMoney(j.account,amount,reason(j))
                if not ok then print("[farm] bonus owed",m.cid,amount,err) end
            end)
        end)
        broadcast(r,"bonus",{price=LM.currency(amount)},"success")
    end
    local list={}
    each(r,function(m) table.insert(list,{source=m.player.source,citizenid=m.cid,earned=m.earned}) end)
    emit(key..":finished",{job=j.id,label=j.label,round=r.loop,members=list,test=r.test})
end
local function advance(r)
    while not r.over do
        r.step+=1
        local s=r.job.steps[r.step]
        if s then
            if not Kinds[s.kind] or s.level>r.level then continue end
            stage(r,s)
            if pending(r,s) then return show(r) end
            broadcast(r,"skipped",{step=StepName(s)},"info")
        else
            if not r.acts then return finish(r,"nothingLeft",nil,"warning") end
            completed(r)
            if r.job.loops>0 and r.loop>=r.job.loops then return finish(r,"allDone",nil,"success") end
            r.step,r.cargo,r.acts=0,{},nil
            r.loop+=1
            deadline(r)
            broadcast(r,"again",{n=r.loop},"success")
        end
    end
end
local function count(r,s,i,done)
    if r.left then r.left-=1 end
    if s.pick=="order" then r.todo={[i%#r.spots+1]=true}
    elseif s.pick=="random" and not Kinds[s.kind].open then r.todo[i]=nil end
    r.acts,r.worked,r.since=true,true,now()
    if done or r.left==0 or not next(r.todo) or not pending(r,s) then advance(r) else show(r) end
end

local function wear(p,s,deal)
    if (s.wear or 0)<=0 or s.tool=="" then return false end
    local choice,left=nil,math.huge
    for _,v in (p:getInventory() or {}).items or {} do
        if v.name~=s.tool then continue end
        local n=tonumber((v.metadata or {}).left) or 100
        if n<left then choice,left=v,n end
    end
    if not choice then return false end
    table.insert(deal.take,1,{name=s.tool,slot=choice.slot,count=1,metadata=choice.metadata or {}})
    local n=left-s.wear
    if n<=0.001 then return true end
    local info=copy(choice.metadata)
    info.left=math.floor(n*100+0.5)/100
    table.insert(deal.give,{name=s.tool,count=1,metadata=info})
    return false
end
local function learn(b,j,xp)
    if xp<=0 or j.levelXp<=0 then return nil end
    local before=b.xp[j.id] or 0
    b.xp[j.id]=math.min(before+xp,j.levelXp*j.levelMax)
    return b.xp[j.id]-before
end
local function distribute(r,actor,pay,xp)
    local j=r.job
    each(r,function(m)
        if m==actor then return end
        local b=R.book(m.player)
        local gained=learn(b,j,xp)
        if pay<=0 and not gained then return end
        m.earned+=pay
        E.thread(function()
            local ok,why=m.player:exchange({money=pay,account=j.account,meta=gained and snapshot(b) or nil},reason(j))
            if not ok then print("[farm] crew payment due",m.cid,j.id,pay,why) end
        end)
    end)
end
local function amount(r,m,s,to,result)
    local j=r.job
    local multiplier=j.levelXp>0 and 1+(R.level(m.player,j)-1)*j.levelPay/100 or 1
    if result.sale then return math.floor(result.sale*multiplier) end
    local base=s.pay*(result.times or 1)+s.perKm*LM.sdk.distance(r.from,to)/1000
    return math.min(Config.maxPay,math.floor(base*(result.part or 1)*multiplier+(result.tip or 0)))
end
local function settle(r,m,s,i,result)
    local p,j,to=m.player,r.job,point(r.spots[i])
    local skipped=m.jumped and not result.sale
    m.jumped=false
    local total=if r.test or skipped then 0 else amount(r,m,s,to,result)
    local share=math.floor(total/#r.order)
    local own=total-share*(#r.order-1)
    reserve(r,s,i,result.cargo,1)
    local deal={money=own,account=j.account,take=skipped and {} or copy(result.take),give=skipped and {} or copy(result.give)}
    local broken=wear(p,s,deal)
    local org=LM.sdk.shared.jobs[j.company]
    local bonus=math.floor(total*j.percent/100)
    if org and org.society and bonus>0 then deal.society={name=j.company,amount=bonus} end
    local before,b=R.level(p,j),R.book(p)
    local xp=if r.test or skipped then 0 else s.xp
    local gained=learn(b,j,xp)
    if gained then deal.meta=snapshot(b) end
    if own>0 or deal.meta or #deal.take>0 or #deal.give>0 then
        local ok,why=p:exchange(deal,reason(j))
        if not ok and why~="timeout" then
            reserve(r,s,i,result.cargo,-1)
            if gained then b.xp[j.id]=math.max(0,b.xp[j.id]-gained) end
            m.jumped=skipped
            p:notify(Why(why),"error")
            return false
        end
        if not ok then print("[farm] unconfirmed exchange",m.cid,j.id,own) end
    end
    m.earned+=own
    distribute(r,m,share,xp)
    r.from=to
    local parts={}
    if skipped then parts[1]=Say("tooFast")
    elseif result.said then parts[1]=Say(result.said[1],result.said[2]) end
    if own>0 then table.insert(parts,Say("youGet",{price=LM.currency(own)})) end
    if #parts>0 then p:notify(table.concat(parts," "),skipped and "warning" or "success") end
    if broken then p:notify(Say("toolBroke",{item=ItemLabel(s.tool)}),"warning") end
    local level=R.level(p,j)
    if level>before then p:notify(Say("levelUp",{job=j.label,level=level}),"success",8000) end
    return true
end
local function gesture(p,s,ms)
    if not p.source or R.inCar(p) then return end
    local id=s.gesture or ""
    if not ms or id=="" then return send(p,"gesture",false) end
    local dict,clip=id:match("^(.+):(.+)$")
    local builtin=Gestures[id]
    if builtin then dict,clip=builtin[1],builtin[2] end
    if not dict then
        if type(call)=="function" then LM.core.gesture(p.source,id) end
        return
    end
    local path=dict:gsub("{sex}",p.sex=="f" and "female" or "male")
    send(p,"gesture",path,clip,ms,s.prop~="" and s.prop or nil)
end
local function sell(r,m,s,i,still)
    local menu,prices={},{["*"]=0}
    for _,o in Kinds.offers(r,m,s) do
        prices[o.name]=o.worth
        prices["*"]+=o.worth
        table.insert(menu,{icon="cash",value=o.name,right=LM.currency(o.worth),label=o.count.." x "..ItemLabel(o.name)})
    end
    if #menu>0 then table.insert(menu,1,{icon="cash",value="*",right=LM.currency(prices["*"]),label=Say("sellAll")}) end
    local choice=m.player:menu({items=menu,title=StepName(s),subtitle=Say("sellHelp"),near=point(r.spots[i]),reach=R.reach(m.player,s)+2})
    if not choice or not prices[choice] or not still() then return false end
    local orders,deal={},{sale=0,take={}}
    for _,o in Kinds.offers(r,m,s) do
        if choice~="*" and choice~=o.name then continue end
        deal.sale+=o.worth
        table.insert(deal.take,{name=o.name,count=o.count})
        table.insert(orders,o)
    end
    if #orders==0 then return false end
    if deal.sale<prices[choice] then m.player:notify(Say("priceFell"),"warning") return false end
    Kinds.noteSale(r,orders,1)
    local paid=settle(r,m,s,i,deal)
    if not paid then Kinds.noteSale(r,orders,-1) end
    return paid
end
local function nearby(r,at,range)
    local best
    for i in r.todo do
        local d=LM.sdk.distance(at,point(r.spots[i]))
        if d<=range then range,best=d,i end
    end
    return best
end
local function refuse(r,m,s,i)
    local unfit=R.unfit(m.player,s)
    if unfit then return unfit end
    if remaining(r,s,i)==0 then return "empty" end
    if s.tool and s.tool~="" and not m.player:hasItem(s.tool) then return "needTool",{item=ItemLabel(s.tool)} end
    local check=Kinds[s.kind].ready
    if check then return check(r,m,s,r.spots[i]) end
    return nil
end
local function perform(r,m,s,i,stamp)
    local p=m.player
    local spot=r.spots[i]
    local function still()
        if r.over or r.stamp~=stamp or r.members[m.cid]~=m or not r.todo[i] or R.unfit(p,s) then return false end
        local at=p:position()
        return at~=nil and LM.sdk.distance(at,point(spot))<=R.reach(p,s)+1
    end
    local def=Kinds[s.kind]
    if def.menu then return sell(r,m,s,i,still) end
    local duration=1000*s.seconds
    gesture(p,s,duration)
    local full=p:progress({ms=duration,label=StepName(s),stop=function() return not still() end})
    gesture(p,s)
    if r.over or stamp~=r.stamp or not p.source then return end
    if not still() then p:notify(Say("walkedAway"),"warning") return end
    if not full then p:notify(Say("stopped")) return end
    local reasonKey,args=refuse(r,m,s,i)
    if reasonKey then p:notify(Say(reasonKey,args),"warning") return end
    if not still() then return end
    m.level=R.level(p,r.job)
    local result,err=def.act(r,m,s,spot)
    if not result then p:notify(err or Say("failed"),"warning") return end
    return settle(r,m,s,i,result),result.done
end
local function use(r,m)
    local s,stamp=r.job.steps[r.step],r.stamp
    local kind=s and Kinds[s.kind]
    local at=m.player:position()
    if not at or not kind or kind.auto then return end
    local i=nearby(r,at,R.reach(m.player,s)+1)
    if not i then return end
    local err,detail=refuse(r,m,s,i)
    if r.over or r.stamp~=stamp then return end
    if not err and ((not kind.open and s.pick~="free" and r.busy[i]) or (r.left and r.left<=r.doing)) then err="othersOnIt" end
    if err then m.player:notify(Say(err,detail),"warning") return end
    r.doing+=1
    r.busy[i]=true
    local ok,done,last=pcall(perform,r,m,s,i,stamp)
    if not r.over and r.stamp==stamp then
        r.doing-=1
        r.busy[i]=nil
        if ok and done then count(r,s,i,last) end
    end
    if not ok then error(done,0) end
end
local function current(src)
    local p=LM.players.getPlayer(src)
    return p and R.of[p.citizenid],p
end
N.listen(key..":use",function(src)
    local r,p=current(src)
    local m=r and r.started and r.members[p.citizenid]
    if not m or m.busy or not E.cooldown(src,"use",0.4) then return end
    m.busy=true
    E.thread(function()
        local ok,err=pcall(use,r,m)
        m.busy=false
        if not ok then error(err,0) end
    end)
end)
local function observe(m,at)
    local prev,time=m.at,now()
    if prev then
        local d=LM.sdk.distance(prev.pos,at)
        if d<0.5 then return end
        if d>20+Config.maxSpeed*math.min(5,time-prev.t) then m.jumped=true end
    end
    m.at={pos=at,t=time}
end
local function auto(r,m,s,i)
    local stamp=r.stamp
    m.busy,r.busy[i]=true,true
    E.thread(function()
        local ok,done=pcall(settle,r,m,s,i,{})
        m.busy=false
        if stamp==r.stamp and not r.over then
            r.busy[i]=nil
            if ok and done then count(r,s,i) end
        end
        if not ok then error(done,0) end
    end)
end
local function monitor(r)
    if not r.from or r.over then return end
    if r.till and now()>=r.till then return finish(r,"late",nil,"warning") end
    if r.object then
        if type(car_model)=="function" and not car_model(r.object) then
            r.gone=(r.gone or 0)+1
            if r.gone>=3 then return finish(r,"carGone",nil,"error",r.health<0.3) end
        end
        for _,p in players() do
            if type(p.car)=="table" and p.car.object==r.object and p.pos then r.carAt=xyz(p.pos) break end
        end
    end
    local s,stamp=r.job.steps[r.step],r.stamp
    local check=s and Kinds[s.kind] and Kinds[s.kind].auto
    each(r,function(m)
        local who=m.player.source and player(m.player.source)
        if not who or not who.pos then return end
        observe(m,who.pos)
        if not check or m.busy or r.over or stamp~=r.stamp or R.unfit(m.player,s) then return end
        local i=nearby(r,who.pos,s.radius)
        if i and not r.busy[i] then auto(r,m,s,i) end
    end)
    if r.over or stamp~=r.stamp or (r.empty or 0)==0 then return end
    local empty=0
    for i in r.todo do if remaining(r,s,i)==0 then empty+=1 end end
    if empty~=r.empty then show(r) end
end
L.every(500,function() unique(monitor) end)
function R.carOnMaps()
    local live=type(objects)=="function"
    local locations={}
    if live then
        local ok,list=pcall(objects)
        if ok and type(list)=="table" then for _,v in list do locations[v.id]=v.pos end end
    end
    unique(function(r)
        if not r.object or r.over then return end
        local at=if live then locations[r.object] else r.carAt
        local cell=at and math.round(at.x/3)..","..math.round(at.y/3) or "gone"
        if r.carShown==cell then return end
        r.carShown=cell
        each(r,function(m) send(m.player,"carAt",at and xyz(at) or false) end)
    end)
end
L.every(2000,R.carOnMaps)
-- Said again now and then: a phone that was restarted knows of it soon.
L.every(30000,function()
    unique(function(r) if r.started and not r.over then each(r,function(m) phone(r,m,true) end) end end)
end)
N.listen(key..":car",function(src,body)
    local r=current(src)
    local who=player(src)
    if not r or not who or type(who.car)~="table" or who.car.object~=r.object then return end
    if type(body)=="number" and body>=0 and body<=1 then r.health=math.min(r.health,body) end
end)

function R.join(p,r)
    local id=p.citizenid
    if R.book(p).refunding or R.of[id] or r.started or r.over or #r.order>=math.max(1,r.job.crew) then return false end
    R.of[id]=r
    r.members[id]={cid=id,player=p,level=1,earned=0,jumped=false}
    table.insert(r.order,id)
    return true
end
function R.gather(p,j,test)
    local r={job=j,test=test==true,name=p.fullname,leader=p.citizenid,level=1,health=1,loop=1,step=0,
        since=now(),doing=0,stamp=0,order={},members={},spots={},todo={},cargo={},busy={},mapSpots={}}
    if R.join(p,r) then return r end
    return nil
end
-- Whether someone, or a vehicle the server knows of, is on a spot already: the work vehicle would push it, or be pushed.
-- `leader`: who starts the round. They stand at the start, which may be beside the spot, so they are never in the way.
function R.spotTaken(at,leader)
    local room=Config.spotRoom
    local function near(v)
        return (v.zone or 0)==0 and type(v.pos)=="table" and LM.sdk.distance(v.pos,at)<room
    end
    for _,p in players() do if p.id~=leader and near(p) then return true end end
    local ok,list
    if type(objects)=="function" then ok,list=pcall(objects) end
    for _,o in ok and type(list)=="table" and list or {} do
        if o.kind=="vehicle" and near(o) then return true end
    end
    return false
end
-- The free spots of a job, in a random order.
local function freeSpots(j,leader)
    local free={}
    for _,s in j.garage do
        if not R.spotTaken(point(s),leader) then table.insert(free,math.random(1,#free+1),s) end
    end
    return free
end
local function vehicle(r,p)
    local j=r.job
    local free=#j.garage>0 and freeSpots(j,p.source) or nil
    if free and #free==0 then return "spotsTaken" end -- before the deposit
    if j.deposit>0 and not r.test then
        local b=R.book(p)
        if b.due and refund(p,b)==0 then return "noDeposit",{why=Why("busy")} end
        if r.over then return "noCar" end
        local failure
        for _,account in {"cash","bank"} do
            local due={amount=j.deposit,account=account}
            local ok,why=p:exchange({money=-j.deposit,account=account,meta=snapshot(b,due)},Say("depositReason"))
            if ok then b.due=due break end
            failure=why
            if why~="not_enough_money" then break end
        end
        if not b.due then return "noDeposit",{why=Why(failure)} end
        if r.over then refund(p,b) return "noCar" end
    end
    local tried=false
    for _,spot in free or {false} do
        -- Someone may have come while the deposit was taken.
        if spot and R.spotTaken(point(spot),p.source) then continue end
        tried=true
        local opts={handoff=true}
        if spot then opts.at={spot[1],spot[2],spot[3]} opts.heading=spot[4] or 0 end
        r.object=p.source and spawn_car(p.source,j.car,opts) or nil
        if r.object then
            local where=spot and point(spot) or p:position()
            if where then r.carAt=xyz(where) end
            return nil
        end
    end
    return if tried then "noCar" else "spotsTaken"
end
local function mapPoints(r)
    for _,s in r.job.steps do
        if not s.map then continue end
        for _,place in LM.registry.getPlaces() or {} do
            if not table.find(Config.mapTypes,place.type) or place.data.job or place.data.gang then continue end
            if LM.sdk.distance(place,point(r.start))>60 then
                table.insert(r.mapSpots,{place.x,place.y,place.z,label=place.label,marked=true})
            end
        end
        break
    end
end
-- With `keep`, a crew whose vehicle has no room yet stays together, and false comes back.
function R.begin(r,keep)
    if r.started or r.over then return end
    local leader,j=r.members[r.leader].player,r.job
    local at=leader:position()
    if not at then return end
    r.started=true
    r.start=j.start[1] or {at.x,at.y,at.z}
    if j.car~="" then
        local err,args=vehicle(r,leader)
        if err=="spotsTaken" and keep and not r.over then
            local b=R.book(leader)
            if b.due then refund(leader,b) end
            r.started=false
            broadcast(r,err,args,"error")
            return false
        end
        if err then return finish(r,err,args,"error") end
    end
    mapPoints(r)
    if r.over then return end
    r.from=point(r.start)
    r.level=R.level(leader,j)
    deadline(r)
    each(r,function(m)
        local p=m.player
        local outfit=j.outfit[p.sex=="f" and "f" or "m"]
        if outfit then send(p,"outfit",outfit) end
        p:notify(Say(r.test and "testStarted" or "started",{job=j.label}),"success",8000)
    end)
    advance(r)
end
function R.about(id)
    local r=type(id)=="string" and R.of[id]
    if not r or not r.from then return nil end
    local s,m=r.job.steps[r.step],r.members[id]
    return {job=r.job.id,label=r.job.label,kind=(s or {}).kind,step=r.step,round=r.loop,
        crew=#r.order,leader=r.leader,test=r.test,
        name=s and StepName(s) or nil,steps=#r.job.steps,earned=m and m.earned or 0,total=r.total,left=r.left,
        seconds=r.till and math.max(0,math.floor(r.till-now())) or nil}
end
E.on("playerLoaded",function(p)
    local id=p.citizenid
    local r=R.of[id]
    if r then r.members[id].player=p return show(r) end
    books[id]=nil
    refund(p,R.book(p))
end)
E.on("playerUnloaded",function(p) R.leave(p) books[p.citizenid]=nil end)
E.on("jobChanged",function(p,new)
    local r=R.of[p.citizenid]
    if not r or r.test or r.job.job=="" then return end
    if not R.allowed(p,r.job) or type(new)=="table" and new.onDuty==false then R.leave(p,"notYourJob") end
end)
N.listen(key..":hello",function(src)
    local r=current(src)
    if r and E.cooldown(src,"hello",1) then show(r) end
end)
L.listen("resource_stopping",function()
    unique(function(r)
        if r.object then retired[r.object]=true end
        each(r,function(m) phone(r,m) end)
    end)
    for object in retired do remove_object(object) end
end)
L.every(600000,function()
    Kinds.forgetSales()
    for k,v in supply do if v.untilTime<=now() then supply[k]=nil end end
end)
