-- LeonidaMP casino ledger. Preserve ledger compatibility. See NOTICE.md for upstream credits and LGPL terms.
Casino = {}
local C, api, people = Casino, LM.sdk, LM.players
local wallets = {"cash","bank","dirty"}
local cache, locks = {}, {}
function C.texts()
    return Config.text[LM.locale(Config.locale)] or Config.text.en
end
function C.say(key, args)
    local template = C.texts()[key] or Config.text.en[key] or key
    return (string.gsub(tostring(template), "{(%w+)}", args or {}))
end
function C.count(value) return LM.lib.comma(value) end
function C.today() return os.date("%Y-%m-%d") end

-- Retain the lock across yields, even when handing off to the next waiter.
function C.alone(id, task, ...)
    local pending = locks[id]
    if not pending then
        pending = {}
        locks[id] = pending
    else
        LM.events.await(function(wake) table.insert(pending,wake) end)
    end
    local args = table.pack(pcall(task,...))
    if #pending == 0 then locks[id] = nil
    else LM.lifecycle.after(0,table.remove(pending,1)) end
    if args[1] then return table.unpack(args,2,args.n) end
    error(args[2],0)
end
local function map(t) return type(t)=="table" and t or {} end
local function units(n) return api.int(n,0) or 0 end
local function total(list)
    local n = 0
    for _,qty in list do n += units(qty) end
    return n
end
function C.book(id)
    if cache[id] then return cache[id] end
    local char = people.getCharacter(id)
    if not char or cache[id] then return cache[id] end
    local src = map(char.metadata.casino)
    local refund = total(map(src.held))
    local record = {
        held={}, items={}, rev=units(src.rev), day=tostring(src.day or ""),
        lost=math.floor(tonumber(src.lost) or 0), wheel=tostring(src.wheel or ""),
        chips=units(src.chips)+refund, back=refund>0 and refund or nil
    }
    for _,w in wallets do record[w]=units(src[w]) end
    for _,p in map(src.items) do
        if type(p)=="table" and type(p.name)=="string" then
            table.insert(record.items,{name=p.name,amount=api.int(p.amount,1) or 1})
        end
    end
    cache[id]=record
    return record
end
local function release(id)
    local r=cache[id]
    if r and not next(r.held) and not people.getPlayerByCitizenId(id) then cache[id]=nil end
end
local function reset(r)
    local date=C.today()
    if date~=r.day then r.day=date r.lost=0 end
end

-- Never retry a timed-out exchange blindly. Confirm its revision first.
local uncertain={timeout=true,not_ready=true,failed=true}
local function commit(id,request,rollback)
    local r=cache[id]
    r.rev+=1
    local snapshot=table.clone(r)
    snapshot.back=nil
    request.meta={casino=snapshot}
    local ok,err=api.call("exchange",id,request,C.say("reasonCash"))
    if ok then return true end
    if uncertain[err] then
        err="unsure"
        for attempt=1,30 do
            LM.events.wait(2000)
            local char=api.call("character.get",id)
            if char then
                if map(char.metadata.casino).rev==snapshot.rev then return true end
                break
            end
            if attempt==30 then print("[casino] Cannot confirm transaction for "..id) end
        end
    else
        r.rev-=1
    end
    if rollback then rollback() end
    return false,err
end
local function describe(p)
    local info=api.shared.items[p.name]
    return tostring(p.amount).." "..(info and info.label or p.name)
end
local function chips(n) return C.count(n).." "..C.say("chip") end
local function pay(id)
    local r=cache[id]
    local blocked
    while r.chips>0 do
        local qty=math.min(1000000,r.chips)
        if not api.call("item.canCarry",id,Config.chip,qty) then blocked=chips(r.chips) break end
        r.chips-=qty
        if not commit(id,{give={{name=Config.chip,count=qty}}},function() r.chips+=qty end) then break end
    end
    for _,w in wallets do
        local qty=r[w]
        if qty>0 then
            r[w]=0
            commit(id,{account=w,money=qty},function() r[w]=qty end)
        end
    end
    for i=#r.items,1,-1 do
        local p=r.items[i]
        if api.call("item.canCarry",id,p.name,p.amount) then
            table.remove(r.items,i)
            commit(id,{give={{count=p.amount,name=p.name}}},function() table.insert(r.items,i,p) end)
        else blocked=blocked or describe(p) end
    end
    local online=blocked and people.getPlayerByCitizenId(id)
    if online then online:notify(C.say("noRoom",{what=blocked}),"warning",8000) end
end
local function reserve(id,n,slot,key)
    local before=slot[key]
    slot[key]=(before or 0)+n
    local ok,why=commit(id,{take={{count=n,name=Config.chip}}},function() slot[key]=before end)
    if ok then return true end
    local messages={not_enough_items="noChips",unsure="unsure"}
    return false,messages[why] or "failed"
end
-- `place`: where they play. "barred": they were told why.
local function welcome(id,place)
    local p=place and people.getPlayerByCitizenId(id)
    return not p or LM.discord.at(p,place)
end
function C.take(id,seat,n,place)
    return C.alone(id,function()
        local r=C.book(id)
        if not r then return false,"failed" end
        reset(r)
        local cap=Config.dailyLoss
        if cap>0 and r.lost+total(r.held)+n>cap then return false,"dailyLoss" end
        if not welcome(id,place) then return false,"barred" end
        return reserve(id,n,r.held,seat)
    end)
end
function C.cashIn(id,n,w,place)
    return C.alone(id,function()
        local r=C.book(id)
        if not r then return false,"failed" end
        if not welcome(id,place) then return false,"barred" end
        local ok,reason=reserve(id,n,r,w)
        if not ok then return false,reason end
        pay(id)
        return true
    end)
end
function C.back(id,seat,n)
    C.alone(id,function()
        local r=C.book(id)
        if not r or n<=0 then return end
        local amount=r.held[seat] or 0
        r.chips+=math.min(amount,n)
        r.held[seat]=amount>n and amount-n or nil
        commit(id,{})
        pay(id)
        release(id)
    end)
end
function C.settle(id,seat,n)
    C.alone(id,function()
        local r=C.book(id)
        if not r then return print("[casino] outstanding chips",id,seat,n) end
        reset(r)
        r.lost+=(r.held[seat] or 0)-n
        r.held[seat]=nil
        r.chips+=n
        commit(id,{})
    end)
end
function C.deliver(id)
    C.alone(id,function()
        if C.book(id) then pay(id) release(id) end
    end)
end
function C.turn(id,prize)
    return C.alone(id,function()
        local r=C.book(id)
        local now=C.today()
        if not r or r.wheel==now then return false end
        local previous=r.wheel
        r.wheel=now
        local n=api.int(prize.amount,1) or 1
        local field=({chips="chips",money="cash"})[prize.give]
        if field then r[field]+=n
        elseif prize.give=="item" then table.insert(r.items,{amount=n,name=prize.name}) end
        return (commit(id,{},function()
            r.wheel=previous
            if field then r[field]-=n
            elseif prize.give=="item" then table.remove(r.items) end
        end))
    end)
end
function C.purse(player)
    local r=C.book(player.citizenid)
    local view={limit=Config.dailyLoss,lost=0,chips=player:itemCount(Config.chip)}
    if not r then return view end
    local date=C.today()
    view.turn=r.wheel~=date
    if r.day==date then view.lost=r.lost end
    view.kept={}
    if r.chips>0 then table.insert(view.kept,chips(r.chips)) end
    for _,w in wallets do
        if r[w]>0 then table.insert(view.kept,LM.currency(r[w])) end
    end
    for _,p in r.items do table.insert(view.kept,describe(p)) end
    return view
end
LM.events.on("playerLoaded",function(player)
    local id=player.citizenid
    C.alone(id,function()
        local r=C.book(id)
        if not r then return end
        local returned=r.back
        if returned then r.back=nil commit(id,{}) end
        pay(id)
        if returned and player.source then player:notify(C.say("givenBack",{count=C.count(returned)}),"info",8000) end
    end)
end)
LM.events.on("playerUnloaded",function(p) C.alone(p.citizenid,release,p.citizenid) end)

House={}
local H,business,policy=House,LM.society,Config.company
local operators,balances,exposures={},{},{}
local credit=map(store.get("debts"))
local function record(job,n)
    credit[job]=n>0 and n or nil
    store.set("debts",credit)
end
function H.look(job)
    local info=api.shared.jobs[job]
    if not (info and info.society) then balances[job]=0 return end
    local roster=business.members(job)
    if roster then
        operators[job]=false
        for _,member in roster do
            local role=info.grades[member.grade+1]
            if role and role.isBoss==true then operators[job]=true break end
        end
    end
    balances[job]=business.balance(job) or 0
end
function H.job(place)
    local name=place.data.company
    if name=="none" then return nil end
    name=if name==nil then policy.job else tostring(name)
    return api.shared.jobs[name] and name or nil
end
function H.owned(place)
    local key=H.job(place)
    if key and operators[key]==nil then H.look(key) end
    return operators[key] and key or nil
end
function H.calm(t) exposures[t.id]=nil end
function H.can(t,cost)
    local key=H.owned(t.place)
    if not key then H.calm(t) return true end
    local room=(balances[key] or 0)+policy.credit-(credit[key] or 0)
    for k,row in exposures do
        if k~=t.id and row.owner==key then room-=row.cost end
    end
    if cost>room then return false end
    exposures[t.id]={owner=key,cost=cost}
    return true
end
local function charge(job,amount,reason)
    local ok,why=business.remove(job,amount,reason)
    if ok then return end
    if why~="not_enough_money" then return print("[casino] debit failed",job,amount,why) end
    local paid=math.min(amount,business.balance(job) or 0)
    if paid>0 and not business.remove(job,paid,reason) then paid=0 end
    record(job,(credit[job] or 0)+amount-paid)
end
function H.result(t,net)
    local key=H.owned(t.place)
    if not key or net==0 then return end
    C.alone("house:"..key,function()
        local reason=C.say("reasonHouse",{game=t.place.label})
        if net<0 then charge(key,-net,reason)
        else
            local due=credit[key] or 0
            if due>0 then record(key,due-net) end
            if net>due and not business.add(key,net-due,reason) then print("[casino] deposit failed",key,net-due) end
        end
        balances[key]=business.balance(key) or balances[key]
    end)
end
function H.share(t,stake,edge)
    local key=H.owned(t.place)
    local dealer=t.croupier
    if not dealer or not key or policy.croupierShare<=0 then return end
    t.part=(t.part or 0)+stake*edge*math.min(100,policy.croupierShare)/100
    local amount=math.floor(t.part)
    if amount<=0 then return end
    local person=people.getPlayerByCitizenId(dealer.cid)
    if person and business.withdraw(key,person,"bank",amount,C.say("reasonShare")) then
        t.part-=amount
        dealer.earned+=amount
        balances[key]=math.max(0,(balances[key] or 0)-amount)
    end
end
function H.croupier(p,place)
    local role=p.job
    local owner=H.job(place)
    return owner~=nil and owner==role.name and role.onDuty and table.find(policy.croupiers,role.grade.name)~=nil
end
local function localized(src)
    local dest=table.clone(src)
    if type(src.label)=="table" then dest.label=src.label[LM.locale(Config.locale)] or src.label.en end
    return dest
end
if policy.job and Config.companyJob then
    LM.events.on("ready",function()
        local job=localized(Config.companyJob)
        job.grades={}
        for index,grade in Config.companyJob.grades do job.grades[index]=localized(grade) end
        LM.registry.registerJob(policy.job,job)
    end)
end
LM.lifecycle.every(30000,function()
    if not api.isReady then return end
    for name in operators do LM.events.thread(H.look,name) end
end)
LM.events.on("jobChanged",function(_,current,previous)
    for _,role in {current,previous} do
        if operators[role.name]~=nil then H.look(role.name) end
    end
end)
LM.registry.registerItem(Config.chip,{
    weight=0,label=function() return C.say("chip") end,description=function() return C.say("chipHelp") end
})
