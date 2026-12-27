local cfg,biz,T,C=Config.cage,Config.company,Tables,Casino
local function none() end
local desk={always=true,tick=none,left=none,idle=function() return true end,odds=function() return {} end}
Kinds.casino_cage=desk
function desk.open(t) t.rule,t.phase={},"open" end
function desk.setup()
    return {chips={5,25,100,500,1000,5000},most=cfg.most,cashInto=cfg.cashInto,buyWith=cfg.buyWith}
end
local function listing(t)
    local name=House.job(t.place)
    if name and biz.price and not House.owned(t.place) and name==biz.job then return LM.sdk.shared.jobs[name] end
end
function desk.view(t,p)
    local page={money={},phase="open"}
    for _,key in cfg.buyWith do page.money[key]=p:getMoney(key) end
    local offer=listing(t)
    if offer then page.sale={company=offer.label,can=p:getMoney("bank")>=biz.price,price=LM.currency(biz.price)} end
    return page
end
local function purchase(t,p)
    local key=House.job(t.place)
    if key then House.look(key) end
    local job=listing(t)
    if not job or not p.source then return T.say(p,"notForSale") end
    local called,right=pcall(call,"leonidamp_society","needs",key)
    local why=LM.discord.missing(p,called and right or nil)
    if why then return p:notify(why,"error") end
    if not LM.discord.at(p,t.place) then return end
    local args={company=job.label}
    local ok,why=p:removeMoney("bank",biz.price,C.say("reasonCompany",args))
    if not ok then return T.say(p,why=="timeout" and "unsure" or "noMoney") end
    local rank
    for _,role in job.grades do if role.isBoss then rank=role.level end end
    if rank and p:setJob(key,rank) then
        House.look(key)
        print("[casino] ownership transferred",p.fullname,p.citizenid,job.label)
        return T.say(p,"ownerNow",args,true)
    end
    if not p:addMoney("bank",biz.price,C.say("reasonRefund",args)) then print("[casino] refund due",p.citizenid,biz.price) end
    T.say(p,"failed")
end
local function exchange(t,p,kind,n,w)
    if kind=="own" then return C.alone("sale",purchase,t,p) end
    if kind=="take" then return C.deliver(p.citizenid) end
    -- Not for "take": what waits for them there is theirs.
    if not LM.discord.at(p,t.place) then return end
    if kind=="cash" then
        local paid,err=C.cashIn(p.citizenid,n,w,t.place)
        if err=="barred" then return end
        if paid then return T.say(p,"cashed",{amount=LM.currency(n)},true) end
        return T.say(p,err or "failed")
    end
    local lines={}
    for first=1,n,10000 do
        table.insert(lines,{price=1,count=math.min(10000,n-first+1),name=Config.chip})
    end
    local paid,err=p:buy(lines,w,C.say("reasonBuy"))
    if paid then return T.say(p,"bought",{count=C.count(n)},true) end
    T.say(p,({timeout="unsure",not_enough_money="noMoney"})[err] or "failed")
end
local active={}
function desk.act(t,p,kind,value,w)
    local id=p.citizenid
    if active[id] then return end
    local amount
    if kind=="cash" or kind=="buy" then
        local allowed=kind=="cash" and cfg.cashInto or cfg.buyWith
        amount=type(value)=="number" and LM.sdk.int(value,1)
        if not amount or type(w)~="string" or not table.find(allowed,w) then return T.say(p,"badBet") end
        if amount>cfg.most then return T.say(p,"tooMuch",{max=C.count(cfg.most)}) end
        if kind=="buy" and p:getMoney(w)<amount then return T.say(p,"noMoney") end
        if kind=="cash" and p:itemCount(Config.chip)<amount then return T.say(p,"noChips") end
    elseif kind~="take" and kind~="own" then return end
    active[id]=true
    local ok,err=pcall(exchange,t,p,kind,amount,w)
    active[id]=nil
    T.show(t)
    if not ok then error(err,0) end
end
