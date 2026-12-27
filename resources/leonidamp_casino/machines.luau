local T,C,G=Tables,Casino,Games
local function idle(t) return t.phase=="open" end
local function noop() end
local function animate(t,seconds)
    t.round=(t.round or 0)+1
    T.show(t)
    LM.events.wait(1000*seconds)
end
local slot,wheel=Config.slots,Config.wheel
local S,W={alone=true,left=noop,idle=idle},{left=noop,idle=idle}
Kinds.casino_slots,Kinds.casino_wheel=S,W
local chances=G.slotOdds(slot.reels,slot.pays)
local multiplier=0
for _,p in slot.pays do multiplier=math.max(multiplier,p[4]) end
if chances.back>=1 then print("[casino] slots return exceeds stake",chances.back) end
local function roll(stops)
    local line={}
    for i=1,3 do
        local reel=slot.reels[i]
        stops[i]=math.random(#reel)
        line[i]=reel[stops[i]]
    end
    return line
end
function S.open(t)
    local options=t.place.data
    local floor=LM.sdk.int(tonumber(options.min),1) or 1
    local cap=LM.sdk.int(tonumber(options.max),1) or 10000000
    t.bets={}
    for _,n in slot.bets do if floor<=n and n<=cap then table.insert(t.bets,n) end end
    if #t.bets==0 then t.bets=slot.bets end
    t.rule={max=t.bets[#t.bets],min=t.bets[1]}
    t.phase="open"
    if not t.stops then t.stops={} roll(t.stops) end
end
function S.setup(t)
    local payouts={}
    for i,p in slot.pays do payouts[i]={table.unpack(p,1,4)} end
    return {reels=slot.reels,spin=slot.spin,bets=t.bets,chance=chances.each,pays=payouts}
end
function S.odds(_,labels,ui)
    return {{ui.back,C.percent(chances.back),true},{ui.edge,C.percent(1-chances.back)},{labels.hits,C.percent(chances.hits)}}
end
function S.view(t)
    return {bet=t.bet,line=t.line,stops=t.stops,phase=t.phase,win=t.win,round=t.round or 0}
end
local function play(t,id,n)
    local ok,why=C.take(id,t.key,n,t.place)
    if ok then
        t.stakes[id]=n
        local factor,index=G.slotPays(roll(t.stops),slot.pays)
        local prizes={[id]=factor*n}
        T.payOut(t,prizes)
        t.win,t.bet,t.line=prizes[id],n,index
        animate(t,slot.spin)
        T.deliver(prizes)
    else
        local p=LM.players.getPlayerByCitizenId(id)
        if p and why~="barred" then T.say(p,why or "failed") end
    end
    t.phase="open"
    T.show(t)
end
function S.act(t,p,action,n)
    if not idle(t) or action~="spin" then return end
    if type(n)~="number" or not table.find(t.bets,n) then return T.say(p,"badBet") end
    if T.may(t,p,n,multiplier*n) and idle(t) then
        t.phase="spin"
        T.step(t,play,p.citizenid,n)
    end
end
function S.tick(t) if t.phase=="spin" then t.phase="open" end end
function W.open(t) t.rule,t.till,t.phase={},nil,"open" end
function W.view(t,p)
    local out={part=t.part,round=t.round or 0,who=t.who,phase=t.phase,me=p.citizenid==t.cid}
    if t.till then out.left=math.max(0,math.floor(1000*(t.till-now()))) end
    return out
end
local function turn(t,p)
    local index=G.wheelDraw(wheel.parts)
    if C.turn(p.citizenid,wheel.parts[index]) then
        t.cid,t.who,t.part=p.citizenid,p.fullname,index
        t.till=now()+wheel.spin
        animate(t,wheel.spin)
        t.till,t.phase=now()+4,"paid"
        LM.events.thread(C.deliver,t.cid)
    else
        t.phase="open"
        T.say(p,"spunToday")
    end
    T.show(t)
end
function W.act(t,p,action)
    if action~="spin" or not idle(t) then return end
    t.phase="spin"
    T.step(t,turn,p)
end
function W.tick(t)
    if t.phase=="spin" or (t.phase=="paid" and t.till<=now()) then W.open(t) T.show(t) end
end
local function caption(p)
    local n=LM.sdk.int(p.amount,1) or 1
    if p.give=="money" then return LM.currency(n) end
    if p.give=="chips" then return C.count(n) end
    if p.give~="item" then return "–" end
    local item=LM.sdk.shared.items[p.name]
    local name=item and item.label or p.name
    return n==1 and name or n.." "..name
end
function W.setup()
    local data={parts={},spin=wheel.spin}
    for i,p in wheel.parts do data.parts[i]={share=p.share or 1,give=p.give,label=caption(p)} end
    return data
end
function W.odds(_,_,ui)
    local sums,rows,weight={},{},0
    for _,p in W.setup().parts do
        local title=p.label
        if p.give=="nothing" then title=ui.noPrize
        elseif p.give=="chips" then title=title.." "..C.say("chip") end
        sums[title]=(sums[title] or 0)+p.share
        weight+=p.share
    end
    for title,n in sums do table.insert(rows,{title,C.percent(n/weight)}) end
    table.sort(rows,function(a,b)
        if sums[a[1]]==sums[b[1]] then return a[1]<b[1] end
        return sums[a[1]]>sums[b[1]]
    end)
    return rows
end
