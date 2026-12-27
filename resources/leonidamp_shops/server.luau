local function locale() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local text=LM.messages(locale,Config.text.en)
local function name(group,key)
    local entries=locale()[group] or {}
    return entries[key] or Config.text.en[group][key] or key
end
local function failed(p,code)
    local reasons=locale().reasons or Config.text.en.reasons
    local key=tostring(code)
    local detail=reasons[key] or Config.text.en.reasons[key]
    if not detail then print("refused: "..key) end
    LM.ui.notify(p,detail or reasons.other or Config.text.en.reasons.other,"error")
end
local function valid(p,place,quiet)
    -- A menu may have been open since before they went down or into handcuffs.
    local state=p.metadata or {}
    if state.cuffed or state.isDead then
        if not quiet then LM.ui.notify(p,text("unable"),"error") end
        return false
    end
    local limit=math.max(Config.reach,3+(tonumber(place.data.radius) or 0))
    if not LM.character.isNear(p,place,limit) then
        if not quiet then LM.ui.notify(p,text("walkedAway"),"warning") end
        return false
    end
    -- Not only at the key: an offer of a dealer is opened with a command.
    return LM.discord.at(p,place,quiet)
end
local function checkout(p,place)
    if not valid(p,place) then return false end
    if LM.events.cooldown(p.source,"buy",Config.pause) then return true end
    LM.ui.notify(p,text("slowDown"),"warning")
    return false
end
local function price(p,key) return LM.currency(LM.economy.getMoney(p,key)) end
local function browse(p,place,title,build,select)
    while valid(p,place,true) do
        local items=build()
        if #items==0 then return LM.ui.notify(p,text("closed"),"warning") end
        local balance=text("purse",{cash=price(p,"cash"),bank=price(p,"bank")})
        local key,item=LM.ui.menu(p,{title=title,items=items,subtitle=balance})
        if not key or not valid(p,place) then return end
        select(key,item)
    end
end
Shop=table.freeze({say=text,name=name,valid=valid,checkout=checkout,browse=browse,failed=failed})

local function restriction(p,stock,line)
    local needed=line.licence or stock.licence
    if not needed then return LM.discord.missing(p,stock.requires) or LM.discord.missing(p,line.requires) end
    local licences=LM.character.getMeta(p,"licences")
    if type(licences)=="table" and licences[needed] then
        return LM.discord.missing(p,stock.requires) or LM.discord.missing(p,line.requires)
    end
    return text("needsLicence",{licence=name("licences",needed)})
end
-- The item of a line, or nil while it isn't on the shelf. A weapon the game here can't give is never sold.
local function onShelf(line)
    local item=LM.sdk.shared.items[line.name]
    if not item then return nil end
    if line.arsenal or item.weapon then
        local ok,known,why=pcall(call,"leonidamp_arsenal","supported",line.name)
        if ok and known==false then return nil end
        if line.arsenal and (not ok or known~=true or why~=nil) then return nil end
    end
    return item
end
local function order(p,place,title,stock,line,label)
    local accounts={}
    for _,key in Config.accounts do
        table.insert(accounts,{value=key,label=text(key).." ("..price(p,key)..")"})
    end
    local form=LM.ui.input(p,{title=label,text=text("each",{price=LM.currency(line.price)}),fields={
        {type="number",name="count",required=true,label=text("count"),default=1,min=1,max=line.max or Config.maxCount},
        {type="select",name="account",required=true,label=text("payWith"),options=accounts,default=accounts[1].value}
    }})
    if not form or not checkout(p,place) then return end
    if not onShelf(line) then return LM.ui.notify(p,text("soldOut"),"warning") end
    local warning=restriction(p,stock,line)
    if warning then return LM.ui.notify(p,warning,"error") end
    local fields={shop=title,item=label,count=form.count}
    local contents={{price=line.price,name=line.name,count=form.count}}
    local ok,reason=LM.inventory.buy(p,contents,form.account,text("shopReason",fields))
    if not ok then return failed(p,reason) end
    fields.price=LM.currency(form.count*line.price)
    LM.ui.notify(p,text("bought",fields),"success")
end
local function enter(p,place)
    local kind=place.data.stock or "general"
    local stock=Config.stock[kind]
    if not stock then
        print("Missing stock "..kind.." at "..place.name)
        return LM.ui.notify(p,text("closed"),"warning")
    end
    local title=place.label
    if title=="shop" or title==text("shop") then title=name("stock",kind) end
    browse(p,place,title,function()
        local rows={}
        for id,line in stock.items do
            local item=onShelf(line)
            if not item then continue end
            local warning=restriction(p,stock,line)
            table.insert(rows,{value=id,label=item.label,right=LM.currency(line.price),disabled=warning~=nil,
                description=warning or item.description})
        end
        return rows
    end,function(id,item) order(p,place,title,stock,stock.items[id],item.label) end)
end
local names={}
for key in Config.stock do table.insert(names,key) end
table.sort(names)
LM.registry.registerPlaceType("shop",{
    group="shops",radius=2,need=true,icon="blip_store_convenience",ped="s_m_x_aa_shopkeeperbodega_00",
    fields={stock="what it sells: "..table.concat(names,", ")},
    label=function()return text("shop")end,prompt=function()return text("shopPrompt")end
},enter)
