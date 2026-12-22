local settings,session,clipboard
local ready=false
local fallback=type(SendNUIMessage)~="function"
local feed,history,options,words={},{},{},{}
local safe=0
local covered=false
local function post(data)if ready then SendNUIMessage(data)end end
local function append(list,value,cap)
 table.insert(list,value)
 if #list>cap then table.remove(list,1)end
end
local function text()return table.concat(session.buffer)end
local function replace(value)
 local chars={}
 for _,point in utf8.codes(value)do table.insert(chars,utf8.char(point))end
 session.buffer,session.cursor,session.anchor=chars,#chars,nil
end
local function selection()
 local a,b=session.anchor,session.cursor
 if a and a~=b then return math.min(a,b),math.max(a,b)end
end
local function erase()
 local l,r=selection()
 session.anchor=nil
 if not l then return false end
 for i=r,l+1,-1 do table.remove(session.buffer,i)end
 session.cursor=l
 return true
end
local function insert(code)
 local s=session
 if code<32 or code==127 or (#s.buffer>=250 and not selection())then return end
 erase()
 s.cursor+=1
 table.insert(s.buffer,s.cursor,utf8.char(code))
 s.choice,s.index,s.saved=1,nil,nil
end
local function matches()
 local inputLine=text():lower()
 local partial=inputLine:match("^/(%S*)$")
 local exact=inputLine:match("^/(%S+)%s")
 local list={}
 for _,c in options do
  if partial and c.name:sub(1,#partial)==partial or exact==c.name then table.insert(list,c)end
 end
 return list,partial~=nil
end
local function suggest()
 local found,prefix=matches()
 local result={action="suggest",items={}}
 if #found>0 then
  local i=math.clamp(session.choice,1,#found)
  session.choice=i
  local start=math.clamp(i-3,1,math.max(1,#found-5))
  for j=start,math.min(start+5,#found)do
   local cmd=found[j]
   local usage=type(cmd.usage)=="string" and cmd.usage:gsub("^/?%S+%s*","") or ""
   table.insert(result.items,{name="/"..cmd.name,help=cmd.help,usage=usage})
  end
  if prefix then result.at=i-start+1 end
 end
 post(result)
end
local function panel()
 if not fallback then return end
 local rows={}
 for i=math.max(1,#feed-7),#feed do
  local item=feed[i]
  if not session and now()-item.time>=(settings and settings.fadeSeconds or 8)then continue end
  local m=item.data
  local name=m.to and "> "..m.to or m.author
  local str=(name and name..": " or "")..m.text
  table.insert(rows,{spans={{1,str,m.kind=="system" and "dim" or "text"}}})
 end
 if session then table.insert(rows,{spans={{1,text().."_","value"}},band="selected"})end
 if #rows==0 then ui.hide("left")else ui.show("left",70,rows)end
end
local function redraw()
 local a,b=selection()
 post({action="typing",caret=session.cursor,text=text(),from=a,to=b})
 suggest()
 panel()
end
local function drawLine(data)
 local copy=table.clone(data)
 copy.action="line"
 post(copy)
end
local function add(data)
 if type(data)~="table" or type(data.text)~="string"then return end
 append(feed,{data=data,time=now()},50)
 drawLine(data)
 panel()
end
local function note(str)add({kind="system",text=str})end
local function release()
 if clipboard then
  clipboard=nil
  SetNuiFocus(false,false)
  post({action="paste",on=false})
 end
end
local function request(copy)
 if clipboard or not ready or type(SetNuiFocus)~="function"then return end
 clipboard={deadline=now()+4,copy=copy}
 SetNuiFocusKeepInput(true)
 SetNuiFocus(true,false)
 post({action="paste",on=true,copy=copy})
end
local function dismiss()
 if not session then return end
 session=nil
 input.text(false)
 input.capture(false)
 post({action="open",open=false})
 panel()
end
local function start(value)
 if input.overlay_busy() and not (LM.sdk.player and LM.sdk.player.metadata.isDead)then return end
 session={choice=1,opened=now(),repeatAt={}}
 input.capture(true)
 input.text(true)
 replace(value)
 post({action="open",open=true,command=value=="/"})
 redraw()
end
local function submit()
 local value=LM.lib.trim(text())
 dismiss()
 if value=="" or value=="/"then return end
 if value~=history[#history]then append(history,value,30)end
 if value:sub(1,1)=="/"then execute(value:sub(2))else LM.network.send("leonidamp_chat:say",value)end
end
local function repeatKey(key)
 local timers=session.repeatAt
 local time=now()
 if input.pressed(key)then timers[key]=time+.4 return 1 end
 if not timers[key] or not input.down(key)then timers[key]=nil return 0 end
 local count=0
 while timers[key]<=time and count<10 do timers[key]+=.035 count+=1 end
 timers[key]=math.max(timers[key],time)
 return count
end
local function cursor(to,arrow)
 local s=session
 if input.down("shift")then s.anchor=s.anchor or s.cursor
 else
  local l,r=selection()
  if arrow and l then to=to<s.cursor and l or r end
  s.anchor=nil
 end
 s.cursor=math.clamp(to,0,#s.buffer)
end
local function cycle(step)
 local s=session
 local found,prefix=matches()
 if prefix and not s.index and #s.buffer>1 and #found>1 then
  s.choice=1+(s.choice-1+step)%#found
  return
 end
 if #history==0 then return end
 if not s.index then
  if step>0 then return end
  s.index=#history+1
  s.saved=text()
 end
 s.index=math.max(1,s.index+step)
 if s.index>#history then
  replace(s.saved or "")
  s.index,s.saved=nil,nil
 else replace(history[s.index])end
end
local function navigation()
 local s=session
 local l,r,d=repeatKey("left"),repeatKey("right"),repeatKey("delete")
 if l+r>0 then cursor(s.cursor+r-l,true)
 elseif d>0 then
  if not erase()then
   for i=1,math.min(#s.buffer-s.cursor,d)do table.remove(s.buffer,s.cursor+1)end
  end
 elseif input.pressed("home")then cursor(0)
 elseif input.pressed("end")then cursor(#s.buffer)
 elseif input.pressed("tab")then
  local found,prefix=matches()
  if prefix and #found>0 then replace("/"..found[math.clamp(s.choice,1,#found)].name.." ")s.choice=1 end
 elseif input.pressed("up")then cycle(-1)
 elseif input.pressed("down")then cycle(1)
 else return false end
 return true
end
local function shortcuts()
 if input.pressed("v")then request()
 elseif input.pressed("a")then session.anchor=0 session.cursor=#session.buffer redraw()
 elseif input.pressed("c") or input.pressed("x")then
  local a,b=selection()
  if a then
   request(table.concat(session.buffer,"",a+1,b))
   if input.pressed("x")then erase()end
   redraw()
  end
 end
end
local function pressed(action,key)
 if type(input.action_pressed)=="function"then return input.action_pressed(action)end
 return input.pressed(key)
end
-- The core's menu stands where the lines are, and nothing else does: with the pockets, a page or a question open they stay.
-- A dialog takes the menu's place. What the player answers goes to the server only, which tells us.
local menu
local function cover(id)
 menu=id
 local on=menu~=nil
 if on~=covered then covered=on post({action="covered",on=on})end
end
local function uncover(id)if menu and id==menu then cover()end end
LM.network.listen("leonidamp:ui:menu",function(id,def)if type(id)=="string" and type(def)=="table" then cover(id)end end)
LM.network.listen("leonidamp:ui:dialog",function()cover()end)
LM.network.listen("leonidamp:ui:close",uncover)
LM.network.listen("leonidamp_chat:answered",uncover)
LM.lifecycle.listen("tick",function()
 if clipboard and (not session or now()>clipboard.deadline)then release()end
 local s=session
 if not s then
  if not settings and now()<10 then return end
  if pressed("chat","t")then start("")elseif pressed("command_chat","slash")then start("/")end
  return
 end
 local typed=input.typed()
 if s.opened and typed~=""then
  if now()-s.opened<.15 then typed=typed:sub(utf8.offset(typed,2) or #typed+1)end
  s.opened=nil
 end
 for _,code in utf8.codes(typed)do
  if code==13 or code==10 then return submit()end
  if code==27 then return dismiss()end
  if code==8 then
   if not erase() and s.cursor>0 then table.remove(s.buffer,s.cursor)s.cursor-=1 end
   s.choice,s.index,s.saved=1,nil,nil
  else insert(code)end
 end
 if input.pressed("enter")then return submit()end
 if input.pressed("escape")then return dismiss()end
 if input.down("ctrl")then shortcuts()end
 if input.pressed("pageup")then post({action="scroll",by=5})
 elseif input.pressed("pagedown")then post({action="scroll",by=-5})end
 if navigation() or typed~=""then redraw()end
end)
LM.network.listen("chat:add",add)
LM.lifecycle.listen("chat:add",add)
LM.lifecycle.listen("server_notice",function(value)note(tostring(value))end)
LM.lifecycle.listen("chat:addMessage",function(m)
 if type(m)=="string" then return note(m)end
 if type(m)~="table" or type(m.args)~="table" or m.args[1]==nil then return end
 local args=m.args
 local data={kind="system",text=tostring(args[1])}
 if args[2]~=nil then data.author=data.text data.text=tostring(args[2])end
 if type(m.color)=="table" then data.color=m.color end
 add(data)
end)
LM.network.listen("chat:suggestions",function(remote)
 local unique={}
 options={}
 for _,list in {commands(),type(remote)=="table" and remote or {}}do
  for _,cmd in list do
   if type(cmd)=="table" and type(cmd.name)=="string" and not unique[cmd.name]then
    unique[cmd.name]=true
    table.insert(options,cmd)
   end
  end
 end
 table.sort(options,function(a,b)return a.name<b.name end)
 if session then suggest()end
end)
local function clear()
 table.clear(feed)
 post({action="clear"})
 panel()
end
local function help(_,args)
 local key=args[1] and args[1]:lower():gsub("^/","")
 local names={}
 for _,cmd in options do
  if key==cmd.name then
   local usage=cmd.usage and cmd.usage~="" and cmd.usage or "/"..key
   note(usage..": "..tostring(cmd.help))
   if type(cmd.details)=="table" then for _,d in cmd.details do note("  "..tostring(d))end end
   return
  end
  table.insert(names,"/"..cmd.name)
 end
 local format=key and (words.unknown or "/{name}?") or (words.commands or "{list}")
 note((format:gsub("{(%w+)}",{name=key,list=table.concat(names,", ")})))
end
local function declare()
 register_command("clear",clear,{usage="/clear",help=words.clear or "Empties your chat"})
 register_command("help",help,{usage="/help [command]",help=words.help or "The commands you may use"})
end
declare()
local function init()
 if not settings then return end
 post({action="init",theme=settings.theme,locale=settings.locale,fadeSeconds=settings.fadeSeconds,safeZone=safe})
end
local function sync()
 local value=LM.sdk.player and tonumber(LM.sdk.player.metadata.hudZone) or 0
 if safe~=value then safe=value init()end
end
LM.events.on("playerLoaded",sync)
LM.events.on("playerUpdated",sync)
LM.network.listen("leonidamp_chat:init",function(data)
 settings=data
 words=data.words or {}
 declare()
 init()
end)
if not fallback then
 RegisterNUICallback("pasted",function(data,reply)
  reply({ok=true})
  local copy=clipboard and clipboard.copy
  release()
  if not session or copy or type(data)~="table" or type(data.text)~="string" or not utf8.len(data.text)then return end
  erase()
  local value=data.text:gsub("%s+"," ")
  for _,code in utf8.codes(value)do insert(code)end
  session.choice,session.index,session.saved=1,nil,nil
  redraw()
 end)
 RegisterNUICallback("ready",function(_,reply)
  reply({ok=true})
  ready,fallback=true,false
  ui.hide("left")
  init()
  if covered then post({action="covered",on=true})end
  for _,item in feed do drawLine(item.data)end
  if session then post({action="open",open=true,command=session.buffer[1]=="/"})redraw()end
 end)
 LM.lifecycle.listen("nui_unloaded",function()ready=false end)
 SetNuiPersistent(true)
 LM.lifecycle.after(20000,function()fallback=not ready end)
end
local function requestConfig()if not settings then LM.network.send("leonidamp_chat:hello")end end
LM.lifecycle.listen("resource_started",requestConfig)
LM.lifecycle.every(2000,requestConfig)
LM.lifecycle.every(1000,panel)
LM.lifecycle.listen("resource_stopping",dismiss)
