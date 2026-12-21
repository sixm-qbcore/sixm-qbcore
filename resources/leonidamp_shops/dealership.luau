local text=Shop.say
local function garage(place)
    local requested=place.data.garage
    local best,minimum=nil,math.huge
    for _,node in LM.registry.getPlaces("garage") or {} do
        if requested and node.name==tostring(requested) then return node end
        if node.data.job then continue end
        local distance=LM.sdk.distance(place,node)
        if distance<minimum then best,minimum=node,distance end
    end
    if requested then print("Missing garage "..tostring(requested).." at "..place.name..", checking public garages") end
    return best
end
local function deliver(p,place,id)
    if not Config.dealership.handOver or not p.source then return false end
    local options={expectedOwner=p.citizenid}
    for _,spot in LM.registry.getPlaces("vehiclespawn") or {} do
        if spot.name==place.name then
            options.at=spot
            options.heading=tonumber(spot.data.heading) or spot.heading
        end
    end
    if not p.source or not Shop.valid(p,place) then return false end
    return LM.vehicles.takeOut(p,id,options)~=nil
end
local function purchase(p,place,car)
    local choices={}
    for _,key in Config.accounts do
        local funds=LM.economy.getMoney(p,key)
        table.insert(choices,{label=text(if key=="bank" then "payBank" else "payCash"),
            right=LM.currency(funds),disabled=funds<car.price,value=key})
    end
    local payment=LM.ui.menu(p,{items=choices,title=car.label,subtitle=LM.currency(car.price)})
    if not payment or not Shop.valid(p,place) then return end
    local home=garage(place)
    if not home then return LM.ui.notify(p,text("noGarage"),"error") end
    if not Shop.checkout(p,place) then return end
    local vehicle,why=LM.garage.buyVehicle(p,car.model,car.price,payment,{garage=home.name,label=car.label})
    if not vehicle then return Shop.failed(p,why) end
    local status=if deliver(p,place,vehicle.id) then "boughtHere" else "boughtVehicle"
    local location=home.name
    if home.label~="" and home.label~=home.name then location=home.label.." ("..home.name..")" end
    LM.ui.notify(p,text(status,{label=car.label,garage=location}),"success",8000)
    local company=Config.dealership.society
    local cut=math.floor(car.price*Config.dealership.share/100)
    if cut<=0 then return end
    local ok,err=LM.society.add(company,cut,text("shareReason",{label=car.label}))
    if not ok then print("dealership: "..cut.." not paid to "..company..": "..tostring(err)) end
end
local ids={}
for _,category in Config.vehicles do table.insert(ids,category.id) end
local function showroom(p,place)
    local function browse(index)
        local category=Config.vehicles[index]
        Shop.browse(p,place,Shop.name("categories",category.id),function()
            local options={}
            for i,v in category.vehicles do options[i]={value=i,label=v.label,right=LM.currency(v.price)} end
            return options
        end,function(i) purchase(p,place,category.vehicles[i]) end)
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
