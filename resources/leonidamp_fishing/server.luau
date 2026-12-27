local function locale() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say=LM.messages(locale,Config.text.en)
local function notice(p,key,style,fields) LM.ui.notify(p,say(key,fields),style) end
local function display(key)
    local definition=LM.sdk.shared.items[key]
    return definition and definition.label or key
end
local distribution,prices={},{}
local weight=0
for _,species in Config.catches do
    weight+=species.chance
    table.insert(distribution,{ceiling=weight,species=species})
    local key=species.name
    if key and species.price then prices[key]=species.price end
    if species.weight then
        local function field(slot,default)
            return function()
                local row=(locale().items or {})[key] or Config.text.en.items[key]
                return if row then row[slot] else default
            end
        end
        LM.registry.registerItem(key,{weight=species.weight,label=field(1,key),description=field(2,"")})
    end
end
local function draw()
    local roll=math.random()*weight
    for _,range in distribution do
        if roll<range.ceiling then return range.species.name end
    end
    return Config.catches[#Config.catches].name
end

local function nearby(p,spot)
    local entity=p.source and player(p.source)
    if not entity or entity.zone~=0 then return false end
    local area=tonumber(spot.data.radius) or 0
    return LM.character.isNear(p,spot,math.max(area+3,Config.reach))
end
local function mobile(p)
    local state=p.source and player(p.source)
    return state and type(state.car)~="table" and not (p.metadata.cuffed or p.metadata.isDead)
end
local function space(p)
    local lightest,grams=nil,math.huge
    for _,species in Config.catches do
        local item=species.name and LM.sdk.shared.items[species.name]
        if item and item.weight<grams then lightest,grams=species.name,item.weight end
    end
    return not lightest or LM.inventory.canCarry(p,lightest,1)==true
end

local attempts,casts={},{}
LM.lifecycle.every(600000,function()
    local cutoff=now()
    for id,window in attempts do
        if window.ends<=cutoff then attempts[id]=nil end
    end
end)
local function waitForCatch(p,spot,session)
    LM.events.thread(function()
        while session.pending do
            LM.events.wait(500)
            if not session.pending then return end
            if not nearby(p,spot) or not mobile(p) then
                session.interrupted=true
                LM.ui.progress(p,{ms=100,label=say("stopped")})
                return
            end
        end
    end)
    local delay=math.random(1000*Config.minSeconds,1000*math.max(Config.maxSeconds,Config.minSeconds))
    local done=LM.ui.progress(p,{ms=delay,label=say("fishing")})
    session.pending=false
    if not nearby(p,spot) then notice(p,"walkedAway","warning")
    elseif session.interrupted then notice(p,"unable","warning")
    elseif not done then notice(p,"stopped")
    else return mobile(p) end
    return false
end
local function cast(p,spot,session)
    if not mobile(p) then return notice(p,"unable","error") end
    if not LM.inventory.hasItem(p,Config.rod) then return notice(p,"needRod","error") end
    local window=attempts[p.citizenid]
    if Config.perHour>0 and window and window.ends>now() and window.used>=Config.perHour then
        return notice(p,"enough","warning",{minutes=math.ceil((window.ends-now())/60)})
    end
    if not LM.events.cooldown(p.source,"fish",Config.pause) then return notice(p,"slowDown","warning") end
    if not space(p) then return notice(p,"pocketsFull","error") end
    if not waitForCatch(p,spot,session) then return end
    if not LM.inventory.hasItem(p,Config.rod) then return notice(p,"needRod","error") end
    if not LM.discord.at(p,spot) then return end
    if not window or window.ends<=now() then
        window={used=0,ends=now()+3600}
        attempts[p.citizenid]=window
    end
    window.used+=1
    LM.events.cooldown(p.source,"fish",Config.pause)
    local fish=draw()
    if not fish then return notice(p,"gotAway") end
    local added,reason=LM.inventory.addItem(p,fish,1)
    if added then notice(p,"caught","success",{item=display(fish)})
    elseif reason=="too_heavy" or reason=="no_room" then notice(p,"letGo","warning",{item=display(fish)})
    else
        print(fish..": "..tostring(reason))
        notice(p,"failed","error")
    end
end
local function start(p,spot)
    local id=p.citizenid
    if casts[id] then return notice(p,"busy","warning") end
    local session={pending=true}
    casts[id]=session
    local ok,problem=pcall(cast,p,spot,session)
    session.pending=false
    casts[id]=nil
    if not ok then error(problem,0) end
end

-- Reserve market volume before any inventory operation yields.
local demand={}
local function volume(key)
    local sale=demand[key]
    if not sale then return 0 end
    return math.max(0,sale.units-(now()-sale.time)/60*Config.market.back)
end
local function reserve(batch,scale)
    for _,line in batch do
        demand[line.key]={units=math.max(0,volume(line.key)+scale*line.qty),time=now()}
    end
end
local function quote(key,qty)
    local offset=volume(key)
    local gross=0
    for n=1,qty do
        local factor=100-Config.market.drop*(offset+(n-1))
        gross+=prices[key]*math.max(factor,Config.market.lowest)/100
    end
    return math.floor(gross+0.001)
end
local function basket(p,selection)
    local lines,total={},0
    for _,species in Config.catches do
        local key=species.name
        if not prices[key] or (selection and selection~="*" and selection~=key) then continue end
        local qty=math.min(1000,LM.inventory.itemCount(p,key) or 0)
        if qty<1 then continue end
        local amount=quote(key,qty)
        total+=amount
        table.insert(lines,{key=key,qty=qty,amount=amount})
    end
    return lines,total
end
local function commission(p,value)
    local rule=Config.company
    if not rule or p.job.name~=rule.job or not p.job.onDuty then return end
    local job=LM.sdk.shared.jobs[rule.job]
    local fee=math.floor(value*(rule.percent or 0)/100)
    if not job or not job.society or fee<=0 then return end
    local ok,err=LM.society.add(rule.job,fee,say("companyReason"))
    if not ok then print(rule.job..": "..fee.." not given to the company: "..tostring(err)) end
end
local function settle(p,lines,total)
    reserve(lines,1)
    local removed=0
    local function undo(code)
        reserve(lines,-1)
        -- Use the original character handle for compensation after a disconnect.
        for i=1,removed do p:addItem(lines[i].key,lines[i].qty) end
        local reasons={not_enough_items="gone",account_full="accountFull"}
        notice(p,reasons[code] or "failed","error")
    end
    for _,line in lines do
        local ok,reason=p:removeItem(line.key,line.qty)
        if not ok then return undo(reason) end
        removed+=1
    end
    local paid,reason=p:addMoney("cash",total,say("reason"))
    if paid then
        notice(p,"sold","success",{price=LM.currency(total)})
        commission(p,total)
    elseif reason=="timeout" then
        -- The ledger may already have committed the credit.
        notice(p,"failed","error")
    else undo(reason) end
end
local function market(p,spot)
    while nearby(p,spot) do
        local lines,total=basket(p)
        if total==0 then return notice(p,"nothing","warning") end
        local rows={{value="*",label=say("sellAll"),worth=total,right=LM.currency(total),icon="cash"}}
        for _,entry in lines do
            table.insert(rows,{value=entry.key,icon="fish",worth=entry.amount,right=LM.currency(entry.amount),
                label=entry.qty.." x "..display(entry.key),
                description=say("each",{price=LM.currency(quote(entry.key,1))})})
        end
        local chosen,row=LM.ui.menu(p,{title=spot.label,items=rows})
        if not chosen then return end
        if not nearby(p,spot) then return notice(p,"walkedAway","warning") end
        if p.metadata.cuffed or p.metadata.isDead then return notice(p,"unable","error") end
        if not LM.discord.at(p,spot) then return end
        local sale,value=basket(p,chosen)
        if not LM.events.cooldown(p.source,"sell",1) then notice(p,"slowDown","warning")
        elseif value<row.worth then notice(p,"lower","warning")
        elseif value>0 then
            settle(p,sale,value)
            if #basket(p)==0 then return end
        end
    end
end
local function place(key,label,icon,radius,handler,need)
    LM.registry.registerPlaceType(key,{
        group="fishing",radius=radius,icon=icon,need=need,
        label=function() return say(label) end,
        prompt=function() return say(label.."Prompt") end
    },handler)
end
place("fishing","spot","blip_activity_fishing",4,start)
place("fish_market","market","blip_store_food",2,market,true)

-- For other resources (the phone shows it): what each fish brings now. Only read: nothing here changes a price.
-- call("leonidamp_fishing","prices") -> {drop,lowest,back,list={{name,label,price,usual,share,wait}}}
-- share: percent of the usual price. wait: minutes until it is back there, when nobody sells; nil: it is, or never comes back.
provide("prices",function()
    local rule,list,seen=Config.market,{},{}
    for _,species in Config.catches do
        local key=species.name
        if not key or not prices[key] or seen[key] then continue end
        seen[key]=true
        local sold=volume(key)
        table.insert(list,{name=key,label=display(key),price=quote(key,1),usual=math.floor(prices[key]+0.001),
            share=math.floor(math.max(100-rule.drop*sold,rule.lowest)),
            wait=if sold>0 and rule.back>0 then math.ceil(sold/rule.back) else nil})
    end
    return {drop=rule.drop,lowest=rule.lowest,back=rule.back,list=list}
end)
