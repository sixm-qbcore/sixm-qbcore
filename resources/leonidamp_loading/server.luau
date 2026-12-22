-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- A player's loading screen gave up (client.luau, `giveUp`): said in the console, so that the staff hear of it.
-- It comes from a player's game, so nothing else is done with it.
local why={
    core="leonidamp_core doesn't run in their game: look above for its errors, and in their own console",
    characters="leonidamp_core never sent them their characters: look above for its errors",
}
local heard={} -- player number -> when; one game can't fill the console
LM.network.listen("leonidamp_loading:gaveUp",function(source,cause)
    local reason=type(cause)=="string" and why[cause]
    if not reason or heard[source] and now()-heard[source]<60 then return end
    heard[source]=now()
    print("loading screen: player #"..source.." waited in vain. "..reason..".")
end)
LM.lifecycle.listen("player_left",function(p) heard[p.id]=nil end)
