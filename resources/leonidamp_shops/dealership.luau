local text=Shop.say
local function garage(place)
    local requested=place.data.garage
    local best,minimum=nil,math.huge
    for _,node in LM.registry.getPlaces("garage") or {} do
        if requested and node.name==tostring(requested) then return node end
        if node.data.job or node.data.requires then continue end
        local distance=LM.sdk.distance(place,node)
        if distance<minimum then best,minimum=node,distance end
    end
    if requested then print("Missing garage "..tostring(requested).." at "..place.name..", checking public garages") end
    return best
end
-- The spots put down for this dealership: its own name, then name-2, name-3...
local function bays(place)
    local list={}
    local prefix=place.name.."-"
    for _,spot in LM.registry.getPlaces("vehiclespawn") or {} do
        local n=if spot.name==place.name then 1
            elseif spot.name:sub(1,#prefix)==prefix then tonumber(spot.name:sub(#prefix+1):match("^%d+$")) else nil
        if n then table.insert(list,{n=n,spot=spot}) end
    end
    table.sort(list,function(a,b)return a.n<b.n end)
    return list
end
-- Nobody and no vehicle within `spotRoom` of it. `own`: objects of the buyer that the core puts away first.
local function clear(p,at,own)
    local margin=math.clamp(tonumber(Config.dealership.spotRoom) or 3.5,0,150)
    local entity=player(p.source)
    local zone=entity and entity.zone
    if type(objects)=="function" then
        for _,o in objects() do
            if o.kind=="vehicle" and not own[o.id] and o.pos and o.zone==zone and LM.sdk.distance(o.pos,at)<margin then return false end
        end
    end
    if type(players)=="function" then
        for _,peer in players() do
            if peer.pos and peer.zone==zone and LM.sdk.distance(peer.pos,at)<margin then return false end
        end
    end
    return true
end
-- Waits. Their own vehicles that are out with nobody in them.
local function parked(p)
    local own,seated={},{}
    for _,peer in players() do
        if type(peer.car)=="table" then seated[peer.car.object]=true end
    end
    for _,v in LM.garage.getVehicles(p) or {} do
        if v.state=="out" and v.object and not seated[v.object] then own[v.object]=true end
    end
    return own
end
-- Where the new vehicle is: kept in the buyer's phone (leonidamp_phone).
local function paper(p,label,line)
    pcall(call,"leonidamp_phone","notify",p.citizenid,{app="cars",title=label,text=line,quiet=true})
end
local held={} -- spots a vehicle is on its way to, by name
-- Waits. Only on a spot put down for it: in front of the buyer is indoors at many dealerships. No free one: the garage.
local function deliver(p,place,id)
    if not Config.dealership.handOver or not p.source then return false end
    local list=bays(place)
    local own={}
    local function free()
        for _,bay in list do
            if not held[bay.spot.name] and clear(p,bay.spot,own) then return bay.spot end
        end
    end
    local spot=free()
    if not spot and #list>0 then
        own=parked(p)
        spot=if p.source then free() else nil
    end
    if not spot or not Shop.valid(p,place) then return false end
    held[spot.name]=true
    local called,vehicle=pcall(LM.vehicles.takeOut,p,id,{expectedOwner=p.citizenid,at=spot,
        heading=tonumber(spot.data.heading) or spot.heading})
    held[spot.name]=nil
    if not called then error(vehicle,0) end
    return vehicle~=nil
end
-- The words for a right from Discord they lack to buy it, or nil. `name`: as somebody else reads them.
local function barred(p,category,car,name)
    return LM.discord.missing(p,category.requires,name) or LM.discord.missing(p,car.requires,name)
end
local function payments(p,price)
    local choices={}
    for _,key in Config.accounts do
        local funds=LM.economy.getMoney(p,key)
        table.insert(choices,{label=text(if key=="bank" then "payBank" else "payCash"),
            right=LM.currency(funds),disabled=funds<price,value=key})
    end
    return choices
end
-- Waits. What the company gets of a sale.
local function credit(cut,label)
    if cut<=0 then return end
    local company=Config.dealership.society
    local ok,err=LM.society.add(company,cut,text("shareReason",{label=label}))
    if not ok then print("dealership: "..cut.." not paid to "..company..": "..tostring(err)) end
end
local function part(price) return math.floor(price*Config.dealership.share/100) end

-- A dealer on duty sells to the person beside them. The price is one of the dealer's rows, worked out here from the
-- list, and it is the buyer who chooses to pay it.
local offers=Config.dealership.sale
local function dealer(p)
    local job=p.job
    return type(offers)=="table" and job~=nil and job.name==Config.dealership.society and job.onDuty==true
        and job.grade.level>=(tonumber(offers.grade) or 0)
end
local function customer(p)
    local here,best,least=LM.character.position(p),nil,math.huge
    for _,other in LM.players.nearbyPlayers(p.source,tonumber(offers.reach) or 4) do
        local at=LM.character.position(other)
        local away=here and at and LM.sdk.distance(here,at) or math.huge
        if away<least and not other.metadata.isDead and not other.metadata.cuffed then best,least=other,away end
    end
    return best
end
local function beside(p,buyer)
    return p.source and buyer.source and LM.players.getPlayer(buyer.source)==buyer
        and table.find(LM.players.nearbyPlayers(p.source,tonumber(offers.reach) or 4),buyer)~=nil
end
-- An offer waits until the buyer opens it, at the counter or with the command: nothing ever comes up over a menu they
-- have open, where the next key would answer it.
local waiting={} -- citizen id of the buyer -> {dealer, buyer, place, car, price}
local declined={} -- dealer>buyer -> until when that dealer may not ask them again
local function tell(who,key,kind,fields)
    if who.source then LM.ui.notify(who,text(key,fields),kind or "warning") end
end
local function withdraw(offer)
    if waiting[offer.buyer.citizenid]~=offer then return false end
    waiting[offer.buyer.citizenid]=nil
    return true
end
local function refuse(offer)
    declined[offer.dealer.citizenid..">"..offer.buyer.citizenid]=now()+(tonumber(offers.pause) or 60)
    tell(offer.dealer,"offerRefused","warning",{name=offer.buyer.fullname})
end
local function sell(p,place,car,category)
    local buyer=customer(p)
    if not buyer then return tell(p,"nobodyBeside") end
    local why=LM.discord.missing(buyer,place.data.requires,buyer.fullname) or barred(buyer,category,car,buyer.fullname)
    if why then return LM.ui.notify(p,why,"error") end
    local rows={}
    for _,percent in offers.margins or {0} do
        local price=car.price+math.floor(car.price*math.max(0,tonumber(percent) or 0)/100)
        table.insert(rows,{value=price,label=if price==car.price then text("listPrice") else text("listPlus",{percent=percent}),
            right=LM.currency(price)})
    end
    local price=LM.ui.menu(p,{items=rows,title=car.label,subtitle=text("offerTo",{name=buyer.fullname})})
    if not price or not Shop.valid(p,place) then return end
    if not dealer(p) or not beside(p,buyer) then return tell(p,"offerOff") end
    if (declined[p.citizenid..">"..buyer.citizenid] or 0)>now() then return tell(p,"offerWait","warning",{name=buyer.fullname}) end
    if waiting[buyer.citizenid] then return tell(p,"offerPending","warning",{name=buyer.fullname}) end
    for _,other in waiting do
        if other.dealer.citizenid==p.citizenid then return tell(p,"offerPending","warning",{name=other.buyer.fullname}) end
    end
    local offer={dealer=p,buyer=buyer,place=place,car=car,category=category,price=price}
    waiting[buyer.citizenid]=offer
    LM.lifecycle.after(1000*math.max(5,tonumber(offers.wait) or 60),function()
        if offer.paying or not withdraw(offer) then return end
        tell(buyer,"offerOff")
        refuse(offer)
    end)
    tell(p,"offered","info",{name=buyer.fullname})
    LM.ui.notify(buyer,text("offerArrived",{name=p.fullname,label=car.label,price=LM.currency(price),command=offers.command or "offer"}),"info",12000)
end
-- Waits. What the buyer sees of it. The first row, where a hurried key lands, is a no.
local function consider(offer)
    local buyer,p,place,car,price=offer.buyer,offer.dealer,offer.place,offer.car,offer.price
    local rows=payments(buyer,price)
    table.insert(rows,1,{label=text("offerNo"),icon="cross",value="no"})
    local payment=LM.ui.menu(buyer,{items=rows,title=car.label.." - "..LM.currency(price),subtitle=text("offerFrom",{name=p.fullname})})
    if payment=="no" then
        if withdraw(offer) then refuse(offer) end
        return
    end
    -- Closed: it still waits for them.
    if not payment or not LM.ui.confirm(buyer,car.label,text("offerSure",{label=car.label,price=LM.currency(price)})) then return end
    if waiting[buyer.citizenid]~=offer then return tell(buyer,"offerOff") end
    if offer.paying then return end
    offer.paying=true
    local ok,err=pcall(function()
        -- It was open for a while: both still here, and the dealer still one.
        if not Shop.valid(p,place,true) or not dealer(p) or not beside(p,buyer) or not Shop.valid(buyer,place,true) then
            tell(buyer,"offerOff")
            return tell(p,"offerOff")
        end
        local home=garage(place)
        if not home then return tell(buyer,"noGarage","error") end
        if not Shop.checkout(buyer,place) then return end
        local why=barred(buyer,offer.category,car)
        if why then
            tell(p,"offerRefused","warning",{name=buyer.fullname})
            return LM.ui.notify(buyer,why,"error")
        end
        local vehicle,why=LM.garage.buyVehicle(buyer,car.model,price,payment,{garage=home.name,label=car.label})
        if not vehicle then
            tell(p,"offerRefused","warning",{name=buyer.fullname})
            return Shop.failed(buyer,why)
        end
        local status=if deliver(buyer,place,vehicle.id) then "boughtHere" else "boughtVehicle"
        LM.ui.notify(buyer,text(status,{label=car.label,garage=if home.label~="" then home.label else home.name}),"success",8000)
        paper(buyer,car.label,text(status,{label=car.label,garage=if home.label~="" then home.label else home.name}))
        tell(p,"offerPaid","success",{name=buyer.fullname,label=car.label,price=LM.currency(price)})
        credit(part(car.price)+price-car.price,car.label)
    end)
    withdraw(offer)
    if not ok then error(err,0) end
end
if type(offers)=="table" then
    LM.events.registerCommand(offers.command or "offer",{playersOnly=true,help=function() return text("helpOffer") end},function(ctx)
        local offer=waiting[ctx.player.citizenid]
        if not offer or offer.buyer~=ctx.player then return tell(ctx.player,"offerNone") end
        if Shop.valid(ctx.player,offer.place) then consider(offer) end
    end)
end
LM.lifecycle.every(1000,function()
    for id,offer in table.clone(waiting) do
        if not offer.paying and (not offer.buyer.source or not offer.dealer.source) then
            withdraw(offer)
            tell(offer.buyer,"offerOff")
            tell(offer.dealer,"offerOff")
        end
    end
    for pair,till in declined do if now()>=till then declined[pair]=nil end end
end)
local function purchase(p,place,car,category)
    local choices=payments(p,car.price)
    if dealer(p) then table.insert(choices,{label=text("sellBeside"),value="sell"}) end
    local payment=LM.ui.menu(p,{items=choices,title=car.label,subtitle=LM.currency(car.price)})
    if not payment or not Shop.valid(p,place) then return end
    if payment=="sell" then
        if dealer(p) then return sell(p,place,car,category) end
        return
    end
    local home=garage(place)
    if not home then return LM.ui.notify(p,text("noGarage"),"error") end
    if not Shop.checkout(p,place) then return end
    local why=barred(p,category,car)
    if why then return LM.ui.notify(p,why,"error") end
    local vehicle,why=LM.garage.buyVehicle(p,car.model,car.price,payment,{garage=home.name,label=car.label})
    if not vehicle then return Shop.failed(p,why) end
    local status=if deliver(p,place,vehicle.id) then "boughtHere" else "boughtVehicle"
    local location=home.name
    if home.label~="" and home.label~=home.name then location=home.label.." ("..home.name..")" end
    LM.ui.notify(p,text(status,{label=car.label,garage=location}),"success",8000)
    paper(p,car.label,text(status,{label=car.label,garage=location}))
    credit(part(car.price),car.label)
end
local ids={}
for _,category in Config.vehicles do table.insert(ids,category.id) end
local function showroom(p,place)
    local offer=waiting[p.citizenid]
    if offer and offer.buyer==p and offer.place.id==place.id then return consider(offer) end
    local function browse(index)
        local category=Config.vehicles[index]
        Shop.browse(p,place,Shop.name("categories",category.id),function()
            local options={}
            for i,v in category.vehicles do
                -- A dealer may still offer it to somebody who has the right.
                local why=barred(p,category,v)
                options[i]={value=i,label=v.label,right=LM.currency(v.price),description=why,disabled=why~=nil and not dealer(p) or nil}
            end
            return options
        end,function(i) purchase(p,place,category.vehicles[i],category) end)
    end
    local requested=place.data.category
    if requested then
        local index=table.find(ids,requested)
        if index then return browse(index) end
        print("Unknown vehicle category "..tostring(requested).." at "..place.name)
    end
    Shop.browse(p,place,place.label,function()
        local rows={}
        for i,c in Config.vehicles do
            rows[i]={value=i,label=Shop.name("categories",c.id),right=tostring(#c.vehicles)}
        end
        return rows
    end,browse)
end
LM.registry.registerPlaceType("dealership",{
    label=function()return text("dealership")end,prompt=function()return text("dealershipPrompt")end,
    group="garages",radius=3,need=true,public=true,jobs={Config.dealership.society},
    icon="blip_tips_car",ped="s_m_x_aa_shopkeepercarsales_00",
    fields={category="to sell only one: "..table.concat(ids,", "),
        garage="the garage its vehicles are stored in, else the nearest: <garage>"}
},showroom)
