local cfg=Config
local function language()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(language,cfg.text.en)
local replies,roles,permissions,modes,pending,waiting={},{},{},{},{},{}
local function deliver(id,data)LM.network.send(id,"chat:add",data)end
local function system(id,k,args)deliver(id,{kind="system",text=tr(k,args)})end
local function normalize(value)return LM.lib.trim((value:gsub("%c"," ")))end
local function message(p,raw)
 if not LM.events.cooldown(p.source,"chat",cfg.pause)then system(p.source,"slowDown")return end
 if type(raw)~="string"then return end
 if #raw<=4*cfg.length then
  local clean=normalize(raw)
  if clean=="" then return end
  if (utf8.len(clean) or math.huge)<=cfg.length then return clean end
 end
 system(p.source,"tooLong",{max=cfg.length})
end
local function publish(p,raw,channel,recipient)
 if recipient==p then return system(p.source,"yourself")end
 local text=message(p,raw)
 if not text then return end
 local packet={author_id=p.source,author=p.fullname,text=text,kind=channel}
 if recipient then
  deliver(recipient.source,packet)
  deliver(p.source,{kind="whisper",text=text,to=recipient.fullname})
  replies[recipient.source]=p.citizenid
  channel="to #"..recipient.source
 elseif channel=="ooc" then
  local role=cfg.tags and LM.sdk.shared.groups[p.group]
  if role and role.level>1 then packet.tag={text=role.label,color={255,147,178}}end
  packet.kind="say"
  deliver(-1,packet)
 else
  deliver(p.source,packet)
  for _,other in LM.players.nearbyPlayers(p.source,cfg.range)do
   if p~=other then deliver(other.source,packet)end
  end
 end
 if cfg.log then print("["..channel.."] #"..p.source.." "..p.fullname..": "..text)end
end
LM.network.listen("leonidamp_chat:say",function(id,raw)
 local p=LM.players.getPlayer(id)
 if p then publish(p,raw,cfg.plain=="ooc" and "ooc" or "near")
 elseif LM.events.cooldown(id,"chat",2)then system(id,"choose")end
end)
local function register(name,help,options,handler)
 options.help=function()return tr(help)end
 LM.events.registerCommand(name,options,handler)
end
local function arguments(target)
 local args={{type="text",name="text",max=cfg.length*4}}
 if target then table.insert(args,1,{type="player",name="player"})end
 return args
end
for _,key in {"me","do","ooc"}do
 local help={me="helpMe",["do"]="helpDo",ooc="helpOoc"}
 register(key,help[key],{playersOnly=true,args=arguments()},function(ctx,args)publish(ctx.player,args.text,key)end)
end
register("w","helpWhisper",{playersOnly=true,args=arguments(true)},function(ctx,args)
 publish(ctx.player,args.text,"whisper",args.player)
end)
register("r","helpReply",{playersOnly=true,args=arguments()},function(ctx,args)
 local id=replies[ctx.source]
 if not id then return system(ctx.source,"nobody")end
 local p=LM.players.getPlayerByCitizenId(id)
 if not p then return system(ctx.source,"gone")end
 publish(ctx.player,args.text,"whisper",p)
end)
register("players","helpPlayers",{},function(ctx)
 local ids,labels={},{}
 for _,p in LM.players.getPlayers()do
  table.insert(ids,p.source)
  labels[p.source]="#"..p.source.." "..p.fullname
 end
 table.sort(ids)
 local names={}
 for i,id in ids do names[i]=labels[id]end
 ctx.reply(tr("online",{count=#ids,list=table.concat(names,", ")}))
end)
register("say","helpSay",{permission="command.broadcast",args=arguments()},function(ctx,args)
 deliver(-1,{kind="server",text=normalize(args.text)})
 if cfg.log then print("[say] "..(ctx.player and ctx.player.fullname or "console")..": "..args.text)end
end)
if cfg.joinLeave then
 LM.events.on("playerLoaded",function(p)system(-1,"joined",{name=p.fullname})end)
 LM.events.on("playerUnloaded",function(p)system(-1,"left",{name=p.fullname})end)
end
LM.lifecycle.listen("leonidamp:command",function(name,permission,rank)
 permissions[name]={right=permission,rank=rank}
end)
local function allowed(id,cmd)
 if roles[id]then return true end
 if cmd.restricted then return false end
 local rule=permissions[cmd.name]
 if not rule or not (rule.right or rule.rank)then return true end
 local p=LM.players.getPlayer(id)
 return p and (rule.right and p:can(rule.right) or rule.rank and p:isAtLeast(rule.rank))
end
local function suggest(id)
 roles[id]=is_admin(id)
 local choices={}
 for _,cmd in commands()do
  if allowed(id,cmd)then table.insert(choices,{name=cmd.name,details=cmd.details,usage=cmd.usage,help=cmd.help})end
 end
 LM.network.send(id,"chat:suggestions",choices)
end
-- Their game hears of a menu that opens, not of the player's own answer to it: the chat there waits for that to show its lines.
LM.network.listen("leonidamp:ui:result",function(id,which)
 if type(which)=="string" and #which<=64 then LM.network.send(id,"leonidamp_chat:answered",which)end
end)
LM.network.listen("leonidamp_chat:hello",function(id)
 if not LM.sdk.isReady or not LM.events.cooldown(id,"hello",1)then return end
 local words={clear=tr("helpClear"),help=tr("helpHelp"),commands=tr("commands"),unknown=tr("unknown")}
 LM.network.send(id,"leonidamp_chat:init",{words=words,fadeSeconds=cfg.fadeSeconds,locale=language().page or cfg.text.en.page,theme=LM.sdk.shared.config.theme})
 suggest(id)
end)
LM.events.on("playerLoaded",function(p)suggest(p.source)end)
LM.events.on("playerUpdated",function(p,field)if field=="group"then suggest(p.source)end end)
local signature=""
local release -- below, with story mode
LM.lifecycle.every(3000,function()
 if next(waiting)then release()end
 local ids={}
 for _,cmd in commands()do table.insert(ids,cmd.name)end
 table.sort(ids)
 local nextKey=table.concat(ids," ")
 for id,old in roles do if nextKey~=signature or old~=is_admin(id)then suggest(id)end end
 signature=nextKey
end)
local function cancel(id)
 if pending[id] then clear_timer(pending[id])pending[id]=nil end
end
local function storyZone(id,zone)return zone==1 or zone==1000+id end
-- A character in play waits under the same rules as /logout. Selection has its own zone.
local function held(id)
 local result=LM.core.getLeaveReason and LM.core.getLeaveReason(id)
 -- A rolling upgrade can leave the bridge on the previous version.
 if type(result)~="table" then
  local direct,why=call("leonidamp_core","getLeaveReason",id)
  -- Only a missing export means an older core. Wait through outages and retry.
  if direct==nil and why~="leonidamp_core provides no getLeaveReason" then return true end
  result=direct
 end
 if result~=nil then
  if type(result)~="table" then return true end
  return result.reason~="ok" and result.reason~="inactive_character"
 end
 -- Older cores only expose arrest and death through the SDK.
 local p=LM.players.getPlayer(id)
 local state=p and p.metadata
 return state~=nil and (state.isDead or state.cuffed) and true or false
end
function release()
 for id in table.clone(waiting) do
  local p=player(id)
  if not p or not modes[id] or p.zone~=0 then waiting[id]=nil
  elseif not held(id)then waiting[id]=nil set_zone(id,1)end
 end
end
LM.network.listen("sixm:mode",function(id,story)
 local p=player(id)
 if not p then return end
 cancel(id)
 waiting[id]=nil
 modes[id]=story==true
 if not modes[id]then
  if storyZone(id,p.zone)then set_zone(id,0)end
 elseif p.zone==0 then
  if held(id)then waiting[id]=true else set_zone(id,1)end
 elseif p.zone==1000+id then
  pending[id]=LM.lifecycle.after(10000,function()
   pending[id]=nil
   local actor=player(id)
   if actor and modes[id] and actor.zone==1000+id then set_zone(id,1)end
  end)
 end
end)
LM.network.listen("sixm:scene",function(id,private)
 local p=player(id)
 if not p or modes[id]==false or (modes[id]==nil and not storyZone(id,p.zone))then return end
 cancel(id)
 local zone=private==true and id+1000 or 1
 if storyZone(id,p.zone) and p.zone~=zone then set_zone(id,zone)end
end)
local function reset(actor)
 local id=actor.id
 cancel(id)
 modes[id],roles[id],replies[id],waiting[id]=nil,nil,nil,nil
end
LM.lifecycle.listen("player_left",reset)
LM.lifecycle.listen("player_joined",reset)
LM.lifecycle.listen("resource_started",function()emit("leonidamp:commands")end)
LM.lifecycle.after(3000,function()
 for _,c in commands()do
  if c.resource=="chat" then print("Duplicate chat detected. Set autostart = false in resources/chat/resource.toml and run stop chat.")break end
 end
end)
