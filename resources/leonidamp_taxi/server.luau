local cfg,auto=Config,Config.fares
local function lang()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(lang,cfg.text.en)
local function errorText(err)
 local key=tostring(err)
 local errors=lang().reasons or cfg.text.en.reasons
 return errors[key] or cfg.text.en.reasons[key] or errors.other
end
local tickets,contracts,windows,unmarked={},{},{},{}
local serial=0
local function online(id)return id and LM.players.getPlayerByCitizenId(id)end
local function dispatch(id,key,args,kind)
 local user=online(id)
 if user then user:notify(tr(key,args),kind,8000)end
end
local function eligible(p)
 return p and p.source and LM.players.getPlayer(p.source)==p and not (p.metadata.cuffed or p.metadata.isDead)
end
local function working(p)return p.job.name==cfg.job and p.job.onDuty==true end
local function vehicle(p,driver)
 local info=p.source and player(p.source)
 local car=info and info.car
 if type(car)=="table" and (not driver or car.driver==true)then return car.object end
 return nil
end
local function direction(p,point)
 local pos=p:position()
 if not pos then return tr("unknown")end
 local angle=math.deg(math.atan2(point.x-pos.x,point.y-pos.y))
 local names=lang().directions or cfg.text.en.directions
 return tr("where",{direction=names[1+math.floor(angle/45+.5)%8],distance=math.floor(LM.sdk.distance(pos,point))})
end
local function lookup(id,asDriver)
 for _,r in tickets do
  if asDriver and r.operator==id and r.phase~="due" then return r end
  if not asDriver and r.owner==id then return r end
 end
end
local function pin(id)
 local p=online(id)
 if not p then return end
 emit("leonidamp:taxi:changed",id)
 local ride,task=lookup(id,true),contracts[id]
 local pos
 if ride and ride.phase=="pickup" then pos=ride.stop
 elseif task then pos=task.target end
 local data=pos and {x=pos.x,y=pos.y,z=pos.z,label=pos.label} or false
 LM.network.send(p.source,"leonidamp_taxi:spot",data)
 if pos and unmarked[p.source]then p:notify(tr("noMarks"),"warning")end
end
-- For phones: how the ride of this customer stands, and who waits.
local function told(r,queue)
 emit("leonidamp:taxi:changed",r.owner)
 if queue then
  for _,p in LM.players.getPlayersByJob(cfg.job,true)do emit("leonidamp:taxi:changed",p.citizenid)end
 end
end
local function meter(r,pos)
 local time=now()
 if r.last then
  local meters=LM.sdk.distance(pos,r.last)
  if meters<.5 then return end
  if meters<=cfg.maxSpeed*math.min(time-r.timestamp,5)then r.distance+=meters end
 end
 r.last,r.timestamp=pos,time
end
local function tariff(rule,meters)return math.min(rule.most,math.floor(rule.start+meters/1000*rule.perKm))end
local function amount(r)return tariff(cfg,r.distance)end
local function display(r)return tr("price",{km=("%.1f"):format(r.distance/1000),amount=LM.currency(amount(r))})end
local function commission(price)
 if not (LM.sdk.shared.jobs[cfg.job] or {}).society then return 0 end
 return math.floor(price*math.clamp(cfg.share,0,100)/100)
end
-- True, or nil, why and the words. quiet: the phone says them itself.
local function transfer(p,r,account,quiet)
 local function no(key,words,kind)
  if not quiet then p:notify(words,kind)end
  return nil,key,words
 end
 if tickets[r.id]~=r or r.processing or not table.find(cfg.accounts,account) then return nil,"slow" end
 r.processing=true
 local cost=amount(r)
 local ok,err=p:transferMoney(r.operator,account,cost,tr("payReason"))
 if not ok and err~="timeout" and err~="not_found" then
  r.processing=nil
  return no(tostring(err),errorText(err),"error")
 end
 tickets[r.id]=nil
 told(r)
 if not ok then
  print("Taxi settlement uncertain "..r.owner.." "..r.operator.." "..cost.." "..tostring(err))
  return no("timeout",tr("unsure"),"warning")
 end
 p:notify(tr("paid",{amount=LM.currency(cost)}),"success")
 local share=commission(cost)
 if share>0 then
  local user=LM.players.getCharacter(r.operator)
  if not user or not LM.society.deposit(cfg.job,user,account,share,tr("shareReason"))then
   print("Taxi share outstanding "..r.operator.." "..share)
   share=0
  end
 end
 dispatch(r.operator,"earned",{name=r.stop.label,amount=LM.currency(cost),part=LM.currency(share)},"success")
 return true
end
local function collect(p,r)
 if r.dialog or r.processing then return end
 r.dialog=true
 local rows={}
 local labels=lang().payWith or cfg.text.en.payWith
 for i,key in cfg.accounts do
  local funds=p:getMoney(key)
  rows[i]={label=labels[key] or key,value=key,icon=key,right=LM.currency(funds),disabled=funds<amount(r)}
 end
 local wallet=p:menu({title=tr("ride",{name=r.driverName}),items=rows,subtitle=display(r),timeout=cfg.answer})
 if wallet and p.source then transfer(p,r,wallet)end
 r.dialog=nil
 if tickets[r.id]~=r then return end
 local details={name=r.stop.label,amount=LM.currency(amount(r))}
 p:notify(tr("unpaid",details),"warning",10000)
 if not r.warned then r.warned=true dispatch(r.operator,"refuses",details,"warning")end
end
local function notifyDrivers(r)
 for _,p in LM.players.getPlayersByJob(cfg.job,true)do
  if p.citizenid==r.owner then continue end
  local text=tr("newCall",{name=r.stop.label,id=r.id,where=direction(p,r.stop)})
  p:notify(text,"info",10000)
  LM.network.send(p.source,"chat:add",{kind="system",text=text})
 end
end
local function discard(r)
 tickets[r.id]=nil
 told(r,r.phase=="queued")
 if r.operator then pin(r.operator)end
end
local function requeue(r)
 local id=r.operator
 r.operator,r.driverName=nil,nil
 r.phase,r.since="queued",now()
 pin(id)
 told(r,true)
 dispatch(r.owner,"again",nil,"warning")
 notifyDrivers(r)
end
local function both(r,key,values)
 dispatch(r.owner,key,values)
 dispatch(r.operator,key,values)
end
local function endTrip(r,p)
 if r.distance<cfg.free then discard(r)return both(r,"tooShort")end
 r.phase="due"
 told(r)pin(r.operator)
 local bill={name=r.stop.label,amount=LM.currency(amount(r))}
 print("Taxi fare due "..r.owner.." "..r.operator.." "..amount(r))
 if not p then r.warned=true return dispatch(r.operator,"refuses",bill,"warning")end
 dispatch(r.operator,"getsPaid",bill)
 collect(p,r)
end
local phases={}
function phases.queued(r,p)
 if not p or now()-r.since>cfg.wait then discard(r)dispatch(r.owner,"noDriver",nil,"warning")end
end
function phases.pickup(r,p,d)
 if not eligible(p)then discard(r)return dispatch(r.operator,"customerGone",{name=r.stop.label},"warning")end
 if not d or not working(d) or not eligible(d)then return requeue(r)end
 if now()-r.since>cfg.come then dispatch(r.operator,"tooLate",nil,"warning")return requeue(r)end
 local car=vehicle(d,true)
 if not car or vehicle(p)~=car then return end
 r.phase,r.car,r.update,r.distance="travel",car,now(),0
 meter(r,d:position())
 pin(r.operator)
 told(r)
 both(r,"started",{start=LM.currency(cfg.start),perKm=LM.currency(cfg.perKm)})
end
function phases.travel(r,p,d)
 if not d then discard(r)return dispatch(r.owner,"driverGone")end
 if not p then return endTrip(r,nil)end
 if p.metadata.isDead or d.metadata.isDead then discard(r)return both(r,"down")end
 if vehicle(d,true)~=r.car or vehicle(p)~=r.car then
  r.missing=r.missing or now()
  if now()-r.missing>=cfg.stay then p:notify(tr("rideOver"))endTrip(r,p)end
  return
 end
 r.missing=nil
 meter(r,d:position())
 if cfg.tell>0 and now()-r.update>=cfg.tell then
  r.update=now()
  both(r,"meter",{price=display(r)})
 end
end
local function tick(r)
 local step=phases[r.phase]
 if step and tickets[r.id]==r then step(r,online(r.owner),online(r.operator))end
end
local function clearTask(id,key,kind)
 contracts[id]=nil
 pin(id)
 if key then dispatch(id,key,nil,kind or "warning")end
end
local function stopAt(task,pos)
 if LM.sdk.distance(pos,task.target)>auto.reach then task.stop=nil return false end
 if not task.stop or LM.sdk.distance(pos,task.stop)>1 then task.stop=pos task.wait=now()end
 return now()-task.wait>=auto.seconds
end
local function earn(p,task)
 local share=commission(task.price)
 local payload={account=cfg.accounts[1],money=task.price-share}
 if share>0 then payload.society={name=cfg.job,amount=share}end
 local paid,why=p:exchange(payload,tr("payReason"))
 if not paid then return p:notify(errorText(why),"error")end
 p:notify(tr("farePaid",{amount=LM.currency(task.price),part=LM.currency(share)}),"success")
end
local function progress(id,task)
 if contracts[id]~=task then return end
 local p=online(id)
 if not p then contracts[id]=nil return end
 if not eligible(p) or not working(p) or now()>task.expires then return clearTask(id,"fareOver")end
 local u=player(p.source)
 if not u or u.zone~=0 or not u.pos then return end
 local car=vehicle(p,true)
 if not car or task.car and task.car~=car then
  task.stop=nil
  if task.car then
   task.away=task.away or now()
   if now()-task.away>=cfg.stay then clearTask(id,"leftCar")end
  elseif LM.sdk.distance(u.pos,task.target)<=auto.reach and LM.events.cooldown(p.source,"needCar",20)then
   p:notify(tr("needCar"),"warning")
  end
  return
 end
 task.away=nil
 if task.car then meter(task,u.pos)end
 if not stopAt(task,u.pos) then return end
 if not task.car then
  task.car,task.target,task.stop=car,task.destination,nil
  meter(task,u.pos)
  pin(id)
  p:notify(tr("drive",{label=task.target.label,where=direction(p,task.target),amount=LM.currency(task.price)}),"info",10000)
  return
 end
 clearTask(id)
 if task.distance<(task.direct-2*auto.reach)*.9 then return p:notify(tr("fastRide"),"warning",8000)end
 earn(p,task)
end
LM.lifecycle.every(1000,function()
 if next(tickets)then
  for _,r in table.clone(tickets)do if phases[r.phase] then LM.events.thread(tick,r)end end
 end
 if next(contracts)then
  for id,task in table.clone(contracts)do LM.events.thread(progress,id,task)end
 end
end)
LM.lifecycle.every(600000,function()
 for id,q in windows do if now()>=q.reset then windows[id]=nil end end
end)
local function refused(p)
 local key
 if p.job.name~=cfg.job then key="notDriver"
 elseif not p.job.onDuty then key="offDuty"
 elseif not eligible(p) then key="unable"
 elseif contracts[p.citizenid] or lookup(p.citizenid,true) then key="slowDown" end
 return key
end
local function available(p)
 local key=refused(p)
 if key then p:notify(tr(key),"error")end
 return key==nil
end
local function endpoints(origin)
 local places={}
 for _,s in LM.registry.getPlaces() or {}do
  if table.find(cfg.types,s.type) and not s.data.job and not s.data.gang then table.insert(places,s)end
 end
 local n=#places
 while n>1 do
  local i=math.random(1,n)
  places[i],places[n]=places[n],places[i]
  n-=1
 end
 for _,a in places do
  if LM.sdk.distance(a,origin)>auto.near then continue end
  for _,b in places do
   local d=LM.sdk.distance(a,b)
   if d>=auto.away then return a,b,d end
  end
 end
end
-- True, or nil, why, its fields and how to say it.
local function seek(p)
 local id=p.citizenid
 local q=windows[id]
 if q and q.reset>now() and auto.perHour>0 and q.count>=auto.perHour then
  return nil,"enough",{minutes=math.ceil((q.reset-now())/60)}
 end
 local pos=p:position()
 if not pos then return nil,"unable" end
 local a,b,dist=endpoints(pos)
 local key=refused(p)
 if key then return nil,key,nil,"error" end
 for _,r in tickets do if r.phase=="queued" then return nil,"lookBusy" end end
 if not a then return nil,"noFares" end
 if not q or q.reset<=now()then q={count=0,reset=now()+3600} windows[id]=q end
 q.count+=1
 contracts[id]={target=a,destination=b,direct=dist,distance=0,price=tariff(auto,dist),expires=now()+60*auto.minutes}
 pin(id)
 p:notify(tr("fetch",{label=a.label,where=direction(p,a)}),"info",10000)
 return true
end
local function assign(p)
 local ok,key,args,kind=seek(p)
 if not ok then p:notify(tr(key,args),kind or "warning")end
end
local function cancel(p,r)
 if tickets[r.id]~=r or r.distance then return nil end
 discard(r)
 dispatch(r.operator,"customerGone",{name=r.stop.label},"warning")
 p:notify(tr("cancelled"))
 return true
end
-- True, or nil, why and how to say it.
local function hail(p)
 local id=p.citizenid
 local who=player(p.source)
 if not eligible(p) or not who or not who.pos or who.zone~=0 then return nil,"unable","error" end
 if working(p)then return nil,"youDrive","warning" end
 if #LM.players.getPlayersByJob(cfg.job,true)==0 then return nil,"nobody","warning" end
 if not LM.events.cooldown(p.source,"taxi",cfg.pause)then return nil,"slowDown","warning" end
 serial+=1
 local pos=who.pos
 local ticket={owner=id,id=serial,stop={x=pos.x,y=pos.y,z=pos.z,label=p.fullname},phase="queued",since=now()}
 tickets[serial]=ticket
 p:notify(tr("called"),"success",8000)
 notifyDrivers(ticket)
 told(ticket,true)
 return true
end
local function customer(p)
 local id=p.citizenid
 local r=lookup(id,false)
 if r then
  if r.phase=="due" then return collect(p,r)end
  if r.phase=="travel" then return p:notify(tr("meter",{price=display(r)}))end
  if p:confirm(tr("cancelSure")) then cancel(p,r)end
  return
 end
 local ok,key,kind=hail(p)
 if not ok then p:notify(tr(key),kind)end
end
local function giveUp(p,r,task)
 local id=p.citizenid
 if task and contracts[id]==task then clearTask(id,"gaveUp","info")return true
 elseif r and tickets[r.id]==r and r.phase=="pickup" and r.operator==id then p:notify(tr("gaveUp"))requeue(r)return true end
 return nil
end
local function manage(p,r,task)
 local line,name
 if r then
  name=r.stop.label
  line=r.phase=="pickup" and tr("toThere",{where=direction(p,r.stop)}) or tr("meter",{price=display(r)})
 else
  name=tr("passenger")
  line=task.target.label..", "..direction(p,task.target)
 end
 local option={label=tr("giveUp"),icon="cross",value=true,disabled=r~=nil and r.phase=="travel"}
 if not p:menu({title=tr("current",{name=name}),subtitle=line,items={option}})then return end
 giveUp(p,r,task)
end
local function take(p,r)
 local id=p.citizenid
 if tickets[r.id]~=r or r.phase~="queued" or r.owner==id then return nil,"taken" end
 r.operator,r.phase,r.driverName,r.since=id,"pickup",p.fullname,now()
 pin(id)
 told(r,true)
 p:notify(tr("goThere",{name=r.stop.label,where=direction(p,r.stop)}),"success",10000)
 local d=LM.sdk.distance(p:position() or r.stop,r.stop)
 dispatch(r.owner,"onTheWay",{name=p.fullname,distance=math.floor(d)},"success")
 return true
end
local function driver(p)
 local id=p.citizenid
 local r,task=lookup(id,true),contracts[id]
 if r or task then return manage(p,r,task)end
 if not available(p)then return end
 local list={}
 for _,t in tickets do
  if t.phase=="queued" and t.owner~=id then
   table.insert(list,{value=t,label="#"..t.id.." "..t.stop.label,description=direction(p,t.stop),icon="person"})
  end
 end
 table.sort(list,function(a,b)return a.value.id<b.value.id end)
 local count=#list
 if auto.enabled then
  table.insert(list,{label=tr("look"),description=tr(count>0 and "lookBusy" or "lookHelp"),icon="car",disabled=count>0,value="look"})
 elseif count==0 then return p:notify(tr("noCalls"))end
 local choice=p:menu({title=tr("calls"),items=list,subtitle=count==0 and tr("noCalls") or tostring(count)})
 if not choice or not available(p)then return end
 if choice=="look" then return assign(p)end
 local ok,key=take(p,choice)
 if not ok then p:notify(tr(key),"warning")end
end
local function register(key,help,fn)
 LM.events.registerCommand(key,{playersOnly=true,help=function()return tr(help)end},function(ctx)fn(ctx.player)end)
end
register("taxi","helpTaxi",customer)
register("fares","helpFares",driver)
LM.network.listen("leonidamp_taxi:hello",function(src,enabled)
 unmarked[src]=enabled==false or nil
 local p=LM.players.getPlayer(src)
 if p and LM.events.cooldown(src,"hello",1) then pin(p.citizenid)end
end)
LM.lifecycle.listen("player_left",function(u)unmarked[u.id]=nil end)
if type(provide)=="function" then
 provide("phoneStatus",function(src,id)
  local p=LM.players.getPlayer(src)
  if not p or p.citizenid~=id then return nil end
  local r=lookup(id,false)
  local n=#LM.players.getPlayersByJob(cfg.job,true)
  if not r then return {driver=working(p),summary=n.." drivers on duty",action="Request a taxi",detail="Share your current pickup location"}end
  local actions={due="Pay fare",travel="View meter"}
  return {driver=working(p),summary=r.driverName or "Waiting for a driver",action=actions[r.phase] or "Cancel request",
   detail=r.distance and display(r) or "Pickup requested"}
 end)
end

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_taxi","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
local function away(a,b)return a and b and math.floor(LM.sdk.distance(a,b)) or nil end
function asks.status(p)
 local id=p.citizenid
 local out={drivers=#LM.players.getPlayersByJob(cfg.job,true),driver=working(p),start=cfg.start,perKm=cfg.perKm,most=cfg.most,accounts=cfg.accounts}
 local r=lookup(id,false)
 if r then
  local d=online(r.operator)
  out.ride={id=r.id,phase=r.phase,driver=r.driverName,away=r.phase=="pickup" and d and away(d:position(),r.stop) or nil,
   price=r.distance and amount(r) or nil,km=r.distance and r.distance/1000 or nil,since=math.floor(now()-r.since),
   left=r.phase=="queued" and math.max(0,math.floor(cfg.wait-(now()-r.since))) or nil}
 end
 if not out.driver then return out end
 local mine,task,at=lookup(id,true),contracts[id],p:position()
 if mine then
  local s=mine.stop
  out.fare={kind="call",id=mine.id,name=s.label,phase=mine.phase,x=s.x,y=s.y,z=s.z,away=away(at,s),where=direction(p,s),
   price=mine.distance and amount(mine) or nil,km=mine.distance and mine.distance/1000 or nil}
 elseif task then
  local s=task.target
  out.fare={kind="task",name=s.label,phase=task.car and "travel" or "pickup",x=s.x,y=s.y,z=s.z,away=away(at,s),where=direction(p,s),price=task.price,
   left=math.max(0,math.floor(task.expires-now()))}
 end
 local open={}
 for _,t in tickets do
  if t.phase=="queued" and t.owner~=id then table.insert(open,{id=t.id,name=t.stop.label,away=away(at,t.stop),where=direction(p,t.stop),since=math.floor(now()-t.since)})end
 end
 table.sort(open,function(a,b)return a.id<b.id end)
 out.open,out.look=open,auto.enabled and #open==0
 out.share=(LM.sdk.shared.jobs[cfg.job] or {}).society and cfg.share or 0
 return out
end
function asks.call(p)
 if lookup(p.citizenid,false)then return nil,"slow",tr("slowDown")end
 local ok,key=hail(p)
 if not ok then return nil,key,tr(key)end
 return true
end
function asks.cancel(p,args)
 local r=tickets[args.id]
 if not r or r.owner~=p.citizenid or not cancel(p,r)then return nil,"late"end
 return true
end
-- args {id, account, expected}
function asks.pay(p,args)
 local r=tickets[args.id]
 if not r or r.owner~=p.citizenid or r.phase~="due" then return nil,"late"end
 if args.expected~=amount(r)then return nil,"changed"end
 return transfer(p,r,args.account,true)
end
function asks.take(p,args)
 local key,r=refused(p),tickets[args.id]
 if key then return nil,key,tr(key)end
 if not r then return nil,"taken",tr("taken")end
 local ok,why=take(p,r)
 if not ok then return nil,why,tr(why)end
 return true
end
function asks.leave(p)
 local id=p.citizenid
 return giveUp(p,lookup(id,true),contracts[id]) or nil,"late"
end
function asks.look(p)
 if not auto.enabled then return nil,"noCalls",tr("noCalls")end
 if not LM.events.cooldown(p.source,"look",2)then return nil,"slow"end
 local key=refused(p)
 if key then return nil,key,tr(key)end
 local ok,why,data=seek(p)
 if not ok then return nil,why,tr(why,data)end
 return true
end
provide("phoneAsk",function(source,citizenid,what,args,ticket)
 local p=LM.players.getPlayer(source)
 local fn=type(what)=="string" and asks[what]
 if not p or p.citizenid~=citizenid or not fn or type(args)~="table" or type(ticket)~="string" then return nil end
 LM.events.thread(function()
  local ok,value,why,words=pcall(fn,p,args)
  if not ok then print("error: phoneAsk "..what..": "..tostring(value)) value,why,words=nil,"other",nil end
  emit("leonidamp:phone:answer",ticket,{value=value,why=why,words=words})
 end)
 return true
end)
