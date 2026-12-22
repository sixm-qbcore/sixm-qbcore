-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- The boot swings when the server says so, in the game that runs the vehicle. And when the server has taken a
-- container away, this game tells the core that its screen is shut.

local able = type(car) == "table" and type(car.door) == "function"

LM.network.listen("leonidamp_carstorage:boot", function(object, open)
	if able and type(object) == "number" and type(open) == "boolean" then
		pcall(car.door, object, "boot", open)
	end
end)

LM.network.listen("leonidamp_carstorage:shut", function()
	LM.network.send("leonidamp:inv:close")
end)
