local screen={phase="idle",connected=false,missed=0,ready=false,step=1,deadline=math.huge}
local playlist={size=0,index=0,paused=false}
local fit=if Config.fit=="contain" then "contain" else "cover"
local clips=Config.show~="logo"
local storage="leonidamp_loading_"
local function bounded(value,min,max,fallback)
    local n=tonumber(value)
    if not n or n~=n then return fallback end
    return math.clamp(n,min,max)
end
local function color(s,default)
    if type(s)=="string" and #s==7 and s:match("^#%x+$") then return s end
    return default
end
local function palette(input,minimum,maximum,defaults)
    if type(input)~="table" or #input<minimum or #input>maximum then return defaults end
    local out={}
    for i,c in input do out[i]=color(c,(defaults and defaults[i]) or "#ffffff") end
    return out
end
local function asset(path,enabled)
    if enabled and type(path)=="string" then return path end
    return ""
end
local logo=asset(Config.logo,Config.show~="clip")
local video=asset(Config.video,clips)
local music=asset(Config.music,true)
local fade=bounded(Config.arrive,0,10,5)
local function read(key)
    if type(GetResourceKvpString)~="function" then return nil end
    local ok,v=pcall(GetResourceKvpString,storage..key)
    if ok and type(v)=="string" then return v end
    return nil
end
local function save(data)
    if type(data)~="table" or type(SetResourceKvp)~="function" then return end
    local n=bounded(data.volume,0,1,nil)
    if n then pcall(SetResourceKvp,storage.."volume",string.format("%.2f",n)) end
    for _,key in {"muted","keep"} do
        if type(data[key])=="boolean" then pcall(SetResourceKvp,storage..key,if data[key] then "1" else "0") end
    end
end
local function labels()
    local result=table.clone(Config.text.en)
    local selected=Config.text[Config.locale or screen.language or "en"] or {}
    for id in result do if type(selected[id])=="string" then result[id]=selected[id] end end
    return result
end
local function tips()
    local own=(Config.text[Config.locale or screen.language or "en"] or {}).tips or Config.text.en.tips
    return if type(own)=="table" then own else {}
end
local function message(action,fields)
    local packet=fields or {}
    packet.action=action
    SendNUIMessage(packet)
end
-- The ground and the circle a config.luau of 0.4.2 came with: nobody chose them, so they follow the look.
local function own(value)
    if type(value)=="table" and #value==3 and value[1]=="#343765" and value[2]=="#2b2d52" and value[3]=="#15162b" then return nil end
    return if value=="#15162b" then nil else value
end
local function draw()
    local ground=own(Config.background)
    local visual={
        background=type(ground)=="table" and palette(ground,1,3,{"#1c1c1f","#101012","#0b0b0c"}) or nil,
        waveColours=palette(Config.waveColours,4,4,nil),
        circleColour=color(own(Config.circleColour),"#101012"),
        bars=Config.bars~=false,buttons=Config.buttons~=false,loadingLine=Config.loadingLine==true,
    }
    for k,limits in {logoSize={0.2,3},circleSize={0.4,2},waveHeight={0,3},pulse={0,3}} do
        visual[k]=bounded(Config[k],limits[1],limits[2],1)
    end
    message("open",{
        words=labels(),tips=tips(),name=Config.name,step=screen.step,accent=screen.accent,look=visual,waves=Config.waves~=false,
        logo=logo,video=video,music=music,fit=fit,dim=bounded(Config.dim,0,1,0.2),
        countdown=math.floor(bounded(Config.countdown,0,60,0)),arrive=1000*fade,
        alone=1000*bounded(Config.alone,0,60,1.5),muted=read("muted")=="1",keep=read("keep")=="1",
        volume=bounded(read("volume"),0,1,bounded(Config.volume,0,1,0.5))
    })
    if playlist.index>0 then message("clip") end
    if screen.ready then message("ready",{late=not screen.joined}) end
end

local function status(visible)
    local ok,data
    if screen.departing then ok,data=pcall(LM.core.loadingScreen,visible,0,1000*fade)
    else ok,data=pcall(LM.core.loadingScreen,visible,tonumber(Config.quiet) or 0) end
    return if ok and type(data)=="table" then data else {}
end
local function focus()
    if type(input.overlay_busy)=="function" and input.overlay_busy() then return end
    SetNuiFocusKeepInput(false)
    SetNuiFocus(true,true)
end
local function part(i,op,options)
    if type(call)~="function" then return false end
    local ok,result=pcall(call,"leonidamp_loading_clip_"..i,"part",op,options)
    return ok and result
end
local function all(op,options)
    for i=1,playlist.size do part(i,op,options) end
end
local function signal(event,index,at)
    if screen.phase~="visible" or type(index)~="number" or index%1~=0 or index<1 or index>playlist.size then return false end
    local previous=playlist.index
    if event=="started" and previous~=index then
        playlist.index=index
        if previous>0 then part(previous,"hide") end
    elseif event=="ending" and index==previous and not playlist.paused and type(at)=="number" then
        if playlist.size==1 then part(index,"again")
        else
            part(index%playlist.size+1,"arm",{at=at})
            part(index,"leave",{at=at})
        end
    end
    return true
end
if type(provide)=="function" then provide("clip",signal) end
local function close()
    if screen.phase~="visible" then return end
    screen.phase="closed"
    all("stop")
    message("stop")
    SetNuiFocus(false,false)
    status(false)
    if type(SetNuiVisible)=="function" then SetNuiVisible(false) end
end
local function begin()
    screen.phase="visible"
    screen.shown=true
    screen.start=now()
    if type(SetNuiRect)=="function" then SetNuiRect(0,0,1,1,true) end
    draw()
    focus()
end
local function pause(data)
    if screen.phase~="visible" or screen.departing or type(data)~="table" then return end
    if type(data.paused)~="boolean" or data.paused==playlist.paused then return end
    playlist.paused=data.paused
    if playlist.index==0 then return end
    if playlist.paused then all("cancel") end
    part(playlist.index,if playlist.paused then "pause" else "play")
end
local function leaving(data)
    if screen.phase~="visible" or screen.departing then return end
    screen.departing=true
    screen.deadline=now()+fade+5
    status(screen.connected)
    local values=if type(data)=="table" then data else {}
    all("fade",{ms=bounded(values.ms,0,10000,900),wait=bounded(values.wait,0,5000,0)})
end
-- The way there, as this game sees it: 1 the core isn't running yet, 2 it waits for the server's settings,
-- 3 for the list of characters, 4 all is there.
local function reached(data)
    if screen.joined or data.joined then return 4 end
    if next(data)==nil then return 1 end
    return if data.language==nil then 2 else 3
end
local function dismiss()
    if not screen.card then return end
    screen.card=nil
    message("stop")
    if type(SetNuiVisible)=="function" then SetNuiVisible(false) end
end
-- `giveUp` seconds and the game still isn't ready: the screen would hide a broken server for good.
local function giveUp(data)
    screen.joined=screen.joined or data.joined==true
    -- Never before the way in has shown: `most` is the owner's word on how long loading may take.
    local most=bounded(Config.most,10,3600,120)
    local limit=bounded(Config.giveUp,0,7200,math.max(90,most+30))
    if limit>0 then limit=math.max(limit,most+15) end
    if not screen.shown or screen.joined or screen.told or limit==0 or now()-screen.start<limit then return false end
    screen.told=true
    close()
    local cause=if next(data)==nil then "core" else "characters"
    print("the loading screen gave up after "..math.floor(limit).." s: "..(if cause=="core"
        then "leonidamp_core doesn't answer in this game" else "the list of characters never came"))
    if type(ui)=="table" and type(ui.notify)=="function" then pcall(ui.notify,labels().gaveUp,15000) end
    LM.network.send("leonidamp_loading:gaveUp",cause)
    -- Beside it, which step never came: without the mouse, and only for as long as the words stay.
    if screen.connected then
        screen.card=now()+15
        if type(SetNuiVisible)=="function" then SetNuiVisible(true) end
        message("failed",{words=labels(),name=Config.name,step=reached(data)})
    end
    return true
end
local function step()
    if screen.phase=="idle" then
        if status(nil).joined then screen.phase="closed"
        elseif clips and part(1,"hello")==true then begin() end
    end
    -- Gone before the game was ready (Enter after `most`, a broken page): they still read why if it never is.
    if screen.phase=="closed" and screen.shown and not screen.joined and not screen.told then giveUp(status(nil)) end
    if screen.card and (now()>screen.card or status(nil).joined) then dismiss() end
    if screen.phase~="visible" then return end
    local data=status(screen.connected)
    if giveUp(data) then return end
    local elapsed=now()-screen.start
    if not screen.connected then
        if elapsed>20 then close() end
        return
    end
    screen.missed+=1
    if screen.missed>20 or now()>screen.deadline then return close() end
    message("alive")
    if type(data.language)=="string" and data.language~=screen.language then
        screen.language=data.language
        if not Config.locale then message("words",{words=labels(),tips=tips()}) end
    end
    local accent=color(Config.accent,color(data.accent))
    if accent~=screen.accent and next(data)~=nil then
        screen.accent=accent
        message("theme",{accent=accent or false})
    end
    local at=math.max(screen.step,reached(data)) -- a core that restarts takes nothing back
    if at~=screen.step then
        screen.step=at
        message("step",{at=at})
    end
    if not screen.ready and (data.joined or elapsed>bounded(Config.most,10,3600,120)) then
        screen.ready=true
        message("ready",{late=not data.joined})
    end
    if not IsNuiFocused() then focus() end
    while clips and playlist.size<64 and part(playlist.size+1,"hello")==true do
        playlist.size+=1
        part(playlist.size,"load",{fit=fit})
    end
    all("alive")
    if playlist.index==0 and playlist.size>0 and not playlist.paused then
        playlist.index=1
        part(1,"play")
        message("clip")
    end
end

local first=status(nil)
screen.accent=color(Config.accent,color(first.accent))
if first.joined then screen.phase="closed"
elseif #logo+#video+#music>0 then begin() end

local handlers={
    hello=function() screen.connected=true screen.missed=0 end,
    alive=function() screen.missed=0 end,
    close=close,media=pause,leaving=leaving,save=save
}
for key,handler in handlers do
    local fn=handler
    RegisterNUICallback(key,function(data,respond)
        if key=="save" then fn(data) end
        respond({ok=true})
        if key~="save" then fn(data) end
    end)
end
LM.lifecycle.listen("nui_ready",function(reloaded)
    if reloaded and screen.phase=="visible" then draw() end
end)
LM.lifecycle.listen("resource_stopping",function() close() dismiss() end)
LM.lifecycle.every(500,step)
