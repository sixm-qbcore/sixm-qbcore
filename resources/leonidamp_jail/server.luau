local field="leonidamp_jail"
-- Words that came later: a config.luau from an earlier version lacks them.
for language,words in {en={send="Send to jail",minutes="Minutes",reason="What for"},fr={send="Envoyer en prison",minutes="Minutes",reason="Motif"}} do
    for key,value in words do
        local own=Config.text[language]
        if own and own[key]==nil then own[key]=value end
    end
end
local text=LM.messages(function() return Config.text[LM.locale(Config.locale)] end,Config.text.en)
local function tell(p,key,args,kind,ms) LM.ui.notify(p,text(key,args),kind,ms) end
local function reject(p,key,args)
    tell(p,key,args,"error")
    return false
end
local function current(p) return p.source and LM.player(p.source)==p end

-- Swap the two place lists as one snapshot. Ignore late results after reload.
local facilities={revision=0,valid=false,cells={},gates={}}
local function refresh()
    local token=facilities.revision+1
    facilities.revision=token
    local cells=LM.registry.getPlaces("jail")
    local gates=cells and LM.registry.getPlaces("jail_exit")
    if facilities.revision~=token then return facilities.valid end
    facilities.valid=cells~=nil and gates~=nil
    if facilities.valid then
        facilities.cells,facilities.gates=cells,gates
    else
        LM.lifecycle.after(5000,function()
            if facilities.revision==token and LM.ready() then LM.events.thread(refresh) end
        end)
    end
    return facilities.valid
end
for _,kind in {"jail_exit","jail"} do
    local cell=kind=="jail"
    local function label()return text(if cell then "jail" else "exit")end
    local spec={label=label,prompt=label,hidden=true,blip=false,group="prison",need=cell}
    if cell then
        spec.next="jail_exit"
        spec.fields={range="metres a prisoner may go from here"}
    end
    LM.registry.registerPlaceType(kind,spec,function()end)
end
LM.events.on("ready",function() facilities.valid=false refresh() end)
LM.lifecycle.listen("leonidamp:placesChanged",function() if LM.ready() then LM.events.thread(refresh) end end)
local function closest(list,position,preferred)
    local chosen,best=list[1],math.huge
    for _,node in list do
        if preferred and node.id==preferred then return node end
        if not position then continue end
        local distance=LM.sdk.distance(position,node)
        if distance<best then chosen,best=node,distance end
    end
    return chosen
end
local function move(p,node,reset)
    if reset then set_zone(p.source,0) end
    LM.character.teleport(p,{x=node.x,y=node.y,z=node.z})
end

local records,admitting={},{}
local function minutes(s) return math.max(1,math.ceil(s.remaining/60)) end
local function serialize(s)
    return {left=math.max(0,math.ceil(s.remaining)),by=s.officer,reason=s.reason,jail=s.cell}
end
-- The time left, beside the camera of their phone (leonidamp_phone). Said again each minute: it stands still while they are down.
local function clock(p,s)
    if not p.source then return end
    pcall(call,"leonidamp_phone","island",p.source,"jail",s and {kind="timer",icon="lock",title=text("jail"),text=s.reason,["until"]=os.time()+math.ceil(s.remaining)} or nil)
end
local function attach(p,data,grace)
    local t=now()
    local s={person=p,remaining=data.left,cell=data.jail,reason=tostring(data.reason),officer=tostring(data.by),
        previous=t,checkpoint=data.left,minute=math.ceil(data.left/60),recall=t+grace,escapes=0,disarm=0}
    records[p.citizenid]=s
    clock(p,s)
    return s
end
local function release(s)
    local p=s.person
    if s.releasing or records[p.citizenid]~=s then return false end
    s.releasing=true
    if not LM.character.setMeta(p,field,false) then s.releasing=false return false end
    if records[p.citizenid]==s then records[p.citizenid]=nil end
    clock(p,nil)
    local pos=p:position()
    local gate=closest(facilities.gates,closest(facilities.cells,pos,s.cell) or pos)
    if gate and current(p) then move(p,gate,true) end
    print(p.fullname.." "..p.citizenid.." is out of jail")
    return true
end
local function load(p)
    local data=p:getMeta(field)
    local id=p.citizenid
    if type(data)~="table" or type(data.left)~="number" then records[id]=nil return end
    local s=records[id]
    if s and not s.releasing and s.cell==data.jail and s.reason==data.reason then
        s.person,s.previous=p,now()
        return
    end
    s=attach(p,data,10)
    tell(p,"left",{minutes=minutes(s),reason=s.reason},"warning",10000)
end
LM.events.on("playerLoaded",load)
LM.events.on("playerUnloaded",function(p)
    local s=records[p.citizenid]
    if not s or s.person~=p then return end
    records[p.citizenid]=nil
    if not s.releasing then p:setMeta(field,serialize(s)) end
end)
LM.lifecycle.listen("resource_stopping",function()
    for id,s in records do
        local p=LM.players.getPlayerByCitizenId(id)
        if p and not s.releasing then p:setMeta(field,serialize(s),function()end) end
    end
end)

local function recall(s,node,reset)
    local p=s.person
    if records[p.citizenid]~=s or s.releasing or not current(p) then return end
    s.escapes+=1
    move(p,node,reset)
    tell(p,"back",nil,"warning")
    if s.escapes~=4 then return end
    print(p.fullname.." "..p.citizenid.." can't be brought back to jail")
    for _,cop in LM.players.getPlayers() do
        if cop~=p and cop.job.onDuty and cop.job.type==Config.type then
            tell(cop,"escaped",{name=p.fullname},"warning",10000)
        end
    end
end
local function advance(s,time)
    local delta=math.min(time-s.previous,3)
    s.previous=time
    local p=s.person
    if s.releasing or not facilities.valid or not current(p) then return end
    local entity=player(p.source)
    if not entity or not entity.pos then return end
    if not Config.weapons and type(entity.weapon)=="string" and time>=s.disarm and type(take_weapon)=="function" then
        local hand=entity.weapon:sub(-8):lower()
        if hand~="5595784f" and tonumber(hand,16)~=0 then
            s.disarm=time+2
            take_weapon(p.source,hand)
        end
    end
    local node=closest(facilities.cells,entity.pos,s.cell)
    if node then
        local limit=math.max(3,tonumber(node.data.range) or Config.range)
        if entity.zone~=0 or LM.sdk.distance(entity.pos,node)>limit then
            if time>=s.recall and not p.metadata.isDead then
                s.recall=time+5
                LM.events.thread(recall,s,node,entity.zone~=0)
            end
            return
        end
    end
    s.escapes=0
    s.remaining-=delta
    if s.remaining<=0 then
        if not p.metadata.isDead then
            LM.events.thread(function()
                if release(s) and current(p) then tell(p,"over",nil,"success",10000) end
            end)
        end
        return
    end
    local left=minutes(s)
    if left~=s.minute then
        s.minute=left
        clock(p,s)
        if left==1 or (Config.tell>0 and left%Config.tell==0) then tell(p,"left",{minutes=left,reason=s.reason}) end
    end
    if s.writing or s.checkpoint-s.remaining<15 then return end
    local saved=s.remaining
    s.writing=true
    p:setMeta(field,serialize(s),function(ok)
        if ok then s.checkpoint=saved end
        s.writing=false
    end)
end
LM.lifecycle.every(1000,function()
    local time=now()
    for _,s in records do advance(s,time) end
end)
LM.lifecycle.listen("impact",function(source,hit)
    if Config.weapons or hit.kind=="push" or hit.kind=="vehicle" then return end
    local p=LM.player(source)
    if not p or not records[p.citizenid] then return end
    if hit.kind=="melee" and (hit.weapon==0 or hit.weapon==0x5595784f) then return end
    return false
end)

local function authorized(p,minimum)
    if not current(p) then return false end
    if p.job.type~=Config.type then return reject(p,"notYourJob") end
    if not p.job.onDuty then return reject(p,"offDuty") end
    if p.job.grade.level<minimum then return reject(p,"lowGrade") end
    -- Without the right from Discord that leonidamp_jobs asks for.
    if select(2,pcall(call,"leonidamp_jobs","barred",p.source))==true then return reject(p,"notYourJob") end
    if records[p.citizenid] or p.metadata.cuffed or p.metadata.isDead then return reject(p,"unable") end
    return true
end
local function check(p,q)
    if not authorized(p,Config.grade) then return false end
    if p==q then return reject(p,"notYourself") end
    local detail={name=q.fullname}
    if not table.find(LM.players.nearbyPlayers(p.source,Config.reach),q) then return reject(p,"tooFar",detail) end
    local previous=records[q.citizenid]
    if previous then detail.minutes=minutes(previous) return reject(p,"already",detail) end
    if not q.metadata.cuffed then return reject(p,"notCuffed",detail) end
    if q.metadata.isDead then return reject(p,"isDown",detail) end
    return true
end
local function admit(p,q,duration,reason)
    if not refresh() then return reject(p,"failed") end
    if not check(p,q) then return end
    local cell=closest(facilities.cells,p:position())
    if not cell then return reject(p,"noJail") end
    local payload={left=duration*60,reason=reason,by=p.fullname,jail=cell.id}
    local ok,problem=LM.character.setMeta(q,field,payload)
    if not ok then
        print(q.fullname.." "..q.citizenid.." isn't in jail: "..tostring(problem))
        return reject(p,"failed")
    end
    print(p.fullname.." "..p.citizenid.." sends "..q.fullname.." "..q.citizenid.." to jail, "..duration.." min: "..reason)
    tell(p,"done",{name=q.fullname,minutes=duration},"success")
    if not current(q) then return end
    attach(q,payload,5)
    move(q,cell,true)
    tell(q,"youJailed",{name=p.fullname,minutes=duration,reason=reason},"warning",10000)
    if Config.uncuff then LM.character.setMeta(q,"cuffed",false) end
    if Config.wounds~=false then pcall(call,"leonidamp_bodycare","treat",q.source) end
end
local function candidate(p)
    local origin=p:position()
    local best,minimum=nil,math.huge
    for _,peer in LM.players.nearbyPlayers(p.source,Config.reach) do
        if not peer.metadata.cuffed or records[peer.citizenid] then continue end
        local d=LM.sdk.distance(origin,peer:position())
        if d<minimum then minimum,best=d,peer end
    end
    return best
end
local function sentence(p,q,duration,reason)
    if not check(p,q) then return end
    local id=q.citizenid
    if admitting[id] or not LM.events.cooldown(p.source,"jail",Config.pause) then return reject(p,"slowDown") end
    admitting[id]=true
    local success,problem=pcall(admit,p,q,duration,reason)
    admitting[id]=nil
    if not success then error(problem,0) end
end
local function jail(ctx,args)
    local p=ctx.player
    if not authorized(p,Config.grade) then return end
    local duration=tonumber(args.minutes)
    local identifier,why=args.player,args.reason
    if not duration then
        identifier=nil
        duration=tonumber(args.player)
        why=args.minutes and table.concat({args.minutes,args.reason}," ")
    end
    local reason=LM.lib.trim(((why or ""):gsub("%c"," ")))
    if not duration or reason=="" or tonumber(reason) then return reject(p,"usage") end
    if duration%1~=0 or duration<Config.min or duration>Config.max then
        return reject(p,"minutesHow",{min=Config.min,max=Config.max})
    end
    if (utf8.len(reason) or math.huge)>Config.length then return reject(p,"tooLong",{max=Config.length}) end
    local q=if identifier then LM.players.findPlayer(identifier) else candidate(p)
    if not q then return reject(p,if identifier then "noPlayer" else "nobodyCuffed") end
    sentence(p,q,duration,reason)
end
-- The same on somebody in handcuffs they look at, while leonidamp_spotlight runs.
local function ask(p,q)
    if not check(p,q) then return end
    local form=LM.ui.input(p,{title=text("send"),text=q.fullname,fields={
        {name="minutes",label=text("minutes"),type="number",required=true,min=Config.min,max=Config.max},
        {name="reason",label=text("reason"),type="text",required=true,min=1,max=Config.length}
    }})
    local reason=form and LM.lib.trim(form.reason)
    if reason and reason~="" then sentence(p,q,form.minutes,reason) end
end
local function glance()
    pcall(call,"leonidamp_spotlight","add",{
        id="jail",kind="player",distance=2.5,title=text("jail"),
        options={{id="send",label=text("send"),icon="lock",when=function(source,e)
            local p,q=LM.player(source),LM.player(e.what.player)
            return p~=nil and q~=nil and p.job.type==Config.type and p.job.onDuty==true and p.job.grade.level>=Config.grade
                and q.metadata.cuffed~=nil and q.metadata.cuffed~=false and not records[q.citizenid]
        end}},
        handler=function(source,e)
            local p,q=LM.player(source),LM.player(e.what.player)
            if p and q then LM.events.thread(ask,p,q) end
        end
    })
end
LM.events.on("ready",glance)
LM.lifecycle.listen("leonidamp:spotlight:ready",glance)
local function unjail(ctx,args)
    local p,q=ctx.player,args.player
    local privileged=ctx.isConsole or LM.roles.can(p,Config.permission)
    if not privileged and not authorized(p,Config.releaseGrade) then return end
    local s=records[q.citizenid]
    local result=if not s then "notInJail" elseif release(s) then "letOut" else "failed"
    local who=if p then p.fullname else "the console"
    if result=="letOut" then print("let out by "..who) end
    local line=text(result,{name=q.fullname})
    if p then LM.ui.notify(p,line,if result=="letOut" then "success" else "error") else print(line) end
    if result=="letOut" then tell(q,"youLetOut",{name=if privileged then text("staff") else who},"success",10000) end
end
LM.events.registerCommand("jail",{playersOnly=true,help=function()return text("helpJail")end,args={
    {name="player",type="string",optional=true,help="left out: who is in handcuffs next to you"},
    {name="minutes",type="string",optional=true},{name="reason",type="text",optional=true}
}},jail)
LM.events.registerCommand("unjail",{help=function()return text("helpUnjail")end,args={{name="player",type="player"}}},unjail)
LM.events.registerCommand("jailtime",{playersOnly=true,help=function()return text("helpTime")end},function(ctx)
    local p=ctx.player
    local s=records[p.citizenid]
    if s then tell(p,"left",{minutes=minutes(s),reason=s.reason}) else tell(p,"notYou") end
end)
