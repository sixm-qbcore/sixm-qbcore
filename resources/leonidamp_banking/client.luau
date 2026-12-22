-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- The game's own cash machines (Config.gameAtms): our prompt at the one the player stands at. The server decides the
-- rest. A runtime without `atm.near` (build 196 is one) does nothing here.
if (Config.gameAtms~=true and Config.gameAtms~="auto") or type(atm)~="table" or type(atm.near)~="function" then return end
local OWNER="leonidamp_banking"
local machine
-- "auto": the server says whether the game's own cash machine is off, or two of them would answer.
local ours=Config.gameAtms==true
local function leave()
    if machine then LM.core.prompt(OWNER,false) end
    machine=nil
end
local function text()
    local words=Config.text[LM.locale(Config.locale)] or Config.text.en
    return words.atmPrompt or Config.text.en.atmPrompt
end
local function seated() return type(car)=="table" and type(car.health)=="function" and car.health()~=nil end
-- It asks the game: a few times a second is enough.
LM.lifecycle.every(250,function()
    if not ours or not LM.players.isLoaded() or seated() then return leave() end
    local ok,at=pcall(atm.near,1.5)
    if ok and type(at)=="table" and tonumber(at.x) and tonumber(at.y) and tonumber(at.z) then machine=at else leave() end
end)
-- The prompt lasts while it is asked for, and says whether its key was pressed.
LM.lifecycle.listen("tick",function()
    if machine and LM.core.prompt(OWNER,text())==true then
        LM.network.send("leonidamp_banking:machine",machine.x,machine.y,machine.z)
    end
end)
if not ours then
    LM.network.listen("leonidamp_banking:machines",function(on) ours=on==true end)
    LM.lifecycle.listen("resource_started",function() LM.network.send("leonidamp_banking:machines") end)
end
LM.lifecycle.listen("resource_stopping",leave)
