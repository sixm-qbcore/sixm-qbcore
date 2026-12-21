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
local function atDesk(actor,desk,explain)
    local radius=math.max(Config.reach,3+(tonumber(desk.data.radius) or 0))
    if LM.character.isNear(actor,desk,radius) then return true end
    if explain then ui.notify(actor,caption("walkedAway"),"warning") end
    return false
end

local function mobile(actor)
    return actor and actor.source and LM.player(actor.source)==actor and actor:hasItem("phone")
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

local function remit(actor,desk,request)
    local dest=LM.lib.trim(request.to):upper()
    if dest==actor.citizenid then return decline(actor,"same_person") end
    local profile,err=LM.players.getCharacter(dest)
    if not profile then return decline(actor,err) end
    local receipt={name=profile.fullname,amount=LM.currency(request.amount)}
    if not ui.confirm(actor,(desk and "" or "Phone / ")..caption("transfer"),caption("confirmTransfer",receipt)) then return end
    if not valid(actor,desk) then return end
    local memo=caption("transferReason",{from=actor.fullname,to=receipt.name})
    local sent,reason=ledger.transferMoney(actor,dest,"bank",request.amount,memo)
    if not sent then return decline(actor,reason) end
    ui.notify(actor,caption("sent",receipt),"success")
    local recipient=LM.players.getPlayerByCitizenId(dest)
    if recipient then
        ui.notify(recipient,caption("received",{name=actor.fullname,amount=receipt.amount}),"info")
    end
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

LM.lifecycle.listen("leonidamp:phone:bank", function(source, citizen, action)
    local actor = LM.player(source)
    if not mobile(actor) or actor.citizenid ~= citizen then return end
    if action == "transfer" or (action == "history" and LM.events.cooldown(source,"mobileHistory",1)) then
        LM.events.thread(operate, actor, nil, false, action)
    end
end)
