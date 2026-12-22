local clients,sessions={},{}
local cfg=Config
local function language()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(language,cfg.text.en)
local function body(key)return key=="f" and "f" or "m" end
local function matches(sex,model)
 local function canonical(value)return (value:lower():gsub("^0+",""))end
 return type(model)=="string" and canonical(model)==canonical(Pieces.model(sex))
end
local function notify(id,key,...)LM.network.send(id,"leonidamp_character:"..key,...)end
local function close(id,...)
 sessions[id]=nil
 LM.network.send(id,"leonidamp:client:alone",false)
 notify(id,"close",...)
end
local function editor(p,new,prices)
 local id=p.source
 if not id or not clients[id] then return false,"old" end
 local sex=body(p.sex)
 if not matches(sex,p.model)then
  local ok,err=p:setModel(Pieces.model(sex))
  if not ok then return false,err end
 end
 if p.source~=id or LM.players.getPlayer(id)~=p then return false,"gone" end
 local dictionary=table.clone(cfg.text.en)
 for key,value in language()do dictionary[key]=value end
 sessions[id]={owner=p.citizenid,prices=prices}
 local details={sex=sex,name=p.firstname.." "..p.lastname,theme=LM.sdk.shared.config.theme,prices=prices,
  words=dictionary,look=Pieces.checked(sex,p:getMeta("look"),cfg.drop),drop=cfg.drop,
  ready=tr(new and "ready" or prices and "leave" or "keep"),leave=not new and tr("leave") or nil}
 LM.network.send(id,"leonidamp:client:alone",true)
 notify(id,"open",details)
 return true
end
local function prepare(p,prices,request)
 local sex=body(p.sex)
 local proposed=Pieces.checked(sex,request,cfg.drop)
 if not prices then return proposed,0 end
 local current=Pieces.checked(sex,p:getMeta("look"),cfg.drop)
 local amount=0
 for _,key in Pieces.garments do
  if proposed[key] and proposed[key]~=current[key]then amount+=prices[key] or 0 end
  current[key]=proposed[key]
 end
 return current,amount
end
local function save(id,request)
 local s=sessions[id]
 local p=LM.players.getPlayer(id)
 if not p or not s or s.busy or s.owner~=p.citizenid or not LM.events.cooldown(id,"face",1)then return end
 local look,total=prepare(p,s.prices,request)
 s.busy=true
 local wallet
 if total>0 then
  for _,key in {"cash","bank"}do
   if p:removeMoney(key,total,tr("bought"))then wallet=key break end
  end
  if not wallet then s.busy=nil return notify(id,"note",tr("poor"))end
 end
 local ok,err=p:setMeta("look",look)
 if not ok then
  print("Appearance save failed "..p.citizenid.." "..tostring(err))
  if wallet then p:addMoney(wallet,total,tr("bought"))end
  s.busy=nil
  if sessions[id]==s then notify(id,"note",tr("failed"))end
 elseif sessions[id]==s then
  close(id,body(p.sex),look)
  p:notify(tr("saved"),"success")
 end
end
LM.network.listen("leonidamp_character:done",function(id,data)LM.events.thread(save,id,data)end)
LM.network.listen("leonidamp_character:leave",function(id)
 local p,s=LM.players.getPlayer(id),sessions[id]
 if s and not s.busy and p and p.citizenid==s.owner and p:getMeta("look")then close(id)end
end)
provide("face",function(key,hash)
 for i,f in Looks[body(key)].faces do if f[1]==hash then return i-1 end end
 return nil
end)
provide("pieces",function(key,model,data)
 local sex=body(key)
 if not matches(sex,model)then return nil end
 return Pieces.list(sex,Pieces.checked(sex,data,cfg.drop))
end)
provide("shop",function(id,prices)
 local p=LM.players.getPlayer(id)
 if not p or not matches(body(p.sex),p.model) or not p:getMeta("look")then return nil end
 local ok=editor(p,false,type(prices)=="table" and prices or {})
 return ok
end)
local function restore(p)
 local id,sex=p.source,body(p.sex)
 if not id or clients[id]==nil then return end
 local ours,saved=matches(sex,p.model),p:getMeta("look")
 if saved then
  if ours then notify(id,"wear",sex,Pieces.checked(sex,saved,cfg.drop))end
 elseif cfg.everyone==true or ours and cfg.onCreate then
  local ok,reason=editor(p,true)
  if not ok and reason=="old" then p:notify(tr("old"),"warning")end
 end
end
LM.network.listen("leonidamp_character:hello",function(id,supported)
 clients[id]=supported==true
 local p=LM.players.getPlayer(id)
 if p and LM.events.cooldown(id,"look",1)then LM.events.thread(restore,p)end
end)
LM.events.on("playerUnloaded",function(_,_,id)close(id)end)
LM.lifecycle.listen("player_left",function(actor)clients[actor.id]=nil sessions[actor.id]=nil end)
LM.events.registerCommand("face",{group="admin",help=function()return tr("command")end,
 args={{type="player",name="player",optional=true}}},function(ctx,args)
 local p=args.player or ctx.player
 if not p then return ctx.reply(tr("failed"))end
 local ok,err=editor(p,false)
 if not ok then ctx.reply(tr(err=="old" and "old" or "failed"))end
end)
