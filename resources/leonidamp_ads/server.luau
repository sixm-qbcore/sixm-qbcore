local HIDDEN = {
	{ 0x00, 0x1F }, { 0x7F, 0x9F }, { 0xAD, 0xAD }, { 0x034F, 0x034F }, { 0x061C, 0x061C }, { 0x115F, 0x1160 },
	{ 0x17B4, 0x17B5 }, { 0x180B, 0x180F }, { 0x200B, 0x200F }, { 0x2028, 0x202E }, { 0x2060, 0x206F },
	{ 0x2800, 0x2800 }, { 0x3164, 0x3164 }, { 0xFE00, 0xFE0F }, { 0xFEFF, 0xFEFF }, { 0xFFA0, 0xFFA0 },
	{ 0xFFF0, 0xFFFB }, { 0xE0000, 0xE0FFF },
}
local SPACES = { { 0x09, 0x0D }, { 0x85, 0x85 }, { 0xA0, 0xA0 }, { 0x1680, 0x1680 }, { 0x2000, 0x200A }, { 0x2028, 0x2029 }, { 0x202F, 0x202F }, { 0x205F, 0x205F }, { 0x3000, 0x3000 } }
local MARKS = { { 0x0300, 0x036F }, { 0x1AB0, 0x1AFF }, { 0x1DC0, 0x1DFF }, { 0x20D0, 0x20FF }, { 0xFE20, 0xFE2F } }
-- Square brackets are how a tag looks in plain text: "[Admin]".
local BRACKETS = { [0x5B] = "(", [0x5D] = ")", [0xFF3B] = "(", [0xFF3D] = ")", [0x3010] = "(", [0x3011] = ")" }


local word=LM.messages(function() return Config.text[LM.locale(Config.locale)] end,Config.text.en)
local function notice(p,key,style,values,ms)
    LM.ui.notify(p,word(key,values),style,ms)
end
local function canWrite(p)
    if not p.metadata.isDead and not p.metadata.cuffed then return true end
    notice(p,"unable","error")
    return false
end
local function contains(ranges,n)
    for _,pair in ranges do
        if n<pair[1] then return false end
        if n<=pair[2] then return true end
    end
    return false
end
local function normalize(p,raw)
    local function reject() notice(p,"tooLong","error",{max=Config.length}) end
    if #raw>4*Config.length or not utf8.len(raw) then reject() return nil end
    local buffer,consecutive={},0
    for _,cp in utf8.codes(raw) do
        consecutive=if contains(MARKS,cp) then consecutive+1 else 0
        if contains(SPACES,cp) then cp=32 end
        if consecutive>2 or contains(HIDDEN,cp) then continue end
        if cp~=32 or buffer[#buffer]~=" " then table.insert(buffer,BRACKETS[cp] or utf8.char(cp)) end
    end
    local result=LM.lib.trim(table.concat(buffer))
    if #result==0 then notice(p,"empty","error") return nil end
    if utf8.len(result)>Config.length then reject() return nil end
    return result
end

-- Reserve a publication slot while the account service settles payment.
local slots,available={},0
local function request(p,key)
    local t=now()
    local start=t-60*Config.minutes
    local count,oldest=0,t
    for i=#slots,1,-1 do
        local slot=slots[i]
        if slot.time<=start then table.remove(slots,i)
        elseif slot.key==key then count+=1 oldest=math.min(oldest,slot.time) end
    end
    if count>=Config.most then
        notice(p,"tooMany","warning",{count=Config.most,minutes=Config.minutes,left=math.ceil((oldest-start)/60)})
        return nil
    end
    if available>t then notice(p,"gap","warning",{seconds=math.ceil(available-t)}) return nil end
    local ticket={key=key,time=t,previous=available}
    table.insert(slots,ticket)
    available=t+Config.gap
    return ticket
end
local function cancel(ticket)
    local position=table.find(slots,ticket)
    if not position then return end
    if position==#slots then available=ticket.previous end
    table.remove(slots,position)
end
local function pay(p,company,amount)
    local memo=word("reason")
    if company then
        local ok,why=LM.society.remove(company,amount,memo)
        if not ok then return nil,why end
        return function() LM.society.add(company,amount,memo) end
    end
    for _,account in Config.accounts do
        local ok,why=LM.economy.removeMoney(p,account,amount,memo)
        if ok then return function() p:addMoney(account,amount,memo) end end
        if why~="not_enough_money" then return nil,why end
    end
    return nil,"not_enough_money"
end

local feed,serial={},0
local function post(p,raw,companyRule)
    local user=player(p.source)
    if not user or not canWrite(p) then return end
    local message=normalize(p,raw)
    if not message then return end
    local company=companyRule and p.job.name
    local author=if company then p.job.label else p.fullname
    local cost=if company then companyRule.price or 0 else Config.price
    local ticket=request(p,if company then "job:"..company else "player:"..user.key)
    if not ticket then return end
    local fields={company=author,price=LM.currency(cost)}
    if cost>0 then
        local refund,errorCode=pay(p,company,cost)
        if not refund then
            cancel(ticket)
            local reason=if company then "companyPoor" else "noMoney"
            return notice(p,if errorCode=="not_enough_money" then reason else "failed","error",fields)
        end
        if not p.source or LM.player(p.source)~=p then cancel(ticket) refund() return end
    end
    serial+=1
    local ad={id=serial,owner=p.citizenid,author=author,body=message,time=now()}
    table.insert(feed,1,ad)
    feed[math.clamp(Config.keep,0,60)+1]=nil
    LM.network.send(-1,"chat:add",{
        text=message,kind="system",tag={text=word("tag"),color=Config.color},
        author=word("author",{name=author,source=p.source}),color=companyRule and companyRule.color
    })
    if Config.log then
        local suffix=if author~=p.fullname then " for "..author else ""
        print("[ad "..serial.."] #"..p.source.." "..p.fullname..suffix..": "..message)
    end
    local key=if company then "sentCompany" else "sent"
    notice(p,if cost>0 then key.."Paid" else key,"success",fields)
end
local function advertise(ctx,args)
    local job=ctx.player.job
    local rule=Config.companies[job.name]
    local problem
    if not rule then problem="noCompany"
    elseif job.grade.level<rule.grade then problem="lowGrade"
    elseif Config.onDuty and not job.onDuty then problem="offDuty" end
    if problem then return notice(ctx.player,problem,"error",{company=job.label}) end
    post(ctx.player,args.text,rule)
end
local function editable(p,ad)
    return ad.owner==p.citizenid or LM.roles.can(p,Config.permission)
        or (Config.group~=nil and LM.roles.isAtLeast(p,Config.group))
end
local function remove(p,ad)
    if not editable(p,ad) then return notice(p,"notAllowed","error") end
    local index=table.find(feed,ad)
    if not index then return notice(p,"already","warning") end
    table.remove(feed,index)
    notice(p,"removed","success",{name=ad.author})
    local owner=LM.players.getPlayerByCitizenId(ad.owner)
    if owner and ad.owner~=p.citizenid then notice(owner,"youRemoved","warning",nil,8000) end
    if Config.log then print("[ad "..ad.id.."] taken down by "..p.fullname.." ("..p.name..")") end
end
local function age(ad)
    local minutes=math.floor((now()-ad.time)/60)
    if minutes==0 then return word("justNow") end
    if minutes<60 then return word("minutesAgo",{count=minutes}) end
    return word("hoursAgo",{count=math.floor(minutes/60)})
end
local function contact(ad)
    local owner=LM.players.getPlayerByCitizenId(ad.owner)
    return owner and owner.source
end
local function browse(ctx)
    local p=ctx.player
    if not LM.events.cooldown(p.source,"ads",0.5) then return end
    if #feed==0 then return notice(p,"none") end
    while p.source and LM.player(p.source)==p do
        local rows={}
        for _,ad in feed do
            local id=contact(ad)
            local label=if id then word("author",{name=ad.author,source=id}) else ad.author
            table.insert(rows,{label=label,description=ad.body,right=age(ad),icon="paper",value=ad})
        end
        local ad=LM.ui.menu(p,{title=word("title"),items=rows})
        if not ad or not p.source or LM.player(p.source)~=p then return end
        local id=contact(ad)
        local info={
            {icon="paper",label=ad.author,description=ad.body,right=age(ad),disabled=true},
            {icon="send",label=if id then word("reach",{source=id}) else word("away"),disabled=true}
        }
        if editable(p,ad) then info[3]={label=word("remove"),icon="trash",value="remove"} end
        local result=LM.ui.menu(p,{title=ad.author,subtitle=word("title"),items=info})
        if result=="remove" and p.source and LM.player(p.source)==p then remove(p,ad) end
        if result~=nil then return end
    end
end

local fields={{name="text",type="text",max=4*Config.length}}
LM.events.registerCommand("ad",{playersOnly=true,args=fields,help=function()
    return word(if Config.price>0 then "helpAd" else "helpAdFree",{price=LM.currency(Config.price)})
end},function(ctx,args) post(ctx.player,args.text) end)
LM.events.registerCommand(if Config.legacyAnnounce then "announce" else "companyad",{
    playersOnly=true,args=fields,help=function()return word("helpAnnounce")end
},advertise)
LM.events.registerCommand("ads",{playersOnly=true,help=function()return word("helpAds")end},browse)
if type(provide)=="function" then provide("phonePrice",function() return Config.price end) end
-- leonidamp_phone knows every phone there is. Without it, the plain one counts.
local function holdsPhone(p)
    if LM.inventory.hasItem(p,"phone") then return true end
    local ok,any=pcall(call,"leonidamp_phone","hasPhone",p.source)
    return ok and any==true
end
LM.lifecycle.listen("leonidamp:phone:post",function(id,citizen)
    local p=LM.player(id)
    local function valid()
        return p and p.citizenid==citizen and LM.player(id)==p and holdsPhone(p) and canWrite(p)
    end
    if not valid() then return end
    LM.events.thread(function()
        local field={label="Ad text",required=true,name="text",min=1,max=Config.length}
        local input=LM.ui.input(p,{title="Phone / New ad",fields={field}})
        if not input or not valid() then return end
        local confirmed=LM.ui.confirm(p,"Phone / Publish for "..LM.currency(Config.price),input.text)
        if confirmed and valid() then post(p,input.text) end
    end)
end)
