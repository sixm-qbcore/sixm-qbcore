local word=LM.messages(function()return Config.text[LM.locale(Config.locale)]end,Config.text.en)
local function limit(s,n)
    if #s<=n then return s end
    local stop=n+1
    while stop>1 and bit32.band(s:byte(stop),192)==128 do stop-=1 end
    return s:sub(1,stop-1)
end
local function staff(p)
    return LM.roles.can(p,Config.permission) or (Config.group~=nil and LM.roles.isAtLeast(p,Config.group))
end
local function allowed(p)
    if not p.source or LM.player(p.source)~=p then return false end
    if staff(p) then return true end
    LM.ui.notify(p,word("notAllowed"),"error")
    return false
end

local data=store.get("bugs")
if type(data)~="table" or type(data.reports)~="table" or type(data.errors)~="table" then
    data={reports={},errors={},next=1}
end
local dirty=false
local function flush()
    if not dirty then return end
    local ok,err=pcall(store.set,"bugs",data)
    dirty=not ok
    if not ok then print("the list was not saved: "..tostring(err)) end
end
LM.lifecycle.listen("resource_stopping",flush)
LM.lifecycle.every(Config.save*1000,flush)
local function timestamp(entry)return entry.last or entry.at end
local function allocate(collection,prefix)
    local victim,total=nil,0
    for _,entry in collection do
        total+=1
        if not victim then victim=entry
        elseif (entry.closed~=nil)==(victim.closed~=nil) then
            if timestamp(entry)<timestamp(victim) then victim=entry end
        elseif entry.closed~=nil then victim=entry end
    end
    if victim and total>=Config.keep then collection[victim.id]=nil end
    local id=prefix..data.next
    data.next+=1
    dirty=true
    return id
end
local function finish(id)
    local entry=data.errors[id] or data.reports[id]
    if not entry or entry.closed then return false end
    entry.closed=os.time()
    dirty=true
    flush()
    return true
end
local function valid(s,max)return type(s)=="string" and #s>0 and #s<=max end
local function fingerprint(raw)
    local prefix,message=raw:match("^(.-:%d+:)(.*)$")
    local normalized=(message or raw):gsub("0x%x+","#"):gsub("%d+%.?%d*","#")
    normalized=normalized:gsub('"[^"]*"','"..."'):gsub("'[^']*'","'...'")
    return limit((prefix or "")..normalized,300)
end
local function observe(side,resourceName,message,version,who)
    local signature=fingerprint(message)
    local entry
    for _,candidate in data.errors do
        if candidate.resource==resourceName and candidate.known==signature then entry=candidate break end
    end
    if not entry then
        local id=allocate(data.errors,"E")
        entry={id=id,side=side,resource=resourceName,text=message,known=signature,at=os.time(),count=0,players={}}
        data.errors[id]=entry
        print("error "..id.." ["..resourceName..", "..side.."] "..message)
    elseif entry.closed then
        entry.back=true
        entry.closed=nil
        print("error "..entry.id.." is back ["..resourceName..", "..side.."] "..message)
    end
    entry.count+=1
    entry.last=os.time()
    if version then entry.version=version end
    if who and #entry.players<50 and not table.find(entry.players,who) then table.insert(entry.players,who) end
    dirty=true
    return entry.id
end

local sessions,arrivals,expiry={},{},{}
local function session(id)
    if not sessions[id] then sessions[id]={commands={},errors={}} end
    return sessions[id]
end
local function append(list,key,max)
    table.insert(list,{time=now(),key=key})
    if #list>max then table.remove(list,1) end
end
local event="leonidamp:bug:error"
LM.lifecycle.listen(event,function(name,line,version)
    if valid(name,64) and valid(line,700) then observe("server",name,line,if valid(version,20) then version else nil) end
end)
LM.network.listen(event,function(id,name,line,version)
    local entity=player(id)
    if not entity or not valid(name,64) or not valid(line,700) or not name:match("^leonidamp_[%w_]+$") then return end
    local s=session(id)
    if not s.untilTime or s.untilTime<now() then s.untilTime=now()+60 s.rate=0 end
    s.rate+=1
    if s.rate>Config.perMinute then return end
    local tag=if valid(version,20) then version:match("^[%w%.%-]+$") else nil
    local key=observe("game",name,(line:gsub("%c"," ")),tag,entity.key:sub(1,8))
    append(s.errors,key,20)
end)
LM.lifecycle.listen("leonidamp:command",function(id,name)
    if type(id)=="number" and id~=0 and type(name)=="string" and name~="bug" then
        append(session(id).commands,limit(name,32),Config.trail)
    end
end)
LM.lifecycle.listen("player_left",function(entity)sessions[entity.id]=nil end)
if Config.announce then
    LM.lifecycle.listen("player_joined",function(entity)arrivals[entity.id]=true end)
    LM.lifecycle.listen("player_left",function(entity)arrivals[entity.id]=nil end)
    LM.events.on("playerLoaded",function(p)
        if not arrivals[p.source] then return end
        arrivals[p.source]=nil
        LM.network.send(p.source,"chat:add",{kind="system",text=word("hello")})
    end)
end
local function context(p,entity)
    local info={zone=entity.zone,job=p.job and p.job.name,near=0,commands={},errors={},money={}}
    for _,key in {"cash","bank"} do info.money[key]=LM.economy.getMoney(p,key) end
    if entity.pos then
        info.position={}
        for _,axis in {"x","y","z"} do info.position[axis]=math.floor(entity.pos[axis]*10+0.5)/10 end
        for _,other in players() do
            if other.id~=entity.id and other.zone==entity.zone and other.pos and LM.sdk.distance(other.pos,entity.pos)<50 then info.near+=1 end
        end
    end
    if type(entity.car)=="table" then info.vehicle={model=entity.car.model,driver=entity.car.driver==true} end
    local s=session(p.source)
    for _,cmd in s.commands do table.insert(info.commands,math.floor(now()-cmd.time).." s before: /"..cmd.key) end
    for _,err in s.errors do
        if now()-err.time<=Config.recent and not table.find(info.errors,err.key) then table.insert(info.errors,err.key) end
    end
    return info
end
local function available(p)
    local entity=p.source and player(p.source)
    if not entity then return nil end
    local untilTime=expiry[entity.key]
    if untilTime and untilTime>now() then
        LM.ui.notify(p,word("slowDown",{seconds=math.ceil(untilTime-now())}),"warning")
        return nil
    end
    return entity
end
local function selectField(key,values)
    local options={}
    for i,v in values do options[i]={value=v,label=word(key.."_"..v)} end
    return {name=key,type="select",label=word(key),options=options,required=true,default=values[1]}
end
local function report(ctx,args)
    local p=ctx.player
    if not available(p) then return end
    local form={what=args.text,kind="broken"}
    if not args.text then
        form=LM.ui.input(p,{title=word("form"),fields={
            selectField("kind",Config.kinds),
            {type="text",label=word("what"),name="what",min=1,max=Config.length,required=true},
            selectField("again",{"unknown","yes","sometimes","no"})
        }})
    end
    if not form or not p.source or LM.player(p.source)~=p then return end
    if (utf8.len(form.what) or math.huge)>Config.length then return LM.ui.notify(p,word("tooLong",{max=Config.length}),"error") end
    local message=LM.lib.trim((form.what:gsub("%c"," ")))
    if message=="" then return end
    local entity=available(p)
    if not entity then return end
    for key,deadline in expiry do if deadline<=now() then expiry[key]=nil end end
    expiry[entity.key]=now()+Config.pause
    local item=context(p,entity)
    local id=allocate(data.reports,"B")
    item.id,item.at,item.up=id,os.time(),math.floor(now())
    item.who,item.name,item.version=entity.key:sub(1,8),p.fullname,LM.sdk.version
    item.kind,item.again,item.text=form.kind,form.again,message
    data.reports[id]=item
    flush()
    print("report "..id.." ["..form.kind.."] "..p.fullname..": "..message)
    LM.ui.notify(p,word("sent",{id=id}),"success")
    for _,peer in LM.players.getPlayers() do
        if peer~=p and staff(peer) then LM.ui.notify(peer,word("new",{id=id,name=p.fullname,text=limit(message,160)}),"warning") end
    end
end
local function inspect(p,item)
    local rows={{label=item.name or item.resource,right=item.kind or item.side,description=item.text,
        icon=if item.known then "alert" else "person",disabled=true}}
    if item.known then
        table.insert(rows,{label=word("times",{count=item.count,players=#item.players}),right=item.version,icon="clock",disabled=true})
    end
    if item.position and LM.roles.can(p,"command.tpto") then table.insert(rows,{value="where",icon="pin",label=word("where")}) end
    table.insert(rows,{value="close",label=word("close"),icon="check"})
    local choice=LM.ui.menu(p,{items=rows,title=item.id})
    if not choice then return false end
    if not allowed(p) then return true end
    if choice=="where" then
        if LM.roles.can(p,"command.tpto") then LM.character.teleport(p,item.position) end
    elseif choice=="close" and finish(item.id) then
        LM.ui.notify(p,word("closed",{id=item.id}),"success")
    end
    return true
end
local function browse(ctx,args)
    if args.close=="close" and args.id then
        local id=args.id:upper()
        return ctx.reply(if finish(id) then word("closed",{id=id}) else "Nothing open is called "..id..".")
    end
    local open,totals={},{reports=0,errors=0}
    for key in totals do
        for _,record in data[key] do
            if not record.closed then totals[key]+=1 table.insert(open,record) end
        end
    end
    table.sort(open,function(a,b)
        if timestamp(a)==timestamp(b) then return a.id>b.id end
        return timestamp(a)>timestamp(b)
    end)
    local subtitle=word("counts",totals)
    local p=ctx.player
    if not p then
        print(subtitle)
        for i=1,math.min(#open,30) do
            local r=open[i]
            local origin=r.name or ("["..r.resource..", "..r.side.."] "..r.count.."x")
            print(r.id.." "..origin..": "..limit(r.text,200))
        end
        return
    end
    if #open==0 then return LM.ui.notify(p,word("none")) end
    local rows={}
    for i=1,math.min(#open,40) do
        local r=open[i]
        rows[i]={value=r,label=r.id.." "..(r.name or r.resource),right=if r.known then r.count.."x" else r.kind,
            description=limit(r.text,80),icon=if r.known then "alert" else "person"}
    end
    repeat
        local chosen=LM.ui.menu(p,{title=word("title"),subtitle=subtitle,items=rows})
    until not chosen or not allowed(p) or inspect(p,chosen)
end
LM.events.registerCommand("bug",{playersOnly=true,help=function()return word("helpBug")end,
    args={{type="text",name="text",optional=true,max=Config.length*4}}},report)
LM.events.registerCommand("bugs",{permission=Config.permission,group=Config.group,help=function()return word("helpBugs")end,
    args={{type="string",name="close",optional=true,help="in the server's window: close <id>"},{type="string",name="id",optional=true}}},browse)
