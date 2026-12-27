-- A place that sells one car to people with the right "vip.vehicles". Put it down with: /place add vip_showroom first
local RIGHT = "vip.vehicles"
local CAR = { model = "tulip", label = "Tulip", price = 15000 } -- model: a name of leonidamp_core/config/vehicles.luau

LM.registry.registerPlaceType("vip_showroom", { label = "VIP showroom", prompt = "See the car", radius = 3 }, function(player, place)
	if not player:confirm(CAR.label, `Buy it for {LM.currency(CAR.price)}?`) then
		return
	end
	-- They may have walked away meanwhile, or lost the role. LM.discord.at asks for the `requires` of the place, if it has one.
	if not player.source or not player:isNear(place, 6) or not LM.discord.at(player, place) then
		return
	end
	local why = LM.discord.missing(player, RIGHT)
	if why then
		return player:notify(why, "error")
	end
	-- Pays and gives in one step. It stays theirs, also without the role.
	local vehicle, reason = player:buyVehicle(CAR.model, CAR.price, "bank", { label = CAR.label })
	if not vehicle then
		return player:notify("No car: " .. tostring(reason), "error")
	end
	player:notify("It is yours. It waits in a garage.", "success")
end)
