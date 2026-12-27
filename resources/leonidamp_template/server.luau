-- Tutorial resource. Let the core settle purchases and transfers atomically.
local function dictionary()
    return Config.text[LM.locale(Config.locale)] or Config.text.en
end
local message = LM.messages(dictionary, Config.text.en)
local function label(key)
    return function() return message(key) end
end
local function reject(actor, reason, override)
    local words = dictionary()
    local detail = if override then message(override) else words.reasons[reason] or words.failed
    LM.ui.notify(actor, detail, "error")
end

local sales = 0
local function purchase(actor, stand)
    local quote = {price = LM.currency(Config.price)}
    if not LM.ui.confirm(actor, message("stand"), message("question", quote)) then return end
    if not LM.character.isNear(actor, stand, Config.reach) then
        return reject(actor, nil, "tooFar")
    end
    -- `requires` of the place, once more: the question was open for a while.
    if not LM.discord.at(actor, stand) then return end
    local basket = {{name="flyer", price=Config.price, count=1}}
    local paid, reason = LM.inventory.buy(actor, basket, "cash", message("item"))
    if not paid then return reject(actor, reason) end
    sales += 1
    LM.ui.notify(actor, message("took"), "success")
end

local function transfer(context, options)
    local from, to = context.player, options.player
    if to == from or not LM.character.isNear(from, to, Config.reach) then
        return reject(from, nil, "tooFar")
    end
    local sent, why = LM.inventory.giveItem(from, to, "flyer", 1)
    if not sent then
        return reject(from, why, if why == "not_enough_items" then "noFlyer" else nil)
    end
    LM.ui.notify(from, message("gave", {name=to.fullname}), "success")
    LM.ui.notify(to, message("got", {name=from.fullname}))
end

LM.registry.registerItem("flyer", {weight=5, label=label("item"), description=label("itemHelp")})
LM.registry.registerUsableItem("flyer", function(actor)
    LM.ui.notify(actor, message("read"))
end)
LM.registry.registerPlaceType("flyerstand", {
    radius=2, group="shops", prompt=label("standPrompt"), label=label("stand"),
}, purchase)
LM.events.registerCommand("giveflyer", {
    playersOnly=true, args={{type="player", name="player"}}, help=label("giveHelp"),
}, transfer)
LM.events.registerCallback("count", function()
    return message("count", {count=sales})
end)
