local spec=Config.dispatch
local tr=Jobs.say
local function broadcast(p,key,text)
 local heard=false
 for _,unit in LM.players.getPlayers()do
  if not unit.job.onDuty or not table.find(spec[key],unit.job.type)then continue end
  if key=="down" and unit==p then continue end
  local data={where=Jobs.where(unit,p)}
  if key=="call" then data.name=p.fullname data.id=p.source data.text=text end
  local body=tr(key,data)
  unit:notify(body,"warning",spec.ms)
  LM.network.send(unit.source,"chat:add",{text=body,kind="system"})
  heard=true
 end
 return heard
end
local function request(p,raw)
 if not LM.events.cooldown(p.source,"call",spec.pause)then return p:notify(tr("slowDown"),"warning")end
 local body=LM.lib.trim((raw:gsub("%c"," ")))
 if (utf8.len(body) or math.huge)>spec.length then return p:notify(tr("tooLong",{max=spec.length}),"error")end
 local delivered=broadcast(p,"call",body)
 p:notify(tr(delivered and "callSent" or "callNobody"),delivered and "success" or "warning")
end
LM.events.on("playerDown",function(p)
 if LM.events.cooldown(p.source,"down",spec.pause)then broadcast(p,"down")end
end)
Jobs.command(spec.command,"helpCall",function(p,_,args)request(p,args.text)end,{{type="text",name="text"}})
LM.lifecycle.listen("leonidamp:phone:dispatch",function(src,id,text)
 local p=LM.players.getPlayer(src)
 if type(text)~="string" or text=="" or not p or id~=p.citizenid then return end
 if not p.metadata.isDead and not p.metadata.cuffed and p:hasItem("phone")then LM.events.thread(request,p,text)end
end)
