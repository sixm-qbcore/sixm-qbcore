-- Words that came later: a config.luau from an earlier version lacks them.
for language,words in {en={tieThem="Tie up"},fr={tieThem="Attacher"}} do
    for key,value in words do
        local own=Config.text[language]
        if own and own[key]==nil then own[key]=value end
    end
end
local text=LM.messages(function() return Config.text[LM.locale(Config.locale)] end,Config.text.en)
local locks,escape,pending={},{},{}
local function active(p) return p.source and LM.player(p.source)==p end
local function feedback(p,key,kind,other,ms)
    LM.ui.notify(p,text(key,other and {name=other.fullname}),kind,ms)
end
local function driving(p)
    local entity=player(p.source)
    return entity and type(entity.car)=="table"
end
local function actorError(p)
    if p.metadata.isDead or p.metadata.cuffed then return "unable" end
    if driving(p) then return "inVehicle" end
end
local function allowed(p,q,release)
    if not active(p) then return false end
    local reason=actorError(p)
    local state=q.metadata.cuffed
    if not reason then
        if not active(q) or not table.find(LM.players.nearbyPlayers(p.source,Config.range),q) then
            reason="tooFar"
        elseif release then
            if state=="rope" then return true end
            feedback(p,if state then "handcuffs" else "notTied","warning",q)
            return false
        elseif state then reason="already"
        elseif driving(q) then reason="inVehicle"
        elseif not LM.inventory.hasItem(p,Config.item) then reason="needRope" end
    end
    if not reason then return true end
    feedback(p,reason,"error",q)
    return false
end
local function selectTarget(p,release)
    local rows={}
    for _,q in LM.players.nearbyPlayers(p.source,Config.range) do
        local state=q.metadata.cuffed
        if (release and state=="rope") or (not release and not state) then
            table.insert(rows,{value=q,label=q.fullname,icon="person",right="#"..q.source,
                description=if q.metadata.isDead then text("down") else nil})
        end
    end
    if #rows==0 then
        feedback(p,if release then "noneTied" else "nobody","warning")
        return nil
    end
    if release and #rows==1 then return rows[1].value end
    return LM.ui.menu(p,{items=rows,title=text(if release then "untieWhom" else "tieWhom")})
end

-- All mutations remain atomic in the existing character service.
local function commit(p,q,mode,approval,tool)
    local options={item=Config.item,refund=Config.comesBack,range=Config.range,consent=approval,knife=tool}
    local ok,returned=LM.sdk.call("rope.change",mode,p.source,p.citizenid,q.source,q.citizenid,options)
    if not ok then return feedback(p,"failed","error") end
    local id=q.citizenid
    escape[id]=nil
    if mode=="tie" then
        if active(q) then
            escape[id]=now()+Config.struggle.after
            feedback(q,"youTied","warning",p,8000)
        end
        feedback(p,"tied","success",q)
        print(p.fullname.." ties up "..q.fullname)
    elseif mode=="struggle" then
        feedback(p,"youFree","success")
        for _,peer in LM.players.nearbyPlayers(p.source,Config.range*2) do feedback(peer,"gotFree","warning",p) end
        print(p.fullname.." gets out of the rope")
    else
        feedback(p,"untied","success",q)
        feedback(q,"youUntied","success",p)
        print(p.fullname.." unties "..q.fullname)
        if returned then feedback(p,"ropeBack") end
    end
end
local function interact(p,q,release)
    local action,duration,caption="tie",Config.ms,"tying"
    local consent,tool
    if release then
        action,duration,caption="untie",Config.untieMs,"untying"
        for _,key in Config.knives do
            if LM.inventory.hasItem(p,key) then
                tool=key
                action,duration,caption="cut",Config.cutMs,"cutting"
                break
            end
        end
    elseif q.metadata.isDead then
        consent=false
    else
        if not LM.events.cooldown(p.source,"ask",Config.pause) or not LM.events.cooldown(q.source,"asked",Config.askedPause) then
            return feedback(p,"slowDown","warning")
        end
        feedback(p,"asked",nil,q)
        local prompt={title=text("askTitle"),fields={},timeout=Config.askSeconds,text=text("askText",{name=p.fullname})}
        consent=LM.ui.input(q,prompt)~=nil
        if not consent then return feedback(p,"refused","warning",q) end
        if not allowed(p,q,false) then return end
    end
    if not LM.ui.progress(p,{ms=duration,label=text(caption,{name=q.fullname})}) then
        return feedback(p,"stopped","warning")
    end
    if not allowed(p,q,release) then return end
    if tool and not LM.inventory.hasItem(p,tool) then return feedback(p,"failed","error") end
    if consent==false and not q.metadata.isDead then return feedback(p,"refused","warning",q) end
    commit(p,q,action,consent,tool)
end
local function begin(p,release,explicit)
    if not release then
        local reason=actorError(p)
        if reason then return feedback(p,reason,"error") end
    end
    if not LM.events.cooldown(p.source,"open",0.5) then return end
    if explicit==p then return feedback(p,"unable","error") end
    local q=explicit or selectTarget(p,release)
    if not q or not allowed(p,q,release) then return end
    local id=q.citizenid
    if locks[id] then return feedback(p,"busy","warning",q) end
    locks[id]=true
    local ok,problem=pcall(interact,p,q,release)
    locks[id]=nil
    if not ok then error(problem,0) end
end
local function eligible(p)
    local state=p.metadata.cuffed
    if state~="rope" then feedback(p,if state then "yourHandcuffs" else "youNotTied","warning")
    elseif p.metadata.isDead then feedback(p,"unable","warning")
    else return true end
    return false
end
local function struggle(ctx)
    local p=ctx.player
    local key,rule=p.citizenid,Config.struggle
    if not eligible(p) or pending[key] then return end
    local time=now()
    local due=escape[key] or time+rule.after
    escape[key]=due
    if time<due then
        return LM.ui.notify(p,text("wait",{seconds=math.ceil(due-time)}),"warning")
    end
    local retry=time+rule.ms/1000+rule.every
    escape[key],pending[key]=retry,true
    for _,peer in LM.players.nearbyPlayers(p.source,Config.range*2) do feedback(peer,"struggles","warning",p) end
    local ok,done=pcall(LM.ui.progress,p,{ms=rule.ms,label=text("struggling")})
    pending[key]=nil
    if not ok then error(done,0) end
    if not active(p) or (p.metadata.cuffed=="rope" and retry~=escape[key]) then return end
    if not done then return feedback(p,"stopped","warning") end
    if not eligible(p) then return end
    if math.random()<rule.chance then commit(p,p,"struggle") else feedback(p,"holds","warning") end
end
LM.events.on("playerLoaded",function(p)
    if p.metadata.cuffed=="rope" then escape[p.citizenid]=now()+Config.struggle.after end
end)
LM.events.on("playerUnloaded",function(p) escape[p.citizenid]=nil end)
LM.registry.registerUsableItem(Config.item,function(p) begin(p,false) end)
-- The same on somebody they look at, while leonidamp_spotlight runs. Untying is a line of its own there.
local function glance()
    pcall(call,"leonidamp_spotlight","add",{
        id="tie",kind="player",distance=2.5,title=text("tieThem"),
        options={{id="tie",label=text("tieThem"),icon="rope",when=function(source,e)
            local p,q=LM.player(source),LM.player(e.what.player)
            return p~=nil and q~=nil and not q.metadata.cuffed and not actorError(p) and LM.inventory.hasItem(p,Config.item)==true
        end}},
        handler=function(source,e)
            local p,q=LM.player(source),LM.player(e.what.player)
            if p and q then LM.events.thread(begin,p,false,q) end
        end
    })
end
LM.events.on("ready",glance)
LM.lifecycle.listen("leonidamp:spotlight:ready",glance)
LM.events.registerCommand("untie",{playersOnly=true,help=function()return text("helpUntie")end,
    args={{name="player",type="player",optional=true}}},function(ctx,args) begin(ctx.player,true,args.player) end)
LM.events.registerCommand("struggle",{playersOnly=true,help=function()return text("helpStruggle")end},struggle)
