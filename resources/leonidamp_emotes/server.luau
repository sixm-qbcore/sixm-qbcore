local channel="leonidamp_emotes:"
local order=string.split("attitude talk greet dance ground lying kneel seat lean smoke phone use workout sport work hurt fear"," ")
local function words() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local text=LM.messages(words,Config.text.en)
local function title(section,key)
    return (words()[section] or {})[key] or (Config.text.en[section] or {})[key] or key
end

-- Keep each clip once. Menus and history contain references into this catalogue.
local index,entries,sections,excluded={},{},{},{}
for _,key in Config.hidden do excluded[key]=true end
for _,row in Emotes do
    local name,path,asset,description,sex,seconds=table.unpack(row,1,6)
    local category=path:split("/")[1]
    if excluded[category] or excluded[path] or excluded[name] then continue end
    local dict,clip=asset:match("^([^:]*):(.*)$")
    if not dict then dict,clip="~"..asset.."@{sex}_a@average@base","base" end
    local entry={
        name=name,category=category,path=path,dict=dict:gsub("^~","ambient@scenarios@"),
        clip=clip,description=description,sex=sex,ms=seconds and seconds*1000
    }
    index[name]=entry
    table.insert(entries,entry)
    local section=sections[category] or {all={},folders={},byPath={}}
    sections[category]=section
    table.insert(section.all,entry)
    if not section.byPath[path] then
        section.byPath[path]={}
        local n=#section.folders
        local tail=n>0 and section.folders[n]:match("/other$")
        table.insert(section.folders,if tail then n else n+1,path)
    end
    table.insert(section.byPath[path],entry)
end

local function describe(entry)
    local lang=LM.locale(Config.locale)
    if entry.lang==lang and entry.label then return entry.label end
    local lexicon=EmoteWords[lang] or EmoteWords.en
    local names={}
    for word in entry.description:gmatch("[^ ]+") do
        table.insert(names,lexicon[word] or EmoteWords.en[word] or word)
    end
    local line=if #names==0 then text("plain") else table.concat(names,", ")
    local suffix=entry.name:match("_(%d+)$")
    entry.lang=lang
    entry.label=line:sub(1,1):upper()..line:sub(2)..(if suffix then " "..suffix else "")
    return entry.label
end

local history,active={},{}
-- What each player does now. It begins only here, with a gesture this script sent. From then on their game, their
-- place, their state and the clock can only take it away: nothing a game says can make one up.
local doing,serial={},0
local leash=2.5 -- metres they may drift: a pose, a push. More is walking, which ends it
local function current(id)
    local g=type(id)=="number" and doing[id]
    if not g then return nil end
    local actor,entity=LM.player(id),player(id)
    local pos=entity and entity.pos
    if pos and not g.at then g.at={x=pos.x,y=pos.y,z=pos.z} end
    if not actor or actor.citizenid~=g.owner or actor.metadata.isDead or actor.metadata.cuffed
        or not entity or type(entity.car)=="table" or (g.ends and now()>=g.ends)
        or (pos and LM.sdk.distance(pos,g.at)>leash) then
        doing[id]=nil
        return nil
    end
    return g.name
end
local function blocked(actor)
    local entity=actor.source and player(actor.source)
    local reason
    if actor.metadata.isDead or actor.metadata.cuffed then reason="busy"
    elseif entity and type(entity.car)=="table" then reason="inCar" end
    if reason then LM.ui.notify(actor,text(reason),"warning") end
    return reason~=nil
end
local function stop(actor)
    if not actor.source then return end
    doing[actor.source]=nil
    LM.network.send(actor.source,channel.."stop")
end
local function perform(actor,entry)
    if not entry or blocked(actor) then return end
    local gender=entry.sex
    if not gender or gender=="" then gender=if actor.sex=="f" then "f" else "m" end
    local args={s=gender,sex=if gender=="f" then "female" else "male"}
    serial+=1
    LM.network.send(actor.source,channel.."play",LM.lib.format(entry.dict,args),LM.lib.format(entry.clip,args),entry.ms,serial)
    doing[actor.source]={name=entry.name,owner=actor.citizenid,serial=serial,ends=entry.ms and now()+entry.ms/1000+1}
    if Config.recent<1 then return end
    local previous=history[actor.citizenid] or {}
    local latest={entry}
    for _,other in previous do
        if #latest>=Config.recent then break end
        if other.name~=entry.name then table.insert(latest,other) end
    end
    history[actor.citizenid]=latest
end

local function navigate(actor,heading,build,choose)
    local at=1
    while actor.source and LM.player(actor.source)==actor do
        local rows=build()
        local selected=LM.ui.menu(actor,{title=heading,items=rows,at=at})
        if not selected or not actor.source or LM.player(actor.source)~=actor then return end
        for i,row in rows do
            if row.value==selected then at=i break end
        end
        choose(selected)
    end
end
local function list(actor,heading,choices)
    navigate(actor,heading,function()
        local rows={}
        for i,entry in choices do rows[i]={value=i,label=describe(entry),description=entry.name} end
        return rows
    end,function(i) perform(actor,choices[i]) end)
end
local function category(actor,key)
    local group=sections[key]
    local heading=title("groups",key)
    if #group.all<=40 or #group.folders<2 then return list(actor,heading,group.all) end
    navigate(actor,heading,function()
        local rows={}
        for i,path in group.folders do
            rows[i]={value=i,label=title("parts",path),right=tostring(#group.byPath[path])}
        end
        return rows
    end,function(i)
        local path=group.folders[i]
        list(actor,title("parts",path),group.byPath[path])
    end)
end
local function search(actor)
    local field={name="text",label=text("searchLabel"),required=true,type="text",min=1,max=30}
    local form=LM.ui.input(actor,{title=text("search"),fields={field}})
    if not form then return end
    local phrase=LM.lib.trim(form.text):lower()
    if phrase=="" then return end
    local matches={}
    for _,e in entries do
        local haystack=table.concat({e.name,describe(e),title("groups",e.category),title("parts",e.path)}," "):lower()
        local found=true
        for term in phrase:gmatch("%S+") do
            if not haystack:find(term,1,true) then found=false break end
        end
        if found then table.insert(matches,e) end
    end
    if #matches==0 then return LM.ui.notify(actor,text("nothing"),"warning") end
    list(actor,text("search")..": "..phrase,matches)
end
local function open(actor)
    local id=actor.source
    if not id or active[id] or blocked(actor) then return end
    active[id]=actor
    navigate(actor,text("title"),function()
        local rows={{value="stop",icon="cross",label=text("stop")},{value="search",icon="info",label=text("search")}}
        local function add(key,label,count)
            table.insert(rows,{value=key,label=label,right=tostring(count)})
        end
        local recent=history[actor.citizenid]
        if recent then add("recent",text("recent"),#recent) end
        for _,key in order do
            if sections[key] then add(key,title("groups",key),#sections[key].all) end
        end
        return rows
    end,function(key)
        if key=="stop" then stop(actor)
        elseif key=="search" then search(actor)
        elseif key=="recent" then list(actor,text("recent"),history[actor.citizenid] or {})
        elseif sections[key] then category(actor,key) end
    end)
    if active[id]==actor then active[id]=nil end
end
local function command(ctx,args)
    if not args or not args.name then return open(ctx.player) end
    local key=args.name:lower()
    if key=="stop" then return stop(ctx.player) end
    if not index[key] then return LM.ui.notify(ctx.player,text("unknown",{name=args.name:sub(1,40)}),"error") end
    if LM.events.cooldown(ctx.source,"emote",0.5) then perform(ctx.player,index[key]) end
end
LM.events.registerCommand("emotes",{playersOnly=true,help=function()return text("helpMenu")end},command)
LM.events.registerCommand("e",{playersOnly=true,help=function()return text("helpPlay")end,
    args={{name="name",optional=true,type="string",help="a name of the menu, or stop"}}},command)
LM.network.listen(channel.."hello",function(id,supported)
    LM.network.send(id,channel.."keys",{menu=Config.menuKey,stop=Config.stopKey})
    if supported==false then
        doing[id]=nil
        LM.ui.notify(id,text("old"),"warning")
    end
end)
-- Their own latest one only: word of an earlier one may come after the next has begun.
LM.network.listen(channel.."over",function(id,n)
    if doing[id] and doing[id].serial==n then doing[id]=nil end
end)
-- Someone who walks off and comes back is not still at it, even if nobody asked meanwhile.
LM.lifecycle.every(500,function()
    for id in table.clone(doing) do current(id) end
end)
-- For other resources: the id of the gesture this player does now ("handsup"), or nil. Reads only.
if type(provide)=="function" then provide("currentGesture",current) end
LM.network.listen(channel.."menu",function(id)
    local actor=LM.player(id)
    if actor and LM.events.cooldown(id,"emotes",0.7) then LM.events.thread(open,actor) end
end)
LM.events.on("playerDown",stop)
LM.events.on("playerUnloaded",function(actor,_,id)
    if active[id]==actor then active[id]=nil end
    if id then doing[id]=nil end
    history[actor.citizenid]=nil
end)
