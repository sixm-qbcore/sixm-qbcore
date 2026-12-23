local schema=[[CREATE TABLE IF NOT EXISTS leonidamp_bills(id TEXT PRIMARY KEY, citizenid TEXT NOT NULL, name TEXT NOT NULL,
		job TEXT NOT NULL, writer TEXT NOT NULL, writer_name TEXT NOT NULL, amount BIGINT NOT NULL, what TEXT NOT NULL,
		at BIGINT NOT NULL, paying INTEGER NOT NULL)]]

local cfg=Config
local function lang()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local tr=LM.messages(lang,cfg.text.en)
local function reason(code)
 local dictionary=lang().reasons or cfg.text.en.reasons
 return dictionary[tostring(code)] or cfg.text.en.reasons[tostring(code)] or dictionary.other
end
local function company(j)
 local def=LM.sdk.shared.jobs[j]
 return def and def.label or j
end
local function notice(id,message,kind)
 local p=LM.players.getPlayerByCitizenId(id)
 if p then p:notify(message,kind,8000)end
end
local function unavailable(p)p:notify(tr("notReady"),"error")end
local function active(p)return p.source and LM.players.getPlayer(p.source)==p end
local journal={}
for _,key in {"payReason","shareReason"} do
 journal[key]={}
 for _,locale in cfg.text do
  local format=locale[key] or cfg.text.en[key]
  local sample=format:gsub("{what}",string.rep("x",cfg.length)):gsub("{id}","12345678")
  assert(format:find("{id}",1,true) and utf8.len(sample)<=100,"invalid bill journal template "..key)
  table.insert(journal[key],format)
 end
end
local records,asking,rejected={},{},{}
local ready=false
local function execute(stmt,args,strict)
 local count,err=LM.events.await(function(done)db.run(stmt,args,done)end)
 if err~=nil or (strict and count~=1) then
  print("database: "..tostring(err or "bill state changed"))
  return false
 end
 return true
end
LM.events.thread(function()
 if not execute(schema,{}) or not execute("UPDATE leonidamp_bills SET job = 'cardealer' WHERE job = 'dealer'",{}) then return end
 if cfg.keepDays>0 and not execute("DELETE FROM leonidamp_bills WHERE paying = 0 AND at < ?",{os.time()-86400*cfg.keepDays})then return end
 local data,err=LM.events.await(function(done)db.all("SELECT * FROM leonidamp_bills",{},done)end)
 if not data then print("Bills unavailable until restart: "..tostring(err))return end
 for _,item in data do
  local locked=tonumber(item.paying)==1 or nil
  records[item.id]={job=item.job,id=item.id,amount=tonumber(item.amount),at=tonumber(item.at),what=item.what,
   writerName=item.writer_name,writer=item.writer,name=item.name,citizenid=item.citizenid,busy=locked,unsure=locked}
 end
 ready=true
end)
local alphabet="ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function reference()
 while true do
  local buffer={}
  for i=1,8 do local pos=math.random(1,#alphabet) buffer[i]=alphabet:sub(pos,pos)end
  local id=table.concat(buffer)
  if not records[id] then return id end
 end
end
local function persist(b)
 b.busy=true
 records[b.id]=b
 local params={b.id,b.citizenid,b.name,b.job,b.writer,b.writerName,b.amount,b.what,b.at}
 local saved=execute("INSERT INTO leonidamp_bills(id,citizenid,name,job,writer,writer_name,amount,what,at,paying) VALUES(?,?,?,?,?,?,?,?,?,0)",params)
 if not saved then records[b.id]=nil end
 b.busy=nil
 return saved
end
local function collect(predicate)
 local found={}
 for _,b in records do if predicate(b) then table.insert(found,b)end end
 table.sort(found,function(l,r)return l.at<r.at or (l.at==r.at and l.id<r.id)end)
 return found
end
local function owed(id)return collect(function(b)return b.citizenid==id end)end
local function controls(p,b)return p.job.name==b.job and (p.job.grade.isBoss==true or b.writer==p.citizenid)end
local function total(entries)
 local value=0
 for _,v in entries do value+=v.amount end
 return LM.currency(value)
end
local function proof(b,commission)
 local key=commission and "shareReason" or "payReason"
 local variants={}
 for i,pattern in journal[key] do variants[i]=pattern:gsub("{(%w+)}",{id=b.id,what=b.what})end
 return LM.sdk.call("bills.receipt",commission and b.writer or b.citizenid,b.id,commission or -b.amount,b.at,variants,b.job)
end
-- For the phone of that character: its list, and its badge.
local function changed(id)emit("leonidamp:bills:changed",id)end
local function distribute(b)
 local percent=(cfg.jobs[b.job] or {}).share or 0
 local value=math.floor(b.amount*math.clamp(percent,0,100)/100)
 if value<=0 then return true end
 local recorded=proof(b,value)
 if recorded~=false then return recorded==true end
 local staff=LM.players.getCharacter(b.writer)
 if not staff then return false end
 if not LM.society.withdraw(b.job,staff,cfg.shareAccount,value,tr("shareReason",{id=b.id})) then return false end
 if not proof(b,value)then return false end
 notice(b.writer,tr("earned",{amount=LM.currency(value)}),"success")
 return true
end
local function finalize(b)
 if not distribute(b) or not execute("DELETE FROM leonidamp_bills WHERE id = ?",{b.id})then b.unsure=true return end
 records[b.id]=nil
 changed(b.citizenid)changed(b.writer)
 local amount=LM.currency(b.amount)
 notice(b.citizenid,tr("youPaid",{company=company(b.job),amount=amount}),"success")
 notice(b.writer,tr("paid",{amount=amount,name=b.name}),"success")
end
local function unlock(b)
 if execute("UPDATE leonidamp_bills SET paying = 0 WHERE id = ?",{b.id})then b.busy=nil else b.unsure=true end
end
-- A missing response leaves the invoice locked. Only a journal lookup may release it.
local function reconcile(b)
 local result=proof(b)
 if result then finalize(b)elseif result==false then unlock(b)else b.unsure=true end
end
local scanning=false
LM.lifecycle.every(15000,function()
 if scanning or not LM.sdk.isReady then return end
 local pending=collect(function(b)return b.unsure end)
 if #pending==0 then return end
 scanning=true
 LM.events.thread(function()
  for _,b in pending do
   b.unsure=nil
   local ok,err=pcall(reconcile,b)
   if not ok then b.unsure=true print("bill "..b.id..": "..tostring(err))end
  end
  scanning=false
 end)
end)
-- True, or nil, why and the words. quiet: the phone says them itself.
local function charge(p,b,wallet,quiet)
 local function no(key,words,kind)
  if not quiet then p:notify(words,kind)end
  return nil,key,words
 end
 if not active(p) or b.citizenid~=p.citizenid or records[b.id]~=b or not table.find(cfg.accounts,wallet)then return no("gone",tr("gone"),"warning")end
 if b.busy then return no("slow",tr("slowDown"),"warning")end
 b.busy=true
 if not execute("UPDATE leonidamp_bills SET paying = 1 WHERE id = ? AND paying = 0",{b.id},true)then
  b.busy=nil
  return no("other",tr("notReady"),"error")
 end
 local memo=tr("payReason",{what=b.what,id=b.id})
 local success,err=LM.society.deposit(b.job,p,wallet,b.amount,memo)
 if success and proof(b)then finalize(b)return true end
 if success or err=="timeout" or err=="failed" then
  b.unsure=true
  return no("timeout",tr("unsure"),"warning")
 end
 unlock(b)
 return no(tostring(err),reason(err),"error")
end
local function wallets(p,b)
 local names=lang().payWith or cfg.text.en.payWith
 local options={}
 for i,key in cfg.accounts do
  local balance=p:getMoney(key)
  options[i]={value=key,icon=key,right=LM.currency(balance),label=names[key] or key,disabled=balance<b.amount}
 end
 return options
end
local function dialog(b,options)
 return {items=options,title=tr("billTitle",{amount=LM.currency(b.amount)}),
  subtitle=tr("billFrom",{company=company(b.job),name=b.writerName,what=b.what})}
end
local function permission(p,target)
 local role=p.job
 local rule=cfg.jobs[role.name]
 if not ready then return "notReady" end
 if not rule then return "notYourJob" end
 if not role.onDuty then return "offDuty" end
 if role.grade.level<(rule.grade or 0)then return "lowGrade" end
 if not (LM.sdk.shared.jobs[role.name] or {}).society then return "noCompany" end
 if p.metadata.isDead or p.metadata.cuffed then return "unable" end
 local sent,open=0,0
 for _,b in records do
  if b.writer==p.citizenid then sent+=1 end
  if target and b.citizenid==target.citizenid and b.job==role.name then open+=1 end
 end
 if sent>=cfg.written then return "youTooMany",{count=cfg.written}end
 if not target then return end
 local id=target.citizenid
 local fields={name=target.fullname,count=cfg.open}
 if not table.find(LM.players.nearbyPlayers(p.source,cfg.reach),target)then return "tooFar",fields end
 if target.metadata.isDead then return "isDown",fields end
 if asking[id]then return "busy",fields end
 if (rejected[p.citizenid..">"..id] or 0)>now()then return "saidNo",fields end
 if open>=cfg.open then return "tooMany",fields end
end
local function allowed(p,to)
 if not active(p)then return false end
 local key,data=permission(p,to)
 if key then p:notify(tr(key,data),"error")return false end
 return true
end
local function present(p,to,b)
 local optional=cfg.jobs[b.job].refuse~=false
 if not optional and not persist(b)then return unavailable(p)end
 local list=wallets(to,b)
 table.insert(list,{value="later",icon="clock",label=tr("later"),description=tr("laterHelp")})
 if optional then table.insert(list,{value="refuse",label=tr("refuse"),icon="cross"})end
 local form=dialog(b,list)
 form.timeout=cfg.wait
 p:notify(tr("asked",{name=b.name}))
 local response=to:menu(form)
 if optional then
  if not response or response=="refuse" then
   rejected[b.writer..">"..b.citizenid]=now()+cfg.refusedPause
   p:notify(tr("refused",{name=b.name}),"warning")
   return to:notify(tr("youRefused"))
  end
  if not persist(b)then unavailable(p)return unavailable(to)end
 end
 if response and response~="later" then charge(to,b,response)end
 if records[b.id]==b then changed(b.citizenid)changed(b.writer)end
 if records[b.id]==b and not b.busy then
  -- It waits in their phone as well.
  pcall(call,"leonidamp_phone","notify",b.citizenid,{app="bills",title=tr("billTitle",{amount=LM.currency(b.amount)}),
   text=tr("billFrom",{company=company(b.job),name=b.writerName,what=b.what}),params={id=b.id}})
  to:notify(tr("youKept"))
  p:notify(tr("kept",{name=b.name}))
 end
end
-- The invoice of `amount` for `receiver`, or nil and what is wrong. The form and the phone both come this way.
local function draft(p,job,receiver,amount,what)
 local function no(key,words,kind)return nil,key,words,kind end
 if not receiver then return no("nobodyNear",tr("nobodyNear"),"warning")end
 if not LM.sdk.int(amount,cfg.min,cfg.jobs[job].max)then return no("invalid",reason("invalid_amount"),"error")end
 local detail=LM.lib.trim(what)
 if detail=="" then return no("noReason",tr("noReason"),"error")end
 if p.job.name~=job then return no("notYourJob",tr("notYourJob"),"error")end
 if not active(p)then return no("other")end
 local key,data=permission(p,receiver)
 if key then return no(key,tr(key,data),"error")end
 if not LM.events.cooldown(p.source,"bill",cfg.pause)then return no("slow",tr("slowDown"),"warning")end
 return {id=reference(),citizenid=receiver.citizenid,job=job,name=receiver.fullname,writer=p.citizenid,writerName=p.fullname,
  what=detail,amount=amount,at=os.time()}
end
-- Waits for the answer of the one it is for.
local function hand(p,receiver,invoice)
 local id=receiver.citizenid
 asking[id]=true
 local ok,err=pcall(present,p,receiver,invoice)
 asking[id]=nil
 if not ok then error(err,0)end
end
-- `first`: whom the form names at first.
local function issue(p,first)
 if not allowed(p) then return end
 local people={}
 for i,user in LM.players.nearbyPlayers(p.source,cfg.reach) do
  table.insert(people,{value=user.citizenid,label=user.fullname.." (#"..user.source..")"})
 end
 if not people[1]then return p:notify(tr("nobodyNear"),"warning")end
 local job=p.job.name
 local limit=cfg.jobs[job].max
 local chosen=people[1].value
 for _,one in people do if first and one.value==first.citizenid then chosen=one.value end end
 local fields={
  {type="select",options=people,name="who",label=tr("who"),default=chosen,required=true},
  {type="number",name="amount",label=tr("amount"),min=cfg.min,max=limit,required=true},
  {type="text",name="what",label=tr("what"),min=1,max=cfg.length,required=true}
 }
 local data=p:input({fields=fields,title=tr("form"),text=company(job)})
 if not data or not p.source then return end
 local receiver=LM.players.getPlayerByCitizenId(data.who)
 local invoice,_,words,kind=draft(p,job,receiver,data.amount,data.what)
 if not invoice then return words and p:notify(words,kind)end
 hand(p,receiver,invoice)
end
LM.lifecycle.every(600000,function()
 for id,limit in rejected do if now()>=limit then rejected[id]=nil end end
end)
local function entries(list,outgoing,boss)
 local result={}
 for i,b in list do
  local title=company(b.job)
  if outgoing then title=b.name..(boss and " ("..b.writerName..")" or "")end
  local age=math.max(0,(os.time()-b.at)//86400)
  local when=age==0 and tr("today") or tr("days",{count=age})
  result[i]={label=title,icon="paper",value=b,description=b.what..", "..when,
   disabled=b.busy,right=b.busy and tr("being") or LM.currency(b.amount)}
 end
 return result
end
local function sent(p)return collect(function(b)return controls(p,b)end)end
local function sentTitle(p)return tr(p.job.grade.isBoss and "owedCompany" or "owedYou")end
local function revoke(p,b,quiet)
 if not active(p)then return end
 if not b or records[b.id]~=b or b.busy or not controls(p,b)then
  if not quiet then p:notify(tr("gone"),"warning")end
  return nil,"gone",tr("gone")
 end
 b.busy=true
 if not execute("DELETE FROM leonidamp_bills WHERE id = ? AND paying = 0",{b.id},true)then
  b.busy=nil
  if not quiet then unavailable(p)end
  return nil,"other",tr("notReady")
 end
 records[b.id]=nil
 changed(b.citizenid)changed(b.writer)
 print(("bill %s of %s, %s to %s, cancelled by %s %s"):format(b.id,b.name,tostring(b.amount),b.job,p.fullname,p.citizenid))
 if not quiet then p:notify(tr("cancelled"),"success")end
 notice(b.citizenid,tr("youCancelled",{company=company(b.job),amount=LM.currency(b.amount),what=b.what}))
 return true
end
local function outgoing(p)
 while active(p)do
  local list=sent(p)
  local choice=p:menu({title=sentTitle(p),subtitle=total(list),items=entries(list,true,p.job.grade.isBoss)})
  if not choice then return false end
  local action={value=true,icon="cross",label=tr("cancel"),description=tr("cancelHelp",{name=choice.name})}
  if p:menu(dialog(choice,{action}))then revoke(p,choice)return true end
 end
 return false
end
-- There are several phones: leonidamp_phone knows them all. Without it, the plain one.
local function hasPhone(p)
 local ok,answer=pcall(call,"leonidamp_phone","hasPhone",p.source)
 if ok and type(answer)=="boolean" then return answer end
 return p:hasItem("phone")
end
local function browse(p,mobile)
 if not ready then return unavailable(p)end
 local function valid()
  return active(p) and (not mobile or (hasPhone(p) and not p.metadata.isDead and not p.metadata.cuffed))
 end
 local function screen(spec)
  spec.hold=mobile
  if mobile then spec.title="Phone / "..spec.title end
  return p:menu(spec)
 end
 while valid()do
  local incoming,issued=owed(p.citizenid),sent(p)
  if #incoming+#issued==0 then return p:notify(tr("nothing"))end
  local options=entries(incoming,false,false)
  if #issued>0 then table.insert(options,1,{label=sentTitle(p),value="owed",right=total(issued),icon="people"})end
  local chosen=screen({title=tr("title"),subtitle=tr("toPay",{amount=total(incoming)}),items=options})
  if not chosen or not valid()then return end
  if chosen=="owed" then
   if outgoing(p)then return end
  else
   local spec=dialog(chosen,wallets(p,chosen))
   local title=spec.title
   local wallet=screen(spec)
   if not wallet then continue end
   if mobile and (not valid() or not p:confirm("Phone / Confirm payment",title.." / "..wallet))then return end
   if valid()then charge(p,chosen,wallet)end
   return
  end
 end
end
for language,word in {en="Write a bill",fr="Rédiger une facture"} do -- a config.luau from an earlier version lacks it
 local own=cfg.text[language]
 if own and own.write==nil then own.write=word end
end
-- On somebody they look at, while leonidamp_spotlight runs: the same form, with them in it.
local function glance()
 pcall(call,"leonidamp_spotlight","add",{id="bill",kind="player",distance=2.5,title=tr("form"),
  options={{id="write",label=tr("write"),icon="paper",when=function(source)
   local p=LM.player(source)
   return p~=nil and permission(p)==nil and cfg.jobs[p.job.name].menu~=false
  end}},
  handler=function(source,e)
   local p,to=LM.player(source),LM.player(e.what.player)
   if p and to then LM.events.thread(issue,p,to)end
  end})
end
LM.events.on("ready",glance)
LM.lifecycle.listen("leonidamp:spotlight:ready",glance)
LM.events.registerCommand("bill",{playersOnly=true,help=function()return tr("helpBill")end},function(ctx)issue(ctx.player)end)
LM.events.registerCommand("bills",{playersOnly=true,help=function()return tr("helpBills")end},function(ctx)browse(ctx.player,false)end)
LM.lifecycle.listen("leonidamp:phone:bills",function(src,id)
 local p=LM.players.getPlayer(src)
 if p and p.citizenid==id then LM.events.thread(browse,p,true)end
end)
LM.events.on("playerLoaded",function(p)
 local list=owed(p.citizenid)
 if #list>0 and LM.events.cooldown(p.source,"waiting",60)then
  p:notify(tr("waiting",{amount=total(list),count=#list}),"warning",10000)
 end
end)
if type(provide)=="function" then
 provide("phoneStatus",function(src,id)
  local p=LM.players.getPlayer(src)
  if not ready or not p or id~=p.citizenid then return nil end
  local list=owed(id)
  local job=p.job
  local rule=cfg.jobs[job.name]
  return {issue=rule~=nil and rule.menu~=false and job.onDuty and job.grade.level>=(rule.grade or 0),summary=#list.." unpaid / "..total(list)}
 end)
end

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_bills","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
local PAGE=60 -- bills of a kind in one answer
local function brief(b)
 return {id=b.id,company=company(b.job),job=b.job,name=b.name,writer=b.writerName,amount=b.amount,what=b.what,at=b.at,busy=b.busy}
end
local function sum(list)
 local n=0
 for _,b in list do n+=b.amount end
 return n
end
function asks.list(p)
 if not ready then return nil,"other",tr("notReady")end
 local pay,wrote,out={},{},{}
 local mine,ours=owed(p.citizenid),sent(p)
 for i=#mine,math.max(1,#mine-PAGE+1),-1 do table.insert(pay,brief(mine[i]))end
 for i=#ours,math.max(1,#ours-PAGE+1),-1 do table.insert(wrote,brief(ours[i]))end
 local rule=cfg.jobs[p.job.name]
 local key,data
 if rule and rule.menu~=false then key,data=permission(p) end
 if rule and rule.menu~=false then out.issue={ok=key==nil,why=key and tr(key,data) or nil,min=cfg.min,max=rule.max,length=cfg.length,company=company(p.job.name),refuse=rule.refuse~=false,share=rule.share or 0}end
 out.pay,out.wrote,out.total,out.owed,out.accounts,out.boss=pay,wrote,sum(mine),sum(ours),cfg.accounts,p.job.grade.isBoss==true
 return out
end
-- args {id, account, expected}
function asks.pay(p,args)
 local b=type(args.id)=="string" and records[args.id]
 if not b or b.citizenid~=p.citizenid then return nil,"gone",tr("gone")end
 if args.expected~=b.amount then return nil,"changed"end
 return charge(p,b,args.account,true)
end
function asks.people(p)
 local list={}
 for _,user in LM.players.nearbyPlayers(p.source,cfg.reach)do table.insert(list,{id=user.source,name=user.fullname})end
 return list
end
-- args {to = player number, amount, what}. True: they have it in front of them; what they say comes as a notice.
function asks.issue(p,args)
 local key,data=permission(p)
 if key then return nil,key,tr(key,data)end
 local rule=cfg.jobs[p.job.name]
 if rule.menu==false then return nil,"notYourJob",tr("notYourJob")end
 if type(args.what)~="string" or (utf8.len(args.what) or math.huge)>cfg.length or args.what:find("%c")then return nil,"invalid"end
 local receiver=type(args.to)=="number" and LM.players.getPlayer(args.to) or nil
 if receiver==p then return nil,"invalid"end
 local invoice,why,words=draft(p,p.job.name,receiver,args.amount,args.what)
 if not invoice then return nil,why,words end
 LM.events.thread(hand,p,receiver,invoice)
 return true
end
function asks.revoke(p,args)return revoke(p,type(args.id)=="string" and records[args.id] or nil,true)end
-- How many wait to be paid, at once: for the badge.
provide("phoneCount",function(citizenid)return ready and #owed(citizenid) or 0 end)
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
