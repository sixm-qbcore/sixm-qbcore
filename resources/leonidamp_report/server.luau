-- Ticket IDs never recycle during a session. A menu stores an ID, not a live player.
-- Words that came later: a config.luau from an earlier version lacks them.
for language,words in {en={inHome="Was in home #{home}"},fr={inHome="Était dans le logement #{home}"}} do
    for key,value in words do
        local own=Config.text[language]
        if own and own[key]==nil then own[key]=value end
    end
end
local say=LM.messages(function() return Config.text[LM.locale(Config.locale)] end,Config.text.en)
local tickets,sequence,expiry={}, {}, {}
local serial=0
local function log(ticket,entry)
    if Config.log then print("[report "..ticket.id.."] "..entry) end
end
local function notify(p,key,kind,fields)
    LM.ui.notify(p,say(key,fields),kind)
end
local function chat(p,line)
    LM.network.send(p.source,"chat:add",{text=line,kind="system"})
end
local function broadcastTo(p,line,kind)
    if not p or not p.source then return end
    LM.ui.notify(p,line,kind,Config.ms)
    chat(p,line)
end
local function permitted(p)
    if LM.roles.can(p,Config.permission) then return true end
    return Config.group~=nil and LM.roles.isAtLeast(p,Config.group)
end
local function author(t) return LM.players.getPlayerByCitizenId(t.citizen) end
local function remove(id)
    tickets[id]=nil
    table.remove(sequence,table.find(sequence,id))
end
local function validate(p,value)
    if #value<=4*Config.length then
        local line=LM.lib.trim((value:gsub("%c"," ")))
        if line=="" then return nil end
        local size=utf8.len(line)
        if size and size<=Config.length then return line end
    end
    notify(p,"tooLong","error",{max=Config.length})
    return nil
end

local function submit(ctx,args)
    local p=ctx.player
    local connection=player(p.source)
    if not connection then return end
    local line=validate(p,args.text)
    if not line then return end
    local time,key=now(),connection.key
    for account,limit in expiry do
        if time>=limit then expiry[account]=nil end
    end
    if expiry[key] then return notify(p,"slowDown","warning",{seconds=math.ceil(expiry[key]-time)}) end
    local total,departed=0,nil
    for _,id in sequence do
        local entry=tickets[id]
        if entry.account==key then total+=1 end
        if #sequence>=Config.keep and not departed and not author(entry) then departed=entry end
    end
    if total>=Config.open then return notify(p,"tooMany","warning",{count=total}) end
    if #sequence>=Config.keep then
        if not departed then return notify(p,"full","error") end
        log(departed,"dropped: the list is full and "..departed.name.." left")
        remove(departed.id)
    end
    serial+=1
    local t={id=serial,account=key,citizen=p.citizenid,name=p.fullname,body=line,created=time}
    -- The number /homes of leonidamp_residence has for it: someone locked in is let out there.
    local ok,home=pcall(call,"leonidamp_residence","homeAt",p.source)
    if ok and type(home)=="number" then t.home=home end
    tickets[serial]=t
    table.insert(sequence,serial)
    expiry[key]=time+Config.pause
    log(t,"#"..p.source.." "..t.name..(if t.home then " in home #"..t.home else "")..": "..line)
    local alert=say("new",{source=p.source,id=t.id,name=t.name,text=line})
    local online=false
    for _,peer in LM.players.getPlayers() do
        if permitted(peer) then
            online=true
            broadcastTo(peer,alert,"warning")
        end
    end
    broadcastTo(p,say(if online then "sent" else "nobody",{id=t.id}),if online then "success" else "info")
end

local function allowed(staff,t)
    if not staff.source or LM.player(staff.source)~=staff then return false end
    if not permitted(staff) then notify(staff,"notAllowed","error")
    elseif not t or tickets[t.id]~=t then notify(staff,"already","error")
    else return true end
    return false
end
local function signature(p) return if Config.names then p.name else say("staff") end
local function assign(t,p)
    if t.agent and (t.agent==p.citizenid or LM.players.getPlayerByCitizenId(t.agent)) then return end
    t.agent,t.handler=p.citizenid,p.name
    broadcastTo(author(t),say("taken",{id=t.id,staff=signature(p)}))
    for _,peer in LM.players.getPlayers() do
        if peer~=p and permitted(peer) then chat(peer,say("takenBy",{id=t.id,name=p.name})) end
    end
end
local movement={goTo="command.tpto",bring="command.tphere"}
local function travel(t,p,action)
    if not LM.roles.can(p,movement[action]) then return notify(p,"notAllowed","error") end
    local target=author(t)
    if not target then return notify(p,"gone","error") end
    local origin,destination=p,target
    if action=="bring" then origin,destination=target,p end
    local a,b=player(origin.source),player(destination.source)
    if not a or not b or not b.pos then return notify(p,"failed","error") end
    if a.zone~=b.zone then return notify(p,"elsewhere","error") end
    assign(t,p)
    if origin==target then notify(target,"broughtYou",nil,{staff=signature(p)}) end
    local ok=LM.character.teleport(origin,b.pos)
    local result=if action=="bring" then "brought" else "went"
    notify(p,if ok then result else "failed",if ok then "success" else "error",{name=t.name})
    log(t,p.name.." "..(if action=="bring" then "brought them" else "went there")..(if ok then "" else ": failed"))
end
local function reply(t,p,title)
    local field={label=say("answerLabel"),required=true,type="text",max=Config.length,name="text"}
    local input=LM.ui.input(p,{fields={field},text=t.body,title=title})
    if not input or not allowed(p,t) then return end
    local line=validate(p,input.text)
    if not line then return end
    local to=author(t)
    if not to then return notify(p,"gone","error") end
    assign(t,p)
    broadcastTo(to,say("answered",{id=t.id,text=line,staff=signature(p)}))
    -- Kept in their phone (leonidamp_phone) as well: the line in the chat is gone soon.
    pcall(call,"leonidamp_phone","notify",to.citizenid,{app="os",title="#"..t.id.."  "..signature(p),text=line,quiet=true})
    notify(p,"answerSent","success",{name=t.name})
    log(t,p.name.." answers: "..line)
end
local function elapsed(t)
    local minutes=math.floor((now()-t.created)/60)
    return if minutes<1 then say("justNow") else say("minutes",{count=minutes})
end
local function detail(t,p)
    while allowed(p,t) do
        local to=author(t)
        local title=say("report",{id=t.id})
        local status=if t.agent then say("takenBy",{id=t.id,name=t.handler}) else say("free")
        local rows={
            {icon="person",label=t.name,right=if to then "#"..to.source else say("away"),description=t.body,disabled=true},
            {icon="clock",label=status,right=elapsed(t),disabled=true}
        }
        if t.home then table.insert(rows,{icon="home",label=say("inHome",{home=t.home}),disabled=true}) end
        for _,pair in {{"goTo","pin"},{"bring","move"},{"answer","send"},{"close","check"}} do
            local key=pair[1]
            if movement[key] and not LM.roles.can(p,movement[key]) then continue end
            table.insert(rows,{label=say(key),value=key,icon=pair[2],disabled=if key=="close" then nil else not to})
        end
        local action=LM.ui.menu(p,{items=rows,title=title})
        if not action then return true end
        if not allowed(p,t) then return end
        if action=="answer" then reply(t,p,title)
        elseif action=="close" then
            remove(t.id)
            broadcastTo(author(t),say("closed",{staff=signature(p),id=t.id}))
            notify(p,"youClosed","success",{id=t.id})
            log(t,"closed by "..p.name)
            return
        elseif movement[action] then travel(t,p,action) return
        else return end
    end
end
local function inbox(ctx)
    local p=ctx.player
    if #sequence==0 then return notify(p,"none") end
    repeat
        local rows={}
        for _,id in sequence do
            local t=tickets[id]
            local cut=utf8.offset(t.body,61)
            local preview=if cut and cut<=#t.body then t.body:sub(1,cut-1).."..." else t.body
            table.insert(rows,{value=id,icon=if t.agent then "check" else "alert",description=preview,
                label="#"..id.." "..t.name,right=t.handler or elapsed(t)})
        end
        local id=LM.ui.menu(p,{title=say("title"),subtitle=tostring(#rows),items=rows})
    until not id or not detail(tickets[id],p)
end
LM.events.registerCommand("report",{playersOnly=true,help=function()return say("helpReport")end,
    args={{type="text",max=Config.length*4,name="text",optional=true}}},function(ctx,args)
	if args.text and args.text~="" then return submit(ctx,args) end
	local p=ctx.player
	local form=p:input({title="Report to staff",confirm="Send report",fields={
		{name="text",label="Describe the issue",required=true,min=1,max=Config.length}
	}})
	if form and p.source and LM.player(p.source)==p then submit(ctx,form) end
end)
LM.events.registerCommand("reports",{playersOnly=true,permission=Config.permission,group=Config.group,
    help=function()return say("helpReports")end},inbox)
LM.events.on("playerLoaded",function(p)
    if #sequence>0 and permitted(p) then broadcastTo(p,say("waiting",{count=#sequence}),"warning") end
end)
-- Another resource writes a report for a player, as they would with /report (the phone: about a chirp). True when it is on the list.
provide("file",function(src,text)
    local p=type(src)=="number" and LM.player(src)
    if not p or type(text)~="string" or not utf8.len(text) then return false end
    local at,before=utf8.offset(text,Config.length+1),serial
    submit({player=p},{text=if at then text:sub(1,at-1) else text})
    return serial>before
end)
