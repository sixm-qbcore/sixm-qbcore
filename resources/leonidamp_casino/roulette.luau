local R,T,G={croupier=true},Tables,Games
Kinds.casino_roulette=R
function Casino.percent(f)
    local s=string.format("%.2f",100*f)
    return s:gsub("0+$",""):gsub("%.$","").." %"
end
function R.setup(t)
    local config={}
    for _,k in {"min","max","chips","spin","seconds"} do config[k]=t.rule[k] end
    return config
end
function R.odds(_,names,ui)
    local rows={{ui.edge,Casino.percent(1-G.rouletteReturn),true}}
    local cases={18,12,6,4,3,2,1}
    for i,key in {"even","dozen","six","four","three","two","one"} do
        local count=cases[i]
        rows[i+1]={names[key] or key,tostring(36/count-1).." : 1",false,Casino.percent(count/37)}
    end
    return rows
end
function R.idle(t) return t.phase=="open" end
function R.open(t)
    t.phase="open"
    t.rule=T.rule(t.place,Config.roulette)
    t.bets={}
    t.last=t.last or {}
    t.round=(t.round or 0)+1
    t.number,t.won,t.till=nil,nil,nil
    House.calm(t)
end
function R.view(t,p)
    local id=p.citizenid
    local mine=t.bets[id] or {}
    local out={phase=t.phase,round=t.round,last=t.last,spots=mine.spots or {},ready=mine.ready or false,
        bets={},seq=t.seqs and t.seqs[id]}
    if t.till then out.left=math.max(0,math.floor(1000*(t.till-now()))) end
    if t.phase=="spin" or t.phase=="paid" then out.number=t.number end
    for who,b in t.bets do
        if not next(b.spots) then continue end
        local row=table.clone(b)
        row.me=who==id
        row.total=t.stakes[who] or b.total
        row.won=t.won and t.won[who]
        table.insert(out.bets,row)
    end
    table.sort(out.bets,function(a,b) return a.tone<b.tone end)
    return out
end
local function colour(t)
    local used={}
    for _,b in t.bets do used[b.tone]=true end
    for n=1,8 do if not used[n] then return n end end
    return 1
end
local function remove(t,id)
    t.bets[id]=nil
    if not next(t.bets) then t.till=nil end
end
function R.left(t,id)
    if R.idle(t) and (t.stakes[id] or t.staking[id]) then T.stake(t,id,0,function() remove(t,id) end) end
end
local function validate(input)
    if type(input)~="table" then return end
    local amount,count=0,0
    for pos,n in input do
        if count>=80 or type(pos)~="string" or not G.spots[pos] or type(n)~="number" or not LM.sdk.int(n,1,10000000) then return end
        count+=1
        amount+=n
    end
    return amount
end
function R.act(t,p,action,data,seq)
    local id=p.citizenid
    if action=="ready" and R.idle(t) and t.stakes[id] and t.bets[id] then
        t.bets[id].ready=not t.bets[id].ready
        return T.show(t)
    end
    if action=="go" and T.isCroupier(t,p) and R.idle(t) and next(t.stakes) then t.hurry=true end
    if action~="bets" then return end
    local function ack(reason,args)
        if reason then T.say(p,reason,args) end
        t.seqs=t.seqs or {}
        t.seqs[id]=LM.sdk.int(seq,0)
        T.show(t)
    end
    if not R.idle(t) then return ack("betsClosed") end
    local n=validate(data)
    if not n then return ack("badBet") end
    local choice=table.clone(data)
    for _,v in choice do if v<t.rule.min then return ack("underMin",{min=t.rule.min}) end end
    if n>0 then
        local exposure={choice}
        for k,b in t.bets do if k~=id then table.insert(exposure,b.spots) end end
        if not T.may(t,p,n,G.rouletteRisk(exposure)) or not R.idle(t) then return ack() end
    end
    local name=p.fullname
    T.stake(t,id,n,function(ok)
        ack()
        if not ok then return end
        if n==0 then return remove(t,id) end
        local row=t.bets[id] or {tone=colour(t),name=name}
        row.ready,row.total,row.spots=false,n,choice
        t.bets[id]=row
        if not R.idle(t) then return end
        t.till=t.till or now()+(t.croupier and Config.company.patience or t.rule.seconds)
        if not LM.players.getPlayerByCitizenId(id) then R.left(t,id) end
    end)
end
local function spin(t)
    t.phase,t.hurry,t.till="close",nil,nil
    T.show(t)
    T.settled(t)
    if not next(t.stakes) then return R.open(t) end
    local ball,volume=math.random(0,36),0
    t.back={}
    for id,n in t.stakes do
        volume+=n
        t.back[id]=G.rouletteBack(t.bets[id].spots,ball)
    end
    T.payOut(t,t.back)
    LM.events.thread(House.share,t,volume,1-G.rouletteReturn)
    t.number=ball
    t.phase="spin"
    t.till=now()+t.rule.spin
    T.show(t)
end
function R.tick(t)
    local expired=t.till and t.till<=now()
    if R.idle(t) then
        if not next(t.stakes) then return end
        if not expired and not t.hurry then
            if t.croupier then return end
            for _,b in t.bets do if not b.ready then return end end
        end
        return T.step(t,spin)
    end
    if not expired then return end
    if t.phase=="paid" then R.open(t)
    elseif t.phase=="spin" then
        table.insert(t.last,1,t.number)
        t.last[15]=nil
        t.phase,t.won,t.till="paid",t.back,now()+t.rule.pause
        T.deliver(t.back)
    else return end
    T.show(t)
end
