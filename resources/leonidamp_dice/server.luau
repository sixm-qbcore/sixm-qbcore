-- Commands stay local because SDK callbacks cannot cross resource boundaries.
local events = LM.events
local function message(id, data)
    local dictionary = Config.text[LM.locale(Config.locale)] or Config.text.en
    local template = dictionary[id] or Config.text.en[id]
    if not data then return template end
    local text, err = LM.lib.format(template, data)
    assert(text, err or "Missing LeonidaMP formatter")
    return text
end

local function draw(pair)
    if not pair then
        local face = if math.random(2) == 1 then "heads" else "tails"
        return "coinTag", message("tosses", {side = message(face)})
    end
    local rolls = table.create(pair.count)
    local sum = 0
    for index = 1, pair.count do
        local face = math.random(1, pair.limit)
        rolls[index] = tostring(face)
        sum += face
    end
    local label = table.concat(rolls, " + ")
    if pair.count > 1 then label ..= " = " .. tostring(sum) end
    return "tag", message("rolls", {dice = tostring(pair.count) .. "d" .. tostring(pair.limit), result = label})
end

local function play(actor, expression)
    local pair
    if expression then
        local reason
        pair, reason = LM.lib.boundedPair(string.lower(expression), "d", Config.maxDice, Config.maxSides)
        if not pair then
            if reason then print("[dice] " .. tostring(reason)) end
            return actor:notify(message("how", {dice = Config.maxDice, sides = Config.maxSides}), "error")
        end
    end
    local state = actor.metadata
    if state.cuffed or state.isDead then return actor:notify(message("unable"), "warning") end
    local id = actor.source
    if not events.cooldown(id, "throw", Config.pause) then return actor:notify(message("slowDown"), "warning") end
    local audience, reason = LM.core.audience(id, Config.range)
    if not audience then
        print("[dice] audience unavailable: " .. tostring(reason))
        return actor:notify(message("unable"), "warning")
    end
    local badge, body = draw(pair)
    local event = {
        author_id = id, author = actor.fullname, kind = "me", text = body,
        tag = {color = Config.color, text = message(badge)},
    }
    for _, recipient in audience do net.emit(recipient, "chat:add", event) end
    if Config.log then print(string.format("[dice] #%d %s %s", id, actor.fullname, body)) end
end

events.registerCommand("coin", {
    playersOnly = true, help = function() return message("helpCoin") end,
}, function(ctx) play(ctx.player, nil) end)

events.registerCommand("roll", {
    playersOnly = true, help = function() return message("helpRoll") end,
    args = {{name = "dice", optional = true, type = "string", help = "2d6"}},
}, function(ctx, args) play(ctx.player, args.dice or Config.dice) end)
