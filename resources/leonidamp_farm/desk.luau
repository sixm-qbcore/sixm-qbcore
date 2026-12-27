Desk={}
local R=Rounds
local function nearby(p,place)
    if not R.able(p) then p:notify(Say(R.able(p,true) and "getOut" or "unable"),"error") return false end
    if not p:isNear(place,6) then
        p:notify(Say("walkedAway"),"warning")
        return false
    end
    -- Also when the menu was brought up again or was open for long.
    return LM.discord.at(p,place)
end
local function rate(job)
    local amount=job.bonus
    for _,s in job.steps do
        if s.kind=="sell" then return nil end
        local n=s.count>0 and s.count or math.max(1,#s.spots)
        if s.kind=="deliver" then n*=s.per end
        amount+=n*(s.pay or 0)
    end
    return amount>0 and amount or nil
end
local function names(r)
    local list={}
    for i,id in r.order do list[i]=r.members[id].player.fullname end
    return list
end
local function clock(seconds)
    seconds=math.max(0,math.ceil(seconds))
    return string.format("%d:%02d",seconds//60,seconds%60)
end
local function interactKey()
    local key=(LM.sdk.shared.config.keys or {}).interact
    return (type(key)=="string" and key~="" and key or "e"):upper()
end
-- Who has the menu of a job's place open now, by citizen id. It was made before a crew came, grew or went, so then they
-- get it again. Not one left open for long: another menu may cover it.
local watching={}
function Desk.renew(id)
    for cid,w in table.clone(watching) do
        if w.job~=id or now()-w.at>120 then continue end
        watching[cid]=nil
        w.old=true
        LM.events.thread(Desk.open,w.player,w.place,true)
    end
end
local function lobby(r,place)
    r.view=(r.view or 0)+1
    local version,p=r.view,r.members[r.leader].player
    local rows={{icon="check",value="go",label=Say("crewGo")}}
    for _,who in names(r) do table.insert(rows,{label=who,disabled=true,icon="person"}) end
    rows[1].right=Say("crewSize",{count=#r.order,most=r.job.crew})
    local left=math.max(1,r.waitTill-now())
    local go=p:menu({items=rows,title=Say("crewTitle"),subtitle=Say("crewHelp",{name=r.name,key=interactKey(),time=clock(left)}),
        near=place,timeout=left,back=false})
    if r.over or r.started or version~=r.view then return end
    if go~="go" or not nearby(p,place) then return R.dissolve(r) end
    if R.begin(r,true)==false then
        r.waitTill=math.max(r.waitTill,now()+30)
        return lobby(r,place)
    end
    Desk.renew(r.job.id)
end
-- Someone left a crew that still waits.
function Desk.crewChanged(r)
    if r.over or r.started or not r.place then return end
    LM.events.thread(lobby,r,r.place)
    Desk.renew(r.job.id)
end
local function start(p,place,j,choice)
    if not R.allowed(p,j) then return p:notify(Say("notForYou"),"warning") end
    if R.of[p.citizenid] then return p:notify(Say("busyElsewhere"),"warning") end
    local delay=R.wait(p,j)
    if delay>0 then return p:notify(Say("waitMore",{minutes=math.ceil(delay/60)}),"warning") end
    if type(choice)=="table" then
        if choice.job.id~=j.id or not R.join(p,choice) then return p:notify(Say("crewGone"),"warning") end
        p:notify(Say("crewIn",{name=choice.name}),"success",8000)
        for cid,m in choice.members do
            if cid~=p.citizenid then m.player:notify(Say("crewJoined",{name=p.fullname}),"success") end
        end
        choice.waitTill=now()+Config.crewWait
        Desk.renew(j.id)
        return LM.events.thread(lobby,choice,place)
    end
    if choice~="start" and choice~="crew" then return end
    local r=R.gather(p,j)
    if not r then return end
    if choice=="start" then return R.begin(r) end
    r.waitTill,r.place=now()+Config.crewWait,place
    local call=Say("crewCall",{name=p.fullname,job=j.label,key=interactKey(),time=clock(Config.crewWait)})
    -- Only those who could join: the others would come for nothing.
    for _,other in LM.players.nearbyPlayers(p.source,Config.crewCall) do
        if R.of[other.citizenid] or not R.able(other,true) or not R.allowed(other,j) or R.wait(other,j)>0 then continue end
        other:notify(call,"info",12000)
    end
    Desk.renew(j.id)
    lobby(r,place)
end
local function teams(rows,j)
    if j.crew<2 then return end
    table.insert(rows,{label=Say("startCrew"),description=Say("startCrewHelp",{count=j.crew}),icon="people",value="crew"})
    local list={}
    for id,r in R.of do
        if id==r.leader and r.job.id==j.id and not r.started and not r.test then table.insert(list,r) end
    end
    table.sort(list,function(a,b) return a.name<b.name end)
    for _,r in list do
        table.insert(rows,{label=Say("joinCrew",{name=r.name}),right=Say("crewSize",{count=#r.order,most=j.crew}),
            description=Say("joinCrewHelp",{names=table.concat(names(r),", "),time=clock((r.waitTill or now())-now())}),
            disabled=#r.order>=j.crew,icon="people",value=r})
    end
end
local function choices(p,j)
    local first={value="start",icon="check",label=Say("start")}
    if j.car~="" and j.deposit>0 then first.description=Say("startHelp",{price=LM.currency(j.deposit)}) end
    local rows={first}
    teams(rows,j)
    for i,v in j.shop do
        table.insert(rows,{value=i,label=Say("buy",{item=ItemLabel(v.name)}),icon=v.name:find("pick") and "pick" or "shop",right=LM.currency(v.price)})
    end
    local cash=rate(j)
    table.insert(rows,{label=Say("pays"),disabled=true,icon="cash",right=cash and Say("paysAbout",{price=LM.currency(cash)}) or Say("paysSales")})
    if j.levelXp>0 then
        local level=R.level(p,j)
        local need=level*j.levelXp-(R.book(p).xp[j.id] or 0)
        table.insert(rows,{label=Say("level"),icon="star",disabled=true,right=Say("levelOf",{level=level,most=j.levelMax}),
            description=level>=j.levelMax and Say("levelTop") or Say("levelHelp",{xp=need,percent=j.levelPay})})
    end
    return rows
end
local function buy(p,j,item)
    local failure
    for _,w in {"cash","bank"} do
        local ok,err=p:buy({{count=1,name=item.name,price=item.price}},w,j.label)
        if ok then return p:notify(Say("bought",{item=ItemLabel(item.name),price=LM.currency(item.price)}),"success") end
        failure=err
        if err~="not_enough_money" then break end
    end
    p:notify(Why(failure),"error")
end
function Desk.round(p,r,why)
    local leader=r.leader==p.citizenid
    local step=r.job.steps[r.step]
    local list=names(r)
    local rows={}
    if step then rows[1]={label=Say("nowTo"),icon="pin",description=StepName(step),disabled=true} end
    local at=#rows+1
    rows[at]={label=Say(leader and "stop" or "leaveCrew"),icon="cross",value="stop",description=leader and r.object and Say("stopHelp") or nil}
    if #list>1 then table.insert(rows,{label=Say("crewIs"),icon="people",description=table.concat(list,", "),disabled=true}) end
    local result=p:menu({title=r.job.label,subtitle=why,items=rows,near=false,at=at})
    if result=="stop" and R.of[p.citizenid]==r then R.leave(p) end
end
-- `again`: brought up again because a crew changed. Then nothing is said to someone who has gone on meanwhile.
function Desk.open(p,place,again)
    local j=Jobs.all[place.name]
    if again and (not p.source or not j or not j.live or R.of[p.citizenid] or not R.able(p) or not p:isNear(place,6)) then return end
    local function off() p:notify(Say("jobOff"),"warning") end
    if not j or not j.live then return off() end
    if not nearby(p,place) then return end
    local existing=R.of[p.citizenid]
    if existing then
        local reason
        if existing.job.id~=j.id then
            reason=Say("otherRound",{job=existing.job.label})
            p:notify(reason,"warning",8000)
        end
        return Desk.round(p,existing,reason)
    end
    while true do
        local watch={job=j.id,player=p,place=place,at=now()}
        watching[p.citizenid]=watch
        local choice=p:menu({items=choices(p,j),title=j.label,subtitle=j.about~="" and j.about or nil})
        if watch.old then return end -- a newer one shows it
        if watching[p.citizenid]==watch then watching[p.citizenid]=nil end
        if not choice or not nearby(p,place) then return end
        j=Jobs.all[place.name]
        if not j or not j.live then return off() end
        if type(choice)~="number" then return start(p,place,j,choice) end
        if j.shop[choice] and LM.events.cooldown(p.source,"buy",0.7) then buy(p,j,j.shop[choice]) end
    end
end
LM.registry.registerPlaceType("farm",{
    label=function() return Say("place") end,prompt=function() return Say("placePrompt") end,
    icon="blip_ambient_toolbox",radius=2,group="farm",need=true
},Desk.open)
LM.events.registerCommand("work",{playersOnly=true,help=function() return Say("workHelp") end},function(ctx)
    local p=ctx.player
    local r=R.of[p.citizenid]
    if r then Desk.round(p,r) else p:notify(Say("noWork")) end
end)
