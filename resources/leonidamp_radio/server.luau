-- Channel membership is session-local. Recheck access for every transmission.
local channels = {}
local function label(key, vars)
    local language = Config.text[LM.locale(Config.locale)] or Config.text.en
    return LM.lib.format(language[key] or Config.text.en[key], vars or {})
end
local function display(code)
    return string.format("%.1f", code / 10)
end
local low, high = math.round(Config.min*10), math.round(Config.max*10)
local bounds = {min=display(low), max=display(high)}
local function parse(value)
    local number = value:gsub(",", ".")
    if not number:match("^%d+%.?%d?$") then return nil end
    local prefix = number:match("^%d+")
    if #prefix > 6 then return nil end
    local code = math.round(tonumber(number)*10)
    if low <= code and code <= high then return code end
end
local function allowed(actor, code)
    local public = true
    for _,band in Config.reserved do
        if code < math.round(band.from*10) or code > math.round(band.to*10) then continue end
        public = false
        local job = actor.job
        if Config.onDuty and not job.onDuty then continue end
        if table.find(band.jobs,job.type) or table.find(band.jobs,job.name) then return true end
    end
    return public
end
local function current(actor)
    local code = channels[actor.source]
    if code and LM.inventory.hasItem(actor,Config.item) and allowed(actor,code) then return code end
end
local function blocked(actor)
    local key
    if actor.metadata.cuffed or actor.metadata.isDead then key="unable"
    elseif not LM.inventory.hasItem(actor,Config.item) then key="noRadio" end
    if not key then return false end
    LM.ui.notify(actor,label(key),"error")
    return true
end
local function selectChannel(actor,value)
    if blocked(actor) then return end
    local token = string.lower(LM.lib.trim(value))
    if token == "" or token == "off" then
        channels[actor.source] = nil
        return LM.ui.notify(actor,label("off"))
    end
    local code = parse(token)
    if not code then return LM.ui.notify(actor,label("wrong",bounds),"error") end
    local data = {frequency=display(code)}
    if not allowed(actor,code) then return LM.ui.notify(actor,label("reserved",data),"error") end
    channels[actor.source] = code
    LM.ui.notify(actor,label("on",data),"success")
end

LM.registry.registerUsableItem(Config.item,function(actor)
    local code = current(actor)
    local field = {type="text", name="frequency", max=8, label=label("field",bounds)}
    if code then field.default = display(code) end
    local reply = LM.ui.input(actor,{title=label("title"), fields={field}})
    if reply and actor.source and LM.player(actor.source)==actor then
        selectChannel(actor,reply.frequency or "")
    end
end)

local function transmit(actor,raw)
    if blocked(actor) then return end
    local code = current(actor)
    if not code then return LM.ui.notify(actor,label("isOff"),"error") end
    local body = #raw <= Config.length*4 and LM.lib.trim((raw:gsub("%c"," ")))
    local size = body and utf8.len(body)
    if not size or size>Config.length then
        return LM.ui.notify(actor,label("tooLong",{max=Config.length}),"error")
    end
    if size==0 then return end
    if not LM.events.cooldown(actor.source,"talk",Config.pause) then
        return LM.ui.notify(actor,label("slowDown"),"warning")
    end
    local details = {frequency=display(code),name=actor.fullname}
    local packet = {kind="system",text=body,color={143,214,168},
        author=label(if Config.names then "authorName" else "author",details)..":"}
    local sent = {}
    for _,receiver in LM.players.getPlayers() do
        if current(receiver)~=code then continue end
        sent[receiver.source]=true
        net.emit(receiver.source,"chat:add",packet)
    end
    if Config.aloud>0 then
        local speech = {kind="near",author_id=actor.source,author=actor.fullname,text=body}
        for _,listener in LM.players.nearbyPlayers(actor.source,Config.aloud) do
            if not sent[listener.source] then net.emit(listener.source,"chat:add",speech) end
        end
    end
    if Config.log then print(string.format("[%s] #%d %s: %s",details.frequency,actor.source,actor.fullname,body)) end
end

LM.events.registerCommand("radio",{
    playersOnly=true,help=function()return label("helpRadio") end,
    args={{name="frequency",optional=true,type="string",help="such as 98.5, or off"}},
},function(ctx,params)
    if params.frequency then return selectChannel(ctx.player,params.frequency) end
    local code=current(ctx.player)
    LM.ui.notify(ctx.player,if code then label("on",{frequency=display(code)}) else label("isOff"))
end)
LM.events.registerCommand("rt",{
    playersOnly=true,help=function()return label("helpTalk") end,
    args={{name="text",type="text",max=4*Config.length}},
},function(ctx,params) transmit(ctx.player,params.text) end)
LM.events.on("playerUnloaded",function(_,_,id) channels[id]=nil end)
LM.events.on("playerUpdated",function(actor,field)
    if field~="job" and field~="items" then return end
    local code=channels[actor.source]
    if code and not current(actor) then
        channels[actor.source]=nil
        LM.ui.notify(actor,label("lost",{frequency=display(code)}),"warning")
    end
end)
