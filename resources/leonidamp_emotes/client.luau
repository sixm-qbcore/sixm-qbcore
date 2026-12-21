local prefix="leonidamp_emotes:"
local menuKey,stopKey
local supported=type(anim)=="table" and type(anim.play)=="function"
local function cancel()
    if supported then anim.stop() end
end
local function start(dict,clip,duration)
    if not supported then return LM.network.send(prefix.."hello",false) end
    if type(dict)~="string" or type(clip)~="string" then return end
    local options={mode="loop",cancel_on_move=true}
    if type(duration)=="number" then options.mode,options.duration="once",duration end
    anim.play(dict,clip,options)
end
local function pressed(code)
    return type(code)=="string" and #code>0 and input.has_key(code) and input.pressed(code)
end
LM.network.listen(prefix.."keys",function(keys)
    if type(keys)=="table" then menuKey,stopKey=keys.menu,keys.stop end
end)
LM.network.listen(prefix.."play",start)
LM.network.listen(prefix.."stop",cancel)
LM.lifecycle.listen("resource_started",function() LM.network.send(prefix.."hello",true) end)
LM.lifecycle.listen("tick",function()
    if not LM.ready() or input.overlay_busy() then return end
    if supported and pressed(stopKey) and anim.playing() then cancel()
    elseif pressed(menuKey) then LM.network.send(prefix.."menu") end
end)
