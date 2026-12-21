local cfg=Config
local function lang()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(lang,cfg.text.en)
local function label(group,id)return (lang()[group] or {})[id] or cfg.text.en[group][id] or id end
local order={"top","jacket","whole","legs","shoes","hat","eyes","face","wrist","neck"}
local exclusive={whole={"top","legs"},legs={"whole"},top={"whole"}}
local prices={}
for category,key in {jacket="jacket",top="top",dress="whole",legs="legs",shoes="shoes",gloves="wrist",hat="hat",glasses="eyes",mask="face",neck="neck",piercing="neck",watch="wrist",bracelet="wrist",ring="wrist"}do
 prices[category]=cfg.prices[key] or 0
end
local catalogs={}
for id,sections in Clothes do
 local catalog={owner={},groups={}}
 catalogs[id]=catalog
 for key,collection in sections do
  local models={}
  catalog.groups[key]=models
  for _,family in collection do
   for index,variants in family do
    if index==1 then continue end
    local colors=variants:split(" ")
    table.insert(models,{category=family[1],index=index-1,colors=colors})
    for _,hash in colors do catalog.owner[hash]=key end
   end
  end
 end
end
local function body(p)return p.sex=="f" and "f" or "m" end
local function compatible(p)
 local function normalize(hash)return (hash:lower():gsub("^0+",""))end
 return type(p.model)=="string" and normalize(p.model)==normalize(cfg.bodies[body(p)])
end
local function saved(p)
 local map=catalogs[body(p)].owner
 local data=p:getMeta("clothes")
 local valid={}
 if type(data)=="table" then
  for key,id in data do if map[id]==key then valid[key]=id end end
 end
 return valid
end
local function render(p,look,reset)
 if not p.source or not compatible(p)then return end
 local parts={}
 for _,key in order do if look[key]then table.insert(parts,look[key])end end
 LM.network.send(p.source,"leonidamp_clothing:wear",cfg.bodies[body(p)],parts,reset)
end
local function nearby(session)
 local p=session.user
 local actor=p.source and player(p.source)
 return actor and actor.pos and type(actor.car)~="table" and not (p.metadata.cuffed or p.metadata.isDead)
  and LM.sdk.distance(actor.pos,session.shop)<=cfg.reach
end
local function preview(session,key,id)
 local look=session.look
 local reset=id==nil
 look[key]=id
 if id then
  for _,other in exclusive[key] or {} do
   if look[other]then reset=true look[other]=nil end
  end
 end
 render(session.user,look,reset)
end
local function quote(s)
 local total,dirty=0,false
 for _,key in order do
  if s.look[key]==s.original[key]then continue end
  dirty=true
  if s.look[key] then total+=cfg.prices[key] or 0 end
 end
 return dirty,total
end
local function colors(s,key,title,options)
 local selection=table.find(options,s.look[key]) or 1
 while nearby(s)do
  local rows={}
  for n,id in options do rows[n]={label=tr("colour",{n=n}),value=n,icon=s.look[key]==id and "check" or nil}end
  selection=s.user:menu({items=rows,title=title,at=selection,subtitle=tr("tryHint")})
  if not selection or not options[selection]then return end
  preview(s,key,options[selection])
 end
end
local function fitting(s,key)
 local models=s.groups[key]
 local position
 while nearby(s)do
  local rows={}
  if s.look[key] then rows[1]={value="off",icon="cross",label=tr("takeOff")}end
  local offset=#rows
  for i,model in models do
   local inUse=table.find(model.colors,s.look[key])
   if inUse and not position then position=i+offset end
   local count=#model.colors
   rows[offset+i]={value=i,label=tr("style",{type=label("types",model.category),n=model.index}),
    icon=inUse and "check" or nil,right=count>1 and tr("colours",{n=count}) or nil}
  end
  local selected=s.user:menu({at=position or 1,title=label("slots",key),subtitle=LM.currency(cfg.prices[key] or 0),items=rows})
  if not selected or not nearby(s)then return end
  if selected=="off" then preview(s,key,nil)position=nil continue end
  local variants=models[selected].colors
  if not table.find(variants,s.look[key])then preview(s,key,variants[1])end
  if #variants>1 then colors(s,key,rows[selected+offset].label,variants)end
  position=selected+(s.look[key] and 1 or 0)
 end
end
local function checkout(s,cost)
 local p=s.user
 if cost>0 then
  local options={}
  for i,k in cfg.accounts do
   options[i]={label=tr(k).." ("..LM.currency(p:getMoney(k))..")",value=k}
  end
  local field={type="select",name="account",required=true,options=options,default=options[1].value,label=tr("payWith")}
  local answer=p:input({title=tr("pay",{price=LM.currency(cost)}),fields={field}})
  if not answer or not table.find(cfg.accounts,answer.account) or not nearby(s) then return false end
  local paid,err=p:removeMoney(answer.account,cost,tr("reason"))
  if not paid then p:notify(tr(err=="not_enough_money" and "poor" or "failed"),"error")return false end
 end
 local ok,err=p:setMeta("clothes",next(s.look) and s.look or nil)
 if ok then p:notify(tr("bought"),"success")return true end
 print("Clothing save failed for "..p.citizenid.." "..tostring(err))
 if cost>0 then p:addMoney("bank",cost,tr("refund"))end
 p:notify(tr("failed"),"error")
 return false
end
local function visit(p,place)
 local ok,handled=pcall(call,"leonidamp_character","shop",p.source,table.clone(prices))
 if ok and handled~=nil then
  if handled==false then p:notify(tr("failed"),"error")end
  return
 end
 local s={user=p,shop=place,groups=catalogs[body(p)].groups}
 if not compatible(p)then
  if not p:confirm(tr("bodyTitle"),tr("bodyText")) or not nearby(s)then return end
  if not p:setModel(cfg.bodies[body(p)])then return p:notify(tr("failed"),"error")end
  LM.events.wait(1500)
 end
 s.original=saved(p)
 s.look=table.clone(s.original)
 while nearby(s)do
  local dirty,total=quote(s)
  local rows={}
  if dirty then
   rows[1]={value="pay",icon="check",label=total>0 and tr("pay",{price=LM.currency(total)}) or tr("keep")}
   rows[2]={value="undo",icon="cross",label=tr("undo")}
  end
  for _,key in order do
   if s.groups[key] then
    table.insert(rows,{label=label("slots",key),value=key,right=s.look[key] and tr("worn") or LM.currency(cfg.prices[key] or 0)})
   end
  end
  local balances={cash=LM.currency(p:getMoney("cash")),bank=LM.currency(p:getMoney("bank"))}
  local action=p:menu({items=rows,at=1,title=place.label,subtitle=tr("purse",balances)})
  if not action then break end
  if action=="undo" then s.look=table.clone(s.original)render(p,s.look,true)
  elseif action=="pay" and dirty then
   if nearby(s) and checkout(s,total) then return end
  elseif s.groups[action] then fitting(s,action)end
 end
 if quote(s) then
  render(p,s.original,true)
  if p.source then p:notify(tr("putBack"),"info")end
 end
end
local support,busy={},{}
LM.registry.registerPlaceType("clothing",{
 label=function()return tr("shop")end,prompt=function()return tr("shopPrompt")end,
 group="clothes",need=true,radius=2,ped="s_f_x_aa_shopkeeperclothingmid_00",icon="blip_store_clothes"
},function(p,shop)
 local id=p.source
 if not support[id] then return p:notify(tr("old"),"warning")end
 if busy[id]then return end
 busy[id]=true
 local ok,err=pcall(visit,p,shop)
 busy[id]=nil
 if not ok then error(err,0)end
end)
local function restore(p)render(p,saved(p),false)end
LM.network.listen("leonidamp_clothing:hello",function(id,capable)
 support[id]=capable==true
 local p=LM.players.getPlayer(id)
 if p and LM.events.cooldown(id,"clothes",1)then restore(p)end
end)
LM.events.on("playerLoaded",restore)
LM.events.on("playerUnloaded",function(_,_,id)
 busy[id]=nil
 LM.network.send(id,"leonidamp_clothing:wear","",{},false)
end)
LM.lifecycle.listen("player_left",function(u)busy[u.id]=nil support[u.id]=nil end)
