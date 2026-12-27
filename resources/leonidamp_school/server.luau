local cfg=Config
local function language()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(language,cfg.text.en)
local function title(key)return (language().licences or {})[key] or cfg.text.en.licences[key] or key end
local function valid(p)
 return p.source and LM.players.getPlayer(p.source)==p and not (p.metadata.isDead or p.metadata.cuffed)
end
local function copy(value)return type(value)=="table" and table.clone(value) or {} end
local function history(p)
 local data=copy(p:getMeta("school"))
 data.testAt=copy(data.testAt)
 return data
end
local function delay(at,pause)
 local remaining=(tonumber(at) or 0)+pause-os.time()
 if remaining>0 then return tr("later",{minutes=math.ceil(remaining/60)})end
end
local function purchase(p,site,name,price,memo)
 if price<=0 then return cfg.accounts[1]end
 local rows={}
 for i,wallet in cfg.accounts do
  local balance=p:getMoney(wallet)
  rows[i]={value=wallet,label=tr(wallet),disabled=balance<price,right=LM.currency(balance)}
 end
 local key=p:menu({title=name,items=rows,subtitle=LM.currency(price)})
 if not key then return nil,true end
 if not valid(p) or not p:isNear(site,6) or not table.find(cfg.accounts,key) then return nil end
 if not LM.discord.at(p,site) then return nil end
 if p:removeMoney(key,price,tr(memo))then return key end
 p:notify(tr("noMoney"),"error")
 return nil
end
local function refund(p,wallet,cost)
 if cost>0 and not p:addMoney(wallet,cost,tr("reasonTest"))then
  print("Driving exam refund due "..p.citizenid.." "..wallet.." "..cost)
 end
end
local function randomize(source)
 local list=table.clone(source)
 local n=#list
 while n>1 do
  local k=math.random(n)
  list[k],list[n]=list[n],list[k]
  n-=1
 end
 return list
end
local busy,pages,waiters,blind={},{},{},{}
local seq=0
-- The result stays with them, as a letter in their phone (leonidamp_phone).
local function letter(p,subject,body,app)
 pcall(call,"leonidamp_phone","mail",p.citizenid,{from=tr("place"),subject=subject,body=body,actions=app and {{label=subject,app=app}} or nil})
end
local function send(id,event,...)LM.network.send(id,"leonidamp_school:"..event,...)end
local function receive(event,fn)LM.network.listen("leonidamp_school:"..event,fn)end
local function resume(id,value)
 local request=waiters[id]
 if request then waiters[id]=nil request.complete(value)end
end
local function waitFor(id,token,limit,duration)
 return LM.events.await(function(resolve)
  local pending={token=token,count=limit,complete=resolve}
  waiters[id]=pending
  LM.lifecycle.after(duration*1000,function()if waiters[id]==pending then resume(id,nil)end end)
 end)
end
receive("page",function(id)pages[id]=true end)
receive("leave",function(id)resume(id,"leave")end)
receive("answer",function(id,token,index)
 local r=waiters[id]
 if r and r.token==token and type(index)=="number" and index%1==0 and index>=1 and index<=r.count then resume(id,index)end
end)
local function question(p,item,n,count,tablet)
 local rows={}
 for i=2,#item do table.insert(rows,{label=item[i],value=i})end
 rows=randomize(rows)
 local label=tr("question",{count=count,n=n})
 if not tablet then
  local selection=p:menu({title=label,subtitle=item[1],items=rows,back=false,reach=10,timeout=cfg.theory.seconds})
  return selection==2
 end
 local answers,correct={},nil
 for i,row in rows do
  answers[i]=row.label
  if row.value==2 then correct=i end
 end
 seq+=1
 local token,id=tostring(seq),p.source
 local words={title=tr("theory"),count=label,leave=tr("giveUp")}
 send(id,"tablet",{question={text=item[1],id=token,n=n,count=count,words=words,seconds=cfg.theory.seconds,answers=answers,picture=item.picture}})
 local answer=waitFor(id,token,#answers,cfg.theory.seconds+1)
 if answer=="leave" or not p.source then return nil end
 send(id,"tablet",{verdict={right=correct,chosen=answer or 0}})
 local ok=answer==correct
 if waitFor(id,token.."r",0,ok and 1.4 or 3.2)=="leave" then return nil end
 return ok
end
local function quiz(p,site)
 local spec=cfg.theory
 local account,back=purchase(p,site,tr("theory"),spec.price,"reasonTheory")
 if not account then return back end
 local list=randomize(Questions[LM.locale(cfg.locale)] or Questions.en)
 local count=math.min(#list,spec.questions)
 local passedAt=math.min(count,spec.right)
 local tablet=pages[p.source]
 local score,review=0,{}
 for i=1,count do
  local q=list[i]
  local correct=question(p,q,i,count,tablet)
  if correct==nil or not valid(p) or not p:isNear(site,10)then
   if tablet then
    score=0
    if p.source then send(p.source,"tablet",false)end
   end
   if p.source then p:notify(tr("leftEarly"),"warning")end
   break
  end
  if correct then score+=1 else table.insert(review,{q[1],q[2]})end
  if not tablet then
   if correct then p:notify(tr("right"),"success",2500)
   else p:notify(tr("wrong",{answer=q[2]}),"error",6000)end
  end
 end
 local success=score>=passedAt
 local data=history(p)
 if success then data.theory=true else data.theoryAt=os.time()end
 p:setMeta("school",data)
 if not p.source then return end
 local verdict=tr(success and "theoryPassed" or "theoryFailed",{count=count,need=passedAt,right=score})
 local notes={verdict}
 for _,row in review do table.insert(notes,row[1].."\n"..row[2])end
 letter(p,tr("theory"),table.concat(notes,"\n\n"))
 if tablet and valid(p) and p:isNear(site,10)then
  local words={title=tr("theory"),verdict=verdict,review=tr("review"),perfect=tr("perfect"),done=tr("done")}
  send(p.source,"tablet",{result={passed=success,right=score,count=count,wrong=review,words=words}})
 else p:notify(verdict,success and "success" or "error",8000)end
end
local running,parked={},{}
local rules=cfg.test
local function course(id,site)
 local route={}
 for _,spot in LM.registry.getPlaces("driving_check") or {}do
  local opts=spot.data
  if opts.only~=nil and opts.only~=id or opts.school~=nil and opts.school~=site.name then continue end
  table.insert(route,{step=tonumber(opts.step) or spot.id,x=spot.x,y=spot.y,z=spot.z,limit=tonumber(opts.limit)})
 end
 table.sort(route,function(a,b)return a.step<b.step end)
 return route
end
local function guide(run)
 local s=run.path[run.index]
 if run.user.source then
  local label=run.index==#run.path and tr("place") or tr("check").." "..run.index
  send(run.user.source,"spot",{x=s.x,y=s.y,z=s.z,label=label})
 end
end
local function release(vehicle,untilTime)
 if not parked[vehicle] then return end
 local wait=false
 for _,u in players()do
  if type(u.car)=="table" and u.car.object==vehicle then send(u.id,"out",vehicle)wait=true end
 end
 local ms=math.ceil((untilTime-now())*1000)
 if wait and ms>0 then
  LM.lifecycle.after(math.clamp(ms,1,500),function()release(vehicle,untilTime)end)
 else parked[vehicle]=nil remove_object(vehicle)end
end
local function finish(run,errorKey)
 local p,id=run.user,run.spec.id
 if running[p.citizenid]~=run then return end
 running[p.citizenid]=nil
 if p.source then send(p.source,"test",false)end
 local vehicle=run.vehicle
 parked[vehicle]=true
 LM.lifecycle.after(1000*(errorKey and (tonumber(rules.leave) or 3) or 8),function()
  release(vehicle,now()+(tonumber(rules.out) or 10))
 end)
 if errorKey then
  if not p.source then return end
  LM.events.thread(function()
   local data=history(p)
   data.testAt[id]=os.time()
   p:setMeta("school",data)
  end)
  return p:notify(tr(errorKey),"error",8000)
 end
 LM.events.thread(function()
  local permits=copy(p:getMeta("licences"))
  permits[id]=true
  if p:setMeta("licences",permits)then p:notify(tr("testPassed",{licence=title(id)}),"success",10000)
   letter(p,title(id),tr("testPassed",{licence=title(id)}),"identity")
  else refund(p,run.wallet,run.spec.price)p:notify(tr("notSaved"),"error")end
 end)
end
local function strike(run,key,details)
 local t=now()
 if t<(run.nextWarning[key] or -100)then return end
 run.nextWarning[key]=t+rules.again
 run.errors+=1
 local params=details or {}
 params.n=run.errors
 params.faults=rules.faults
 run.user:notify(tr(key,params),"warning",6000)
 if run.errors>=rules.faults then finish(run,"failedFaults")end
end
local function checkSpeed(run,pos,t)
 local prev=run.sample
 run.sample={point=pos,time=t}
 if not prev or t<=prev.time then return true end
 local speed=LM.sdk.distance(pos,prev.point)/(t-prev.time)*3.6
 if speed>600 then return false end
 if speed<=run.speed+rules.margin then run.since=nil return true end
 run.since=run.since or prev.time
 if t-run.since>=rules.grace then
  run.since=nil
  strike(run,"fast",{speed=math.floor(speed),limit=run.speed})
 end
 return running[run.user.citizenid]==run
end
local function tick(run)
 local p,t=run.user,now()
 local u=p.source and player(p.source)
 if not u or not u.pos or p.metadata.isDead then return finish(run,"failedDown")end
 if t>run.deadline then return finish(run,"failedTime")end
 if type(car_model)=="function" and not car_model(run.vehicle)then return finish(run,"failedWreck")end
 if type(u.car)~="table" or u.car.object~=run.vehicle or u.car.driver~=true then
  run.sample,run.since=nil,nil
  if not run.away then
   run.away=t
   if run.started then p:notify(tr("getBack",{seconds=rules.away}),"warning")end
  end
  if t-run.away>rules.away+(run.started and 0 or 30)then finish(run,"failedAway")end
  return
 end
 run.away=nil
 run.started=true
 if not checkSpeed(run,u.pos,t)then return end
 local dest=run.path[run.index]
 if LM.sdk.distance(u.pos,dest)>cfg.reach then return end
 if run.index==#run.path then return finish(run,nil)end
 run.speed=dest.limit or run.speed
 run.index+=1
 if run.index==#run.path then p:notify(tr("back"),"info",8000)
 else p:notify(tr("next",{n=run.index,count=#run.path-1,limit=run.speed}),"info",6000)end
 guide(run)
end
LM.lifecycle.every(500,function()for _,run in table.clone(running)do tick(run)end end)
local function road(p,site,spec)
 local path=course(spec.id,site)
 if #path==0 then return p:notify(tr("noRoute"),"warning")end
 local wallet,back=purchase(p,site,title(spec.id),spec.price,"reasonTest")
 if not wallet then return back end
 local launch={handoff=true}
 local start,distance=site,200
 for _,point in LM.registry.getPlaces("driving_start") or {}do
  local d=LM.sdk.distance(point,site)
  if d<distance then
   start,distance=point,d
   launch.at={point.x,point.y,point.z}
   launch.heading=point.heading
  end
 end
 local object=spawn_car(p.source,spec.model,launch)
 if not object then refund(p,wallet,spec.price)return p:notify(tr("noCar"),"error")end
 table.insert(path,{x=start.x,y=start.y,z=start.z})
 local run={user=p,vehicle=object,spec=spec,wallet=wallet,path=path,index=1,speed=spec.limit,
  deadline=now()+60*rules.minutes,nextWarning={},errors=0}
 running[p.citizenid]=run
 send(p.source,"test",object,rules.dent)
 guide(run)
 p:notify(tr("getIn",{limit=spec.limit,faults=rules.faults}),"info",10000)
 if blind[p.source]then p:notify(tr("noMarks"),"warning")end
end
receive("knock",function(id)
 local p=LM.players.getPlayer(id)
 local run=p and running[p.citizenid]
 if run and run.started then strike(run,"knock")end
end)
receive("hello",function(id,can)blind[id]=can~=true or nil end)
LM.lifecycle.listen("player_left",function(actor)
 pages[actor.id],blind[actor.id]=nil,nil
 resume(actor.id,"leave")
end)
LM.events.on("playerUnloaded",function(p)
 local id=p.citizenid
 if running[id]then finish(running[id],"failedDown")end
 busy[id]=nil
end)
LM.events.on("playerUnloaded",function(_,_,id)resume(id,"leave")end)
LM.lifecycle.listen("resource_stopping",function()
 for _,run in running do
  if run.user.source then send(run.user.source,"test",false)end
  parked[run.vehicle]=true
 end
 for object in parked do release(object,now())end
end)
local function waypoint(kind,label,fields)
 LM.registry.registerPlaceType(kind,{label=function()return tr(label)end,group="school",hidden=true,next="driving_check",fields=fields},function()end)
end
waypoint("driving_check","check",{step="its turn on the way: 1, 2, 3...",limit="km/h from here on",only="for one licence: driver, bike or truck",school="for one school: the name of its place"})
waypoint("driving_start","start")
local function desk(p,site)
 local data=history(p)
 local held=copy(p:getMeta("licences"))
 local theory=cfg.theory
 local pause=delay(data.theoryAt,theory.pause)
 local rows={{label=tr("theory"),icon="id",value="theory",disabled=data.theory==true or pause~=nil,
  right=data.theory and tr("passed") or pause or LM.currency(theory.price),
  description=tr("theoryHelp",{count=theory.questions,right=theory.right})}}
 local enabled={}
 if not rows[1].disabled then enabled.theory=true end
 for _,v in cfg.licences do
  local id=v.id
  local reason=held[id]==true and tr("held") or not data.theory and tr("first") or delay(data.testAt[id],rules.pause)
  if not reason and #course(id,site)==0 then reason=tr("noRoute")end
  table.insert(rows,{label=title(id),icon=v.icon,value=v,disabled=reason~=nil,description=reason,right=not reason and LM.currency(v.price) or nil})
  if not reason then enabled[v]=true end
 end
 while true do
  local key=p:menu({title=site.label,items=rows})
  if not enabled[key] or not valid(p) or not p:isNear(site,6) or not LM.discord.at(p,site)then return end
  local back
  if key=="theory" then back=quiz(p,site)else back=road(p,site,key)end
  if back~=true then return end
 end
end
LM.registry.registerPlaceType("driving_school",{group="school",need=true,next="driving_start",
 label=function()return tr("place")end,prompt=function()return tr("prompt")end},function(p,site)
 local id=p.citizenid
 if not valid(p)then return p:notify(tr("unable"),"error")end
 if busy[id] or running[id]then return p:notify(tr("busy"),"warning")end
 busy[id]=true
 local ok,err=pcall(desk,p,site)
 busy[id]=nil
 if not ok then error(err,0)end
end)
LM.events.registerCommand("stoptest",{playersOnly=true,help=function()return tr("help")end},function(ctx)
 local run=running[ctx.player.citizenid]
 if run then finish(run,"gaveUp")else ctx.player:notify(tr("noTest"),"info")end
end)
