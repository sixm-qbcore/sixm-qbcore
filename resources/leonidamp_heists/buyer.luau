-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- A place that buys what heists give: things out, dirty money in, one operation of the core.
if next(Config.buyer) == nil then return end
local say = Heist.say
LM.registry.registerPlaceType("valuables_buyer", {
	radius = 2, blip = Config.blips.buyer ~= false, icon = Config.blips.buyer or nil, ped = "random", group = "heist",
	label = function() return say("buyer") end, prompt = function() return say("buyerPrompt") end,
	description = function() return say("buyerHelp") end,
}, function(p, place)
	if not LM.events.cooldown(p.source, "buyer", Config.pause) then return end
	if not Heist.free(p) then return p:notify(say("notAble"), "error") end
	local take, total = {}, 0
	for name, price in Config.buyer do
		local count = p:itemCount(name)
		if count > 0 then
			table.insert(take, { name = name, count = count })
			total += count * price
		end
	end
	if total <= 0 then return p:notify(say("buyerNothing"), "info") end
	table.sort(take, function(a, b) return a.name < b.name end)
	local offer = say("buyerOffer", { what = Loot.words({ money = 0, items = take }), money = LM.currency(total) })
	if not LM.ui.confirm(p, say("buyer"), offer) then return end
	if not p.source or not Heist.free(p) or not LM.character.isNear(p, place, place.radius + 3) then return end
	if not LM.discord.at(p, place) then return end
	-- Exactly what was offered: if some of it is gone meanwhile, nothing changes hands.
	local sold = LM.inventory.exchange(p, { take = take, money = total, account = "dirty" }, say("buyer"))
	if sold then p:notify(say("buyerPaid", { money = LM.currency(total) }), "success")
	else p:notify(say("failed"), "error") end
end)
