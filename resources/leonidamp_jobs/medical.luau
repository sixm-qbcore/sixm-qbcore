local tr=Jobs.say
-- leonidamp_bodycare knows what is hurt: said to whoever helps. Reviving and treating end all of it there.
local function wounds(p,t)
 local ok,body=pcall(call,"leonidamp_bodycare","wounds",t.source)
 if not ok or type(body)~="table" then return end
 local list={}
 for _,part in {"head","chest","left_arm","right_arm","left_leg","right_leg"} do
  local wound=body[part]
  if wound then
   local name=Jobs.name("parts",part)
   table.insert(list,wound.bleeding and tr("bleeds",{part=name}) or name)
  end
 end
 if #list>0 then p:notify(tr("wounds",{list=table.concat(list,", ")}),"info")end
end
local function treat(p,t,down)
 local rule=down and Config.rescue or Config.treat
 local function selectTool()
  if not Jobs.can(p,"medical",rule.grade,t)then return end
  if (t.metadata.isDead==true)~=down then
   p:notify(tr(down and "notDown" or "isDown",{name=t.fullname}),"warning")
   return
  end
  local labels={}
  for i,item in rule.items do
   if p:hasItem(item.name)then return item end
   labels[i]=Jobs.item(item.name)
  end
  p:notify(tr("needItem",{items=table.concat(labels," / ")}),"error")
 end
 if not selectTool()then return end
 Jobs.lock(p,t,"care",function()
  if t~=p then t:notify(tr("beingHelped",{name=p.fullname}),"info")end
  wounds(p,t)
  if not Jobs.progress(p,t,down and "rescuing" or "treating",rule.ms)then return end
  local tool=selectTool()
  if not tool then return end
  if not tool.keep then
   local ok,err=p:removeItem(tool.name,1)
   if not ok then return p:notify(Jobs.why(err),"error")end
  end
  local method=down and t.revive or t.heal
  local success,why=method(t)
  if success then return p:notify(tr(down and "rescued" or "treated",{name=t.fullname}),"success")end
  if not tool.keep then p:addItem(tool.name,1)end
  p:notify(Jobs.why(why),"error")
 end)
end
local function rescue(p,target)
 if not target then
  local best=math.huge
  for _,candidate in LM.players.nearbyPlayers(p.source,Config.reach)do
   if candidate.metadata.isDead then
    local distance=LM.sdk.distance(p:position(),candidate:position())
    if distance<best then best=distance target=candidate end
   end
  end
 end
 if target then treat(p,target,true)else p:notify(tr("nobodyDown"),"warning")end
end
Jobs.command("rescue","helpRescue",rescue,{{name="player",type="player",optional=true}})
Jobs.command("treat","helpTreat",function(p,t)treat(p,t,false)end)
LM.registry.registerUsableItem("defib",function(p)rescue(p,nil)end)
