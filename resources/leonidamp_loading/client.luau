local screen={phase="idle",connected=false,missed=0,ready=false,deadline=math.huge}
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
local function message(action,fields)
    local packet=fields or {}
    packet.action=action
    SendNUIMessage(packet)
end
local function draw()
    local visual={
        background=palette(Config.background,1,3,{"#343765","#2b2d52","#15162b"}),
        waveColours=palette(Config.waveColours,4,4,nil),
        circleColour=color(Config.circleColour,"#15162b"),
        bars=Config.bars~=false,buttons=Config.buttons~=false,loadingLine=Config.loadingLine==true,
    }
    for k,limits in {logoSize={0.2,3},circleSize={0.4,2},waveHeight={0,3},pulse={0,3}} do
        visual[k]=bounded(Config[k],limits[1],limits[2],1)
    end
    message("open",{
        words=labels(),accent=screen.accent,look=visual,waves=Config.waves~=false,
        logo=logo,video=video,music=music,fit=fit,dim=bounded(Config.dim,0,1,0.2),
        countdown=math.floor(bounded(Config.countdown,0,60,0)),arrive=1000*fade,
        alone=1000*bounded(Config.alone,0,60,1.5),muted=read("muted")=="1",keep=read("keep")=="1",
        volume=bounded(read("volume"),0,1,bounded(Config.volume,0,1,0.5))
    })
    if playlist.index>0 then message("clip") end
    if screen.ready then message("ready") end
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
local function step()
    if screen.phase=="idle" then
        if status(nil).joined then screen.phase="closed"
        elseif clips and part(1,"hello")==true then begin() end
    end
    if screen.phase~="visible" then return end
    local data=status(screen.connected)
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
        if not Config.locale then message("words",{words=labels()}) end
    end
    local accent=color(Config.accent,color(data.accent))
    if accent~=screen.accent and next(data)~=nil then
        screen.accent=accent
        message("theme",{accent=accent or false})
    end
    if not screen.ready and (data.joined or elapsed>bounded(Config.most,10,3600,120)) then
        screen.ready=true
        message("ready")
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
LM.lifecycle.listen("resource_stopping",close)
LM.lifecycle.every(500,step)
