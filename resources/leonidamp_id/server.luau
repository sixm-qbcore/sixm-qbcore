-- The server owns document contents. Only the recipient chooses the renderer.
-- Words that came later: a config.luau from an earlier version lacks them.
for language,words in {en={showThem="Show my ID card"},fr={showThem="Montrer ma carte d'identité"}} do
    for key,value in words do
        local own=Config.text[language]
        if own and own[key]==nil then own[key]=value end
    end
end
local pages = {}
local function dictionary()
    return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local text = LM.messages(dictionary, Config.text.en)
local function term(group,key)
    local localNames = dictionary()[group]
    return (localNames and localNames[key]) or Config.text.en[group][key] or key
end

local function identity(p)
    local y,m,d = p.dob:match("^(%d+)%-(%d+)%-(%d+)$")
    local birthday = if y then text("date",{year=y,month=m,day=d}) else p.dob
    local permits = LM.character.getMeta(p,"licences")
    return {
        {text("name"), p.fullname}, {text("dob"), birthday},
        {text("sex"), term("sexes",p.sex)}, {text("nationality"), p.nationality},
        {text("citizenid"), p.citizenid}
    }, if type(permits)=="table" then permits else {}
end

local function documents(p)
    local fields,held = identity(p)
    local function clean(value)
        return ((value or ""):upper():gsub("[^A-Z0-9]+","<"))
    end
    local suffix = table.concat({"",clean(p.lastname),clean(p.firstname),p.citizenid},"<<") .. string.rep("<",40)
    local result = {sign=p.fullname,papers={}}
    local function append(kind,title,issuer,prefix,rows)
        table.insert(result.papers,{
            kind=kind,title=title,issuer=issuer,fields=rows,code=(prefix..suffix):sub(1,44)
        })
    end
    append("id",text("title"),text("issuer"),"ID",fields)
    for _,spec in Config.papers do
        local categories = {}
        for _,key in spec.licences do
            if held[key]==true then table.insert(categories,term("licenceNames",key)) end
        end
        if #categories==0 then continue end
        local rows = {fields[1],fields[2],fields[5]}
        if #spec.licences>1 then
            table.insert(rows,{text("categories"),table.concat(categories,", ")})
        end
        append(spec.kind,term("paperNames",spec.kind),term("paperIssuers",spec.kind),spec.letters,rows)
    end
    local look = LM.character.getMeta(p,"look")
    if type(look)=="table" then
        local face = call("leonidamp_character","face",p.sex,look.face)
        if type(face)=="number" then result.photo={sex=if p.sex=="f" then "f" else "m",at=face} end
    end
    return result
end

local function display(holder,viewer)
    local own = holder==viewer
    if pages[viewer.source] then
        local data = documents(holder)
        if not own then
            LM.network.send(viewer.source,"leonidamp_id:card",data,false,Config.seconds)
            return
        end
        local hints = {{"ESC",text("close")}}
        if #data.papers>1 then table.insert(hints,{"\u{2190} \u{2192}",text("next")}) end
        LM.network.send(viewer.source,"leonidamp_id:card",data,true,nil,hints)
        return
    end
    local rows,held = identity(holder)
    local names,items = {},{}
    for key,enabled in held do
        if enabled==true then table.insert(names,term("licenceNames",tostring(key))) end
    end
    table.sort(names)
    table.insert(rows,{text("licences"),if #names==0 then text("noLicence") else table.concat(names,", ")})
    for index,row in rows do
        items[index]={description=row[1],label=row[2],icon=if index==1 then "id" else nil}
    end
    local menu = {items=items,title=holder.fullname,subtitle=text("title")}
    if not own then menu.title,menu.subtitle,menu.timeout=menu.subtitle,menu.title,Config.seconds end
    local _,_,back = LM.ui.menu(viewer,menu)
    return own and back
end

-- quiet: the phone says what is wrong itself, by the key that comes second.
local function valid(p,quiet)
    if not p.source or LM.player(p.source)~=p then return false,"unable" end
    if not (p.metadata.cuffed or p.metadata.isDead) then return true end
    if not quiet then LM.ui.notify(p,text("unable"),"error") end
    return false,"unable"
end
local function belongs(p,meta)
    return type(meta)~="table" or not meta.citizenid or meta.citizenid==p.citizenid
end
local function authorized(p,quiet)
    if not valid(p,quiet) then return false,"unable" end
    if not Config.needItem then return true end
    local failure="noCard"
    if LM.inventory.hasItem(p,Config.item) then
        local bag,reason=LM.inventory.getInventory(p)
        if not valid(p,quiet) then return false,"unable" end
        if not bag and reason then failure="failed" end
        for _,entry in (bag and bag.items or {}) do
            if entry.name==Config.item and belongs(p,entry.metadata) then return true end
        end
    end
    if not quiet then LM.ui.notify(p,text(failure),"error") end
    return false,failure
end

local function beside(p) return LM.players.nearbyPlayers(p.source,Config.range) end
-- True, or nil, why and the words.
local function reveal(p,peer,quiet)
    local who={name=peer.fullname}
    local function no(key,style)
        if not quiet then LM.ui.notify(p,text(key,who),style) end
        return nil,key,text(key,who)
    end
    if not peer.source or not table.find(beside(p),peer) then return no("walkedAway","error") end
    if not LM.events.cooldown(p.source,"show",Config.pause) then return no("slowDown","warning") end
    if not LM.events.cooldown(peer.source,"look",Config.lookPause) then return no("looking","warning") end
    if not quiet then LM.ui.notify(p,text("showed",who),"success") end
    LM.ui.notify(peer,text("shown",{name=p.fullname}))
    if quiet then LM.events.thread(display,p,peer) else display(p,peer) end
    return true
end
local give
local function present(p)
    local choices={}
    for _,peer in beside(p) do
        table.insert(choices,{icon="person",right="#"..peer.source,value=peer,label=peer.fullname})
    end
    if #choices==0 then LM.ui.notify(p,text("nobody"),"warning") return end
    local peer=LM.ui.menu(p,{items=choices,title=text("showTo")})
    if not peer then return true end
    give(p,peer)
end
give=function(p,peer)
    if not authorized(p) then return end
    reveal(p,peer)
end
local function open(p)
    if not LM.events.cooldown(p.source,"open",0.5) or not authorized(p) then return end
    repeat
        local mode=LM.ui.menu(p,{title=text("title"),items={
            {icon="id",value="look",label=text("look")},
            {icon="people",value="show",label=text("show"),description=text("showHelp")}
        }})
        if not mode or not valid(p) then return end
        local again=if mode=="show" then present(p) else display(p,p)
    until not again
end

-- The same on somebody they look at, while leonidamp_spotlight runs. give() checks the card and the distance.
local function glance()
    pcall(call,"leonidamp_spotlight","add",{
        id="card",kind="player",distance=2.5,title=text("title"),
        options={{id="show",label=text("showThem"),icon="id"}},
        handler=function(source,e)
            local p,peer=LM.player(source),LM.player(e.what.player)
            if p and peer and p~=peer then LM.events.thread(give,p,peer) end
        end
    })
end
LM.events.on("ready",glance)
LM.lifecycle.listen("leonidamp:spotlight:ready",glance)

LM.lifecycle.listen("player_left",function(peer) pages[peer.id]=nil end)
LM.network.listen("leonidamp_id:hello",function(id) pages[id]=true end)
LM.events.registerCommand("id",{playersOnly=true,help=function() return text("help") end},function(ctx) open(ctx.player) end)
LM.registry.registerUsableItem(Config.item,function(p,item)
    local meta=item.metadata
    if belongs(p,meta) then return open(p) end
    LM.ui.notify(p,text("notYours",{name=tostring(meta.name or meta.citizenid)}))
end)

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_id","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
function asks.card(p)
    local ok,key=authorized(p,true)
    if not ok then return nil,key,text(key) end
    return {papers=documents(p).papers,range=Config.range}
end
function asks.people(p)
    local list={}
    for _,peer in beside(p) do table.insert(list,{id=peer.source,name=peer.fullname}) end
    return list
end
-- args {to = player number}
function asks.show(p,args)
    local ok,key=authorized(p,true)
    if not ok then return nil,key,text(key) end
    local peer=type(args.to)=="number" and LM.player(args.to)
    if not peer or peer==p then return nil,"nobody",text("nobody") end
    return reveal(p,peer,true)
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
