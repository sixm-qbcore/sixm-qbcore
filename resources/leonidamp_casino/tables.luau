Kinds={}
Tables={all={}}
local T,C,net,async=Tables,Casino,LM.network,LM.events.thread
local page="leonidamp_casino:page"
local visits,ready,quota={},{},{}
function T.well(p)
    return p.source~=nil and LM.players.getPlayer(p.source)==p and not (p.metadata.isDead or p.metadata.cuffed)
end
local function present(t,p)
    return T.well(p) and p:isNear(t.place,Config.reach+(tonumber(t.place.radius) or 2))
end
function T.isCroupier(t,p)
    return t.croupier~=nil and p.citizenid==t.croupier.cid
end
function T.rule(place,defaults)
    local out=table.clone(defaults)
    for _,key in {"min","max"} do
        out[key]=LM.sdk.int(tonumber(place.data[key]),1) or defaults[key]
    end
    out.max=math.max(out.max or 1,out.min or 1)
    return out
end
function T.open()
    local h=Config.hours
    if not h or type(world)~="table" or type(world.get)~="function" then return true end
    local clock=world.get().hour
    if h.from>h.to then return clock<h.to or clock>=h.from end
    return clock<h.to and clock>=h.from
end
function T.say(p,key,args,ok)
    if not p.source then return end
    local msg=C.say(key,args)
    if visits[p.source] then net.send(p.source,page,{good=ok==true,told=msg})
    else p:notify(msg,ok and "success" or "warning") end
end
function T.may(t,p,amount,risk)
    if visits[p.source]~=t then return false end
    local function deny(k,x) T.say(p,k,x) return false end
    if T.isCroupier(t,p) then return deny("croupierNoBet") end
    if not T.open() then return deny("closed",{from=Config.hours.from}) end
    if amount>t.rule.max then return deny("overMax",{max=C.count(t.rule.max)}) end
    if amount-(t.stakes[p.citizenid] or 0)>p:itemCount(Config.chip) then return deny("noChips") end
    return House.can(t,risk) or deny("houseShort")
end
local function refresh(t,p)
    local game=Kinds[t.kind]
    local state=game.view(t,p)
    state.purse=C.purse(p)
    state.purse.well=T.well(p)
    state.running=T.isCroupier(t,p)
    state.croupier=t.croupier and t.croupier.name or nil
    state.mayRun=not t.croupier and game.croupier==true and House.croupier(p,t.place)
    if visits[p.source]==t then net.send(p.source,page,{state=state}) end
end
function T.show(t)
    if t.telling then return end
    t.telling=true
    LM.lifecycle.after(40,function()
        t.telling=nil
        for _,p in t.here do async(refresh,t,p) end
    end)
end

-- Coalesce edits while waiting for an inventory transaction.
local function reconcile(t,id)
    while t.wishes[id] do
        local request=t.wishes[id]
        t.wishes[id]=nil
        local delta=request.total-(t.stakes[id] or 0)
        local ok,err=true,nil
        if delta<0 then C.back(id,t.key,-delta)
        elseif delta>0 then ok,err=C.take(id,t.key,delta,t.place) end
        if not ok then
            local p=LM.players.getPlayerByCitizenId(id)
            if p and err~="barred" then T.say(p,err or "failed") end
        else t.stakes[id]=request.total>0 and request.total or nil end
        request.done(ok)
        T.show(t)
    end
end
function T.stake(t,id,amount, callback)
    t.wishes[id]={total=amount,done=callback}
    if t.staking[id] then return end
    t.staking[id]=true
    async(function()
        local ok,e=pcall(reconcile,t,id)
        t.staking[id]=nil
        if not ok then error(e,0) end
    end)
end
function T.settled(t)
    while next(t.staking) do LM.events.wait(30) end
end
function T.payOut(t,awards)
    local income=0
    for id,paid in table.clone(t.stakes) do
        local prize=awards[id] or 0
        t.stakes[id]=nil
        C.settle(id,t.key,prize)
        income+=paid-prize
        if Config.bigWin>0 and prize-paid>=Config.bigWin then print("[casino] winner",id,prize-paid,t.place.label,t.place.name) end
    end
    House.calm(t)
    async(House.result,t,income)
end
function T.deliver(awards)
    for id in awards do async(C.deliver,id) end
end
local function recover(t,err)
    for id,n in table.clone(t.stakes) do
        t.stakes[id]=nil
        async(C.back,id,t.key,n)
    end
    House.calm(t)
    Kinds[t.kind].open(t)
    T.show(t)
    error(err,0)
end
function T.step(t,action,...)
    local params=table.pack(...)
    t.working=true
    async(function()
        local ok,e=pcall(action,t,table.unpack(params,1,params.n))
        t.working=false
        if not ok then recover(t,e) end
    end)
end
function T.leave(src,hide)
    local t=visits[src]
    if not t then return end
    visits[src]=nil
    for i,p in t.here do
        if src~=p.source and src~=p.was then continue end
        table.remove(t.here,i)
        if T.isCroupier(t,p) then t.croupier=nil end
        Kinds[t.kind].left(t,p.citizenid)
        break
    end
    if hide then net.send(src,page,false) end
    T.show(t)
end
local function layout(t,game)
    local lang=C.texts()
    local words=table.clone(Config.text.en.page)
    for key,v in lang.page or {} do if words[key]~=nil then words[key]=v end end
    local copy=lang.games[t.kind] or Config.text.en.games[t.kind]
    local style=LM.sdk.shared.config
    return {id=t.key,game=string.sub(t.kind,8),title=copy.title,place=t.place.label,
        theme=style.theme,currency=style.currency or "$",info=copy.info,words=words,
        rows=game.odds(t,copy.rows or {},words),setup=game.setup and game.setup(t) or nil}
end
local function join(key,p,place)
    local game=Kinds[key]
    if not T.well(p) then return p:notify(C.say("unable"),"error") end
    if not ready[p.source] then return p:notify(C.say("noPage"),"warning") end
    if not game.always and not T.open() then return p:notify(C.say("closed",{from=Config.hours.from}),"warning") end
    T.leave(p.source,false)
    local id=place.id
    local t=T.all[id] or {id=id,kind=key,key=tostring(id),stakes={},wishes={},staking={},here={}}
    T.all[id]=t
    t.place=place
    if not t.phase then game.open(t) end
    if game.alone and #t.here>0 then return p:notify(C.say("taken"),"warning") end
    visits[p.source]=t
    p.was=p.source
    table.insert(t.here,p)
    House.owned(place)
    if visits[p.source]~=t then return end
    if game.came then game.came(t,p) end
    net.send(p.source,page,{open=layout(t,game)})
    refresh(t,p)
    T.show(t)
end
for _,name in {"wheel","cage","blackjack","slots","roulette"} do
    local key="casino_"..name
    local fields={company=Config.text.en.companyField}
    if name~="cage" and name~="wheel" then fields.min=Config.text.en.minField fields.max=Config.text.en.maxField end
    LM.registry.registerPlaceType(key,{
        label=function() return C.say(key) end,prompt=function() return C.say(name.."Prompt") end,
        group="casino",radius=2,need=name=="cage",fields=fields
    },function(p,place) join(key,p,place) end)
end
local function allowed(src)
    local time=math.floor(now())
    if not quota[src] or quota[src].time~=time then quota[src]={time=time,left=12} end
    quota[src].left-=1
    return quota[src].left>=0
end
net.listen("leonidamp_casino:ready",function(src) ready[src]=true end)
net.listen("leonidamp_casino:do",function(src,key,action,x,y)
    local t,p=visits[src],LM.players.getPlayer(src)
    if not t or not p or t.key~=key or type(action)~="string" or not allowed(src) then return end
    if action=="leave" then return T.leave(src,true) end
    if not present(t,p) then return end
    local game=Kinds[t.kind]
    if action~="run" or not game.croupier then return async(game.act,t,p,action,x,y) end
    local id=p.citizenid
    if T.isCroupier(t,p) then t.croupier=nil
    elseif not t.croupier and House.croupier(p,t.place) and not t.stakes[id] and not t.staking[id] then
        t.croupier={cid=id,name=p.fullname,earned=0}
    end
    T.show(t)
end)
LM.lifecycle.every(200,function()
    for id,t in table.clone(T.all) do
        if t.working then continue end
        local game=Kinds[t.kind]
        if #t.here==0 and not next(t.stakes) and not next(t.staking) and game.idle(t) then T.all[id]=nil
        else
            local ok,e=pcall(game.tick,t)
            if not ok then recover(t,e) end
        end
    end
end)
LM.lifecycle.every(1000,function()
    for src,t in table.clone(visits) do
        local p=LM.players.getPlayer(src)
        if not p then T.leave(src,false)
        elseif not present(t,p) then T.leave(src,true) p:notify(C.say("walkedAway"),"info")
        elseif T.isCroupier(t,p) and not House.croupier(p,t.place) then t.croupier=nil T.show(t) end
    end
end)
LM.events.on("playerUpdated",function(p,field)
    local t=visits[p.source]
    if t and (field=="items" or field=="money" and t.kind=="casino_cage") then refresh(t,p) end
end)
LM.events.on("playerUnloaded",function(_,_,s) T.leave(s,true) end)
LM.lifecycle.listen("player_left",function(p)
    T.leave(p.id,false)
    quota[p.id],ready[p.id]=nil,nil
end)

