local game,T,G={croupier=true},Tables,Games
Kinds.casino_blackjack=game
local function find(t,id)
    for index,s in t.seats do if s.cid==id then return index,s end end
end
local function timer(t,n)
    t.whole=n and n*1000
    t.till=n and now()+n
end
local function transition(t,phase,duration)
    t.phase=phase
    timer(t,duration)
    T.show(t)
end
local function draw(t)
    if #t.shoe<1 then t.shoe=G.shoe(t.rule.decks) end
    return table.remove(t.shoe)
end
function game.open(t)
    local rules=T.rule(t.place,Config.blackjack)
    rules.seats=math.clamp(rules.seats,1,5)
    t.rule=rules
    t.seats=t.seats or {}
    for i,s in t.seats do
        if s.gone then t.seats[i]=nil continue end
        if s.bet>0 then s.before=s.bet end
        s.ready,s.bet=false,0
        s.hands,s.results,s.won=nil,nil,nil
    end
    t.shoe=t.shoe or {}
    t.phase="open"
    t.step=(t.step or 0)+1
    t.turn,t.shown,t.till,t.hurry,t.dealer=nil,nil,nil,nil,nil
    House.calm(t)
end
function game.idle(t) return t.phase=="open" end
local function public(s,mine)
    local row={name=s.name,me=mine,ready=s.ready,before=s.before,won=s.won,gone=s.gone,bet=s.bet,hands={}}
    for i,h in s.hands or {} do
        local total,soft=G.total(h.cards)
        row.hands[i]={cards=h.cards,sum=total,bet=h.bet,doubled=h.doubled,
            soft=soft and total<21 and not h.done,blackjack=G.blackjack(h),result=s.results and s.results[i]}
    end
    return row
end
local function options(t,seat)
    local hands=t.seats[seat].hands
    return G.moves(hands[t.turn.hand],hands,t.rule)
end
function game.view(t,p)
    local mine=find(t,p.citizenid)
    local out={phase=t.phase,step=t.step,turn=t.turn,seat=mine,whole=t.whole,
        shoe=#t.shoe/(52*t.rule.decks),seats=table.create(t.rule.seats,false),dealer={}}
    if t.till then out.left=math.max(0,math.floor(1000*(t.till-now()))) end
    for i=1,t.rule.seats do
        if t.seats[i] then out.seats[i]=public(t.seats[i],i==mine) end
    end
    if t.dealer then
        out.dealer=table.clone(t.dealer)
        if not t.shown and out.dealer[2] then out.dealer[2]=0 end
        out.dealerSum=G.total(t.shown and t.dealer or {t.dealer[1]})
    end
    if t.turn and mine==t.turn.seat and not t.working then out.moves=options(t,mine) end
    return out
end
local function advance(t)
    t.step+=1
    t.turn=nil
    for i=1,t.rule.seats do
        local s=t.seats[i]
        if not s then continue end
        for k,h in s.hands or {} do
            if s.gone then h.done=true end
            if h.done then continue end
            t.turn={seat=i,hand=k}
            return transition(t,"turn",t.rule.turn)
        end
    end
    transition(t,"dealer",nil)
end
local function payout(t)
    local awards,details,volume={},{},0
    for _,s in t.seats do
        if not s.hands then continue end
        local results,amount={},0
        for k,h in s.hands do
            local chips,reason=G.handBack(h,t.dealer,t.rule)
            results[k]=reason
            amount+=chips
        end
        volume+=s.first
        details[s]=results
        awards[s.cid]=amount
    end
    T.payOut(t,awards)
    LM.events.thread(House.share,t,volume,math.max(0,G.blackjackEdge(t.rule))/100)
    for s,results in details do s.won,s.results=awards[s.cid],results end
    t.phase="paid"
    timer(t,t.rule.pause)
    T.deliver(awards)
    T.show(t)
end
local function deal(t)
    t.hurry=nil
    transition(t,"deal",nil)
    T.settled(t)
    if not next(t.stakes) then return game.open(t) end
    local decks=t.rule.decks
    if #t.shoe<math.max(22,decks*52*t.rule.reshuffle) then t.shoe=G.shoe(decks) end
    local order={}
    for i=1,t.rule.seats do
        local s=t.seats[i]
        if s and t.stakes[s.cid] then
            s.first=t.stakes[s.cid]
            local cards={}
            s.hands={{bet=s.first,cards=cards}}
            table.insert(order,cards)
        end
    end
    t.dealer,t.shown={},false
    table.insert(order,t.dealer)
    for round=1,2 do for _,cards in order do cards[round]=draw(t) end end
    for _,s in t.seats do
        local h=s.hands and s.hands[1]
        if h and G.total(h.cards)==21 then h.done=true end
    end
    T.show(t)
    LM.events.wait((0.56*#order+0.5)*1000)
    if G.total(t.dealer)~=21 then return advance(t) end
    t.shown,t.phase=true,"dealer"
    T.show(t)
    LM.events.wait(1200)
    payout(t)
end
local function contested(t)
    for _,s in t.seats do
        for _,h in s.hands or {} do
            if G.total(h.cards)<=21 and not G.blackjack(h) then return true end
        end
    end
    return false
end
local function dealer(t)
    local live=contested(t)
    repeat
        local untilTime=now()+(t.croupier and 8 or 0.8)
        t.hurry=nil
        repeat LM.events.wait(100) until now()>=untilTime or t.hurry
        t.hurry=nil
        if t.shown then table.insert(t.dealer,draw(t)) end
        t.shown=true
        T.show(t)
    until not live or not G.dealerHits(t.dealer,t.rule)
    LM.events.wait(900)
    payout(t)
end
local extra={double=true,split=true}
local function play(t,action)
    local pos=t.turn
    local s=t.seats[pos.seat]
    local h=s.hands[pos.hand]
    if extra[action] then
        local ok,why=Casino.take(s.cid,t.key,h.bet)
        if not ok then
            local p=LM.players.getPlayerByCitizenId(s.cid)
            if p then T.say(p,why or "failed") end
            timer(t,math.max(5,t.till-now()))
            return T.show(t)
        end
        t.stakes[s.cid]+=h.bet
    end
    G.play(s,pos.hand,action,function() return draw(t) end)
    if h.done then
        T.show(t)
        if action~="stand" then LM.events.wait(700) end
        return advance(t)
    end
    t.step+=1
    timer(t,t.rule.turn)
    T.show(t)
end
function game.came(t,p)
    local _,s=find(t,p.citizenid)
    if s then s.gone=nil end
end
function game.left(t,id)
    local i,s=find(t,id)
    if not s then return end
    if not game.idle(t) and (s.hands or t.phase=="deal") then s.gone=true return end
    t.seats[i]=nil
    if t.stakes[id] or t.staking[id] then
        T.stake(t,id,0,function()
            if game.idle(t) and not next(t.stakes) then timer(t,nil) end
        end)
    end
end
local function risk(t,n,replace)
    for id,v in t.stakes do if id~=replace then n+=v end end
    return n*2
end
local function wager(t,p,i,value)
    if not game.idle(t) then return T.say(p,"betsClosed") end
    local s=t.seats[i]
    local n=type(value)=="number" and LM.sdk.int(value,0,10000000)
    if not n then return T.say(p,"badBet") end
    if n>0 and n<t.rule.min then return T.say(p,"underMin",{min=t.rule.min}) end
    if (n>0 and not T.may(t,p,n,risk(t,n,s.cid))) or not game.idle(t) then return T.show(t) end
    T.stake(t,s.cid,n,function(ok)
        if not ok then return end
        s.ready,s.bet=false,n
        if not next(t.stakes) then timer(t,nil)
        elseif not t.till and game.idle(t) then timer(t,t.croupier and Config.company.patience or t.rule.seconds) end
        if n>0 and (s.gone or s~=t.seats[i]) then T.stake(t,s.cid,0,function() end) end
    end)
end
local function sit(t,p,old,value)
    local index=type(value)=="number" and LM.sdk.int(value,1,t.rule.seats)
    if not index then return end
    if T.isCroupier(t,p) then return T.say(p,"croupierNoBet") end
    local id=p.citizenid
    if old then
        if not game.idle(t) or t.stakes[id] or t.staking[id] or t.seats[index] then return end
        t.seats[old]=nil
    elseif t.seats[index] then return T.say(p,"seatTaken") end
    t.seats[index]={name=p.fullname,cid=id,ready=false,bet=0}
    T.show(t)
end
function game.act(t,p,action,value)
    local id=p.citizenid
    local i,s=find(t,id)
    if action=="go" then
        if T.isCroupier(t,p) and (t.phase=="dealer" or game.idle(t) and next(t.stakes)) then t.hurry=true end
    elseif action=="sit" then sit(t,p,i,value)
    elseif not s then return
    elseif action=="up" then
        if not s.hands or t.phase=="paid" then game.left(t,id) T.show(t) end
    elseif action=="bet" then wager(t,p,i,value)
    elseif action=="ready" then
        if game.idle(t) and t.stakes[id] then s.ready=not s.ready T.show(t) end
    elseif extra[action] or action=="hit" or action=="stand" then
        local function valid() return t.phase=="turn" and t.step==value and not t.working and t.turn.seat==i end
        if not valid() or not options(t,i)[action] then return end
        if extra[action] then
            local n=s.hands[t.turn.hand].bet
            if n>p:itemCount(Config.chip) then return T.say(p,"noChips") end
            if not House.can(t,risk(t,n)) then return T.say(p,"houseShort") end
            if not valid() then return end
        end
        T.step(t,play,action)
    end
end
function game.tick(t)
    local expired=t.till and now()>=t.till
    if game.idle(t) and next(t.stakes) then
        if not t.hurry and not expired then
            if t.croupier then return end
            for _,s in t.seats do if s.bet~=0 and not s.ready then return end end
        end
        T.step(t,deal)
    elseif t.phase=="turn" and (expired or t.seats[t.turn.seat].gone) then T.step(t,play,"stand")
    elseif t.phase=="dealer" then T.step(t,dealer)
    elseif t.phase=="paid" and expired then game.open(t) T.show(t) end
end
function game.setup(t)
    local r=t.rule
    return {chips=r.chips,deal=280,min=r.min,max=r.max,soft17=r.hitSoft17==true,pays=r.pays[1].." : "..r.pays[2]}
end
function game.odds(t,labels,ui)
    local r=t.rule
    return {
        {ui.edgeBest,string.format("~ %.1f %%",math.max(0,G.blackjackEdge(r))),true},
        {labels.blackjack,game.setup(t).pays},{labels.dealer,r.hitSoft17 and labels.soft17 or labels.all17},
        {labels.decks,tostring(r.decks)},{labels.split,tostring(r.hands)},{labels.double,r.doubleAfterSplit and labels.yes or labels.no}
    }
end
