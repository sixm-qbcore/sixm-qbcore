-- One counter session per interaction. The core is the only ledger writer.
local ui, ledger = LM.ui, LM.economy
local function language()
    return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local function caption(id,fields)
    local pattern=language()[id] or Config.text.en[id] or id
    if not fields then return pattern end
    return LM.lib.format(pattern,fields)
end
local function decline(actor,err)
    local dict=language().reasons or {}
    local fallback=Config.text.en.reasons
    local key=tostring(err)
    local reason=dict[key] or fallback[key]
    if not reason then print("refused: "..key) end
    ui.notify(actor,reason or dict.other or fallback.other,"error")
end
local function seated(source)
    local entity=source and player(source)
    return entity~=nil and type(entity.car)=="table"
end
local function atDesk(actor,desk,explain)
    local radius=math.max(Config.reach,3+(tonumber(desk.data.radius) or 0))
    if LM.character.isNear(actor,desk,radius) and not (desk.onFoot and seated(actor.source)) then return true end
    if explain then ui.notify(actor,caption("walkedAway"),"warning") end
    return false
end

-- leonidamp_phone knows every phone there is. Without it, the plain one counts.
local function holdsPhone(actor)
    if actor:hasItem("phone") then return true end
    local ok,any=pcall(call,"leonidamp_phone","hasPhone",actor.source)
    return ok and any==true
end
local function mobile(actor)
    return actor and actor.source and LM.player(actor.source)==actor and holdsPhone(actor)
        and not actor:getMeta("isDead") and not actor:getMeta("cuffed")
end
local function valid(actor,desk)
    if desk then return atDesk(actor,desk,true) end
    return mobile(actor)
end
local function statement(actor,phone)
    local entries,err=ledger.getTransactions(actor,"bank",Config.history)
    if not entries then return decline(actor,err) end
    local labels=language().movements or {}
    local rows={}
    for index,entry in entries do
        local value=LM.currency(entry.delta)
        rows[index]={label=labels[entry.reason] or entry.reason,
            right=if entry.delta>0 then "+"..value else value,
            description=os.date(Config.dateFormat,entry.at)}
    end
    if #rows==0 then rows[1]={disabled=true,label=caption("noMovements")} end
    if actor.source and LM.player(actor.source)==actor and (not phone or mobile(actor)) then
        ui.menu(actor,{items=rows,hold=phone==true,title=(phone and "Phone / " or "")..caption("history"),subtitle=LM.currency(ledger.getMoney(actor,"bank"))})
    end
end

-- The transfer itself, from the counter or from a phone. True, or nil and why. A timeout is neither: nobody may send again.
local function settle(actor,dest,name,amount,note,quiet)
    local receipt={name=name,amount=LM.currency(amount)}
    local memo=caption("transferReason",{from=actor.fullname,to=name})
    local sent,reason=ledger.transferMoney(actor,dest,"bank",amount,if note then memo.." ("..note..")" else memo)
    if not sent then return nil,reason end
    if not quiet then ui.notify(actor,caption("sent",receipt),"success") end
    local recipient=LM.players.getPlayerByCitizenId(dest)
    if recipient then
        ui.notify(recipient,caption("received",{name=actor.fullname,amount=receipt.amount}),"info")
    end
    return true
end
local function remit(actor,desk,request)
    local dest=LM.lib.trim(request.to):upper()
    if dest==actor.citizenid then return decline(actor,"same_person") end
    local profile,err=LM.players.getCharacter(dest)
    if not profile then return decline(actor,err) end
    local receipt={name=profile.fullname,amount=LM.currency(request.amount)}
    if not ui.confirm(actor,(desk and "" or "Phone / ")..caption("transfer"),caption("confirmTransfer",receipt)) then return end
    if not valid(actor,desk) then return end
    local sent,reason=settle(actor,dest,receipt.name,request.amount)
    if not sent then return decline(actor,reason) end
end

local cashOps={
    deposit={debit="cash",credit="bank",empty="noCash",success="deposited"},
    withdraw={debit="bank",credit="cash",empty="noBank",success="withdrawn"},
}
local function operate(actor,desk,isATM,action)
    if isATM and not cashOps[action] then return end
    if action=="history" then return statement(actor,not desk) end
    local op=cashOps[action]
    local fields,ceiling={}
    if op then
        ceiling=ledger.getMoney(actor,op.debit)
        if ceiling<1 then return ui.notify(actor,caption(op.empty),"error") end
        if isATM and Config.atmLimit>0 then ceiling=math.min(ceiling,Config.atmLimit) end
    elseif action=="transfer" then
        if Config.transferMax>0 then ceiling=Config.transferMax end
        fields[1]={name="to",type="text",required=true,min=1,max=20,label=caption("to")}
    else return end
    fields[#fields+1]={name="amount",type="number",required=true,min=1,max=ceiling,label=caption("amount")}
    local request=ui.input(actor,{fields=fields,title=(desk and "" or "Phone / ")..caption(action)})
    if not request or not valid(actor,desk) then return end
    if not LM.events.cooldown(actor.source,"operation",Config.pause) then
        return ui.notify(actor,caption("slowDown"),"warning")
    end
    local amount=LM.lib.int(request.amount,1,ceiling)
    if not amount then return decline(actor,"invalid_amount") end
    if not op then
        if type(request.to)~="string" then return decline(actor,"other") end
        return remit(actor,desk,{to=request.to,amount=amount})
    end
    local ok,err=ledger.moveMoney(actor,op.debit,op.credit,amount,caption(action.."Reason"))
    if not ok then return decline(actor,err) end
    ui.notify(actor,caption(op.success,{amount=LM.currency(amount)}),"success")
end

local function session(actor,desk,isATM)
    local choices={}
    for _,key in {"deposit","withdraw","transfer","history"} do
        if isATM and not cashOps[key] then continue end
        local help
        if isATM and Config.atmLimit>0 then
            help=caption("upTo",{amount=LM.currency(Config.atmLimit)})
        elseif key~="history" then help=caption(key.."Help") end
        table.insert(choices,{value=key,label=caption(key),description=help})
    end
    while atDesk(actor,desk,false) do
        local funds={}
        for _,account in {"bank","cash"} do funds[account]=LM.currency(ledger.getMoney(actor,account)) end
        local action=ui.menu(actor,{items=choices,subtitle=caption("balances",funds),title=desk.label})
        if not action or not valid(actor,desk) then break end
        operate(actor,desk,isATM,action)
    end
end
for _,kind in {"bank","atm"} do
    local id=kind
    local atm=id=="atm"
    LM.registry.registerPlaceType(id,{
        group="banks",colour="green",radius=if atm then 1.5 else 2,
        need=if atm then nil else true,icon=if atm then "blip_ambient_atm" else "blip_location_bank",
        label=function() return caption(id) end,prompt=function() return caption(id.."Prompt") end,
    },function(actor,desk) session(actor,desk,atm) end)
end

-- The game's own cash machines (Config.gameAtms). A player's game says where the machine is, and nothing here can
-- prove that one stands there. So: only near that point, only their own money, up to atmLimit.
-- The game's own cash machine hands out the game's own money, which is no money here: it goes off first. Both calls
-- end with this resource. The first also reaches players' games of build 196, but only in an empty world.
local function shut()
    for _,try in {
        function() return world.set_part("block_atms",true) end,
        function() return world_system.set("ATMs",false) end,
    } do
        local called,done=pcall(try) -- a server without them raises
        if called and done==true then return true end
    end
    return false
end
local off=(Config.gameAtms==true or Config.gameAtms=="auto") and shut()
if off or Config.gameAtms==true then
    if not off then print("the game's own cash machines can't be switched off from here: set block_atms = true in server.toml") end
    LM.network.limit("leonidamp_banking:machines",3,5000)
    LM.network.listen("leonidamp_banking:machines",function(source) LM.network.send(source,"leonidamp_banking:machines",true) end)
    local busy={}
    LM.network.limit("leonidamp_banking:machine",4,5000)
    local function machine(source,x,y,z)
        if busy[source] then return end
        for _,n in {x or false,y or false,z or false} do
            if type(n)~="number" or n~=n or math.abs(n)>1e5 then return end
        end
        if not (x and y and z) then return end
        local actor=LM.player(source)
        local entity=player(source)
        if not actor or not entity or entity.zone~=0 or actor:getMeta("isDead") or actor:getMeta("cuffed") or seated(source) then return end
        local desk={x=x,y=y,z=z,label=caption("atm"),data={},onFoot=true}
        if not LM.character.isNear(actor,desk,math.clamp(tonumber(Config.gameAtmReach) or 2.5,0,10)) then return end
        busy[source]=true
        LM.events.thread(function()
            local ok,err=pcall(session,actor,desk,true)
            busy[source]=nil
            if not ok then print("error: "..tostring(err)) end
        end)
    end
    LM.network.listen("leonidamp_banking:machine",machine)
    -- For leonidamp_spotlight, which knows a machine they look at. The same checks; nothing here can wait.
    provide("useMachine",machine)
    LM.lifecycle.listen("player_left",function(p) busy[p.id]=nil end)
end

LM.lifecycle.listen("leonidamp:phone:bank", function(source, citizen, action)
    local actor = LM.player(source)
    if not mobile(actor) or actor.citizenid ~= citizen then return end
    if action == "transfer" or (action == "history" and LM.events.cooldown(source,"mobileHistory",1)) then
        LM.events.thread(operate, actor, nil, false, action)
    end
end)

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_banking","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
local function told(err)
    local key=tostring(err)
    local words=language().reasons or {}
    return nil,key,words[key] or Config.text.en.reasons[key]
end
-- Who that is, before anything is sent. args {to = citizen id}
function asks.who(p,args)
    if type(args.to)~="string" then return told("not_found") end
    if args.to==p.citizenid then return told("same_person") end
    local profile,err=LM.players.getCharacter(args.to)
    if not profile then return told(err) end
    return {name=profile.fullname}
end
-- args {to, amount, note?}: from bank to bank.
function asks.transfer(p,args)
    local amount=LM.lib.int(args.amount,1,if Config.transferMax>0 then Config.transferMax else nil)
    if not amount then return told("invalid_amount") end
    local note=type(args.note)=="string" and #args.note<=240 and utf8.len(args.note) and LM.lib.trim((args.note:gsub("[%c()]"," "))) or ""
    local who,err,words=asks.who(p,args)
    if not who then return nil,err,words end
    if not mobile(p) then return nil,"no_phone" end
    if not LM.events.cooldown(p.source,"operation",Config.pause) then return nil,"slow",caption("slowDown") end
    local sent,reason=settle(p,args.to,who.name,amount,note~="" and note or nil,true)
    if not sent then return told(reason) end
    return {name=who.name,amount=amount}
end
-- What a line of the journal is, in any language it was written in: kind, who, note.
local function reading(text,name)
    for _,dict in Config.text do
        if text==dict.depositReason then return "deposit" elseif text==dict.withdrawReason then return "withdraw" end
        local a,b,c=(dict.transferReason or ""):match("^(.-){from}(.-){to}(.*)$")
        if a and text:sub(1,#a)==a then
            local rest=text:sub(#a+1)
            local body,note=rest:match("^(.-) %((.-)%)?$")
            body=body or rest
            -- The one of the two that isn't them.
            if body:sub(1,#name+#b)==name..b then return "sent",body:sub(#name+#b+1),note end
            local at=#body-#name-#b
            if at>0 and body:sub(at+1)==b..name then return "got",body:sub(1,at),note end
            local from,to=body:match("^(.-)"..b:gsub("%p","%%%0").."(.*)$")
            if from then return "transfer",from.." - "..to,note end
        end
    end
    return nil
end
local HISTORY=140 -- lines: what one message to a phone holds
function asks.history(p)
    local entries,err=ledger.getTransactions(p,"bank",HISTORY)
    if not entries then return told(err) end
    local labels,list=language().movements or {},{}
    for i,e in entries do
        local kind,who,note=reading(e.reason,p.fullname)
        list[i]={at=e.at,delta=e.delta,balance=e.balance,text=not kind and (labels[e.reason] or e.reason) or nil,kind=kind or (e.reason=="salary" and "salary" or nil),who=who,note=note}
    end
    return {list=list,more=#list==HISTORY}
end
provide("phoneAsk",function(source,citizenid,what,args,ticket)
 local p=LM.players.getPlayer(source)
 local fn=type(what)=="string" and asks[what]
 if not p or p.citizenid~=citizenid or not fn or type(args)~="table" or type(ticket)~="string" then return nil end
 LM.events.thread(function()
  local ok,value,why,words=pcall(fn,p,args)
  if not ok then print("error: phoneAsk "..what..": "..tostring(value)) value,why,words=nil,"other",nil end
  emit("leonidamp:phone:answer",ticket,{value=value,why=why,words=words})
 end)
 return true
end)
