-- The job sheet: its categories, and what is in each.
--
-- slot: the spot of a vehicle, by the game's name. price: what one costs. view: where the camera goes, see VIEWS in client.luau.
-- What there is to choose, one of these:
--   colours: every paint. `name` is the start of the game's name for it, `extra` a second part that goes with it
--   made: a list of Made in parts.luau: what it can be made of
--   choices: {the game's name, how it is drawn}
--   parts: those of this name in Models (its own) and in Common (any car)
-- under: shown below that line, as a finish under its paint. Names are in Config.text, under `parts`.

local FINISH = { { "gloss" }, { "metallic" }, { "metallic_premium" }, { "pearl" }, { "satin_solid" }, { "satin_metallic" }, { "matte_solid" }, { "matte_metallic" },
	{ "metal_brushed" }, { "metal_chrome" }, { "glitter_small_flake" }, { "glitter_medium_flake" }, { "glitter_large_flake" }, { "colorshift" } }
local RIM = { { "gloss" }, { "metallic" }, { "satin_solid" }, { "satin_metallic" }, { "matte_solid" }, { "matte_metallic" }, { "anodized" } }
local NEON = { { "white", "#f4f6ff" }, { "blue", "#2f62ff" }, { "cyan", "#35d6ff" }, { "mint", "#6dffc8" }, { "green", "#35e05a" }, { "yellow", "#ffe23d" }, { "gold", "#ffbf3d" },
	{ "orange", "#ff8226" }, { "red", "#ff2c33" }, { "pink", "#ff5fb4" }, { "purple", "#a045ff" } }
local LAMPS = { { "halogen", "#ffe9b8" }, { "halogen_warm", "#ffd78a" }, { "halogen_white", "#fff6e0" }, { "led_white", "#f7fbff" }, { "led_cool_white", "#dcebff" } }
for _, lamp in NEON do
	if lamp[1] ~= "white" then
		table.insert(LAMPS, lamp)
	end
end
local TINTS = { { "black_05", "#0b0c0d" }, { "black_10", "#141617" }, { "black_20", "#212426" }, { "black_30", "#303437" }, { "black_40", "#3f4447" }, { "black_50", "#505659" }, { "black_60", "#636a6d" }, { "black_70", "#798185" },
	{ "blue_50", "#2c4f8f" }, { "cyan_50", "#2f8ea0" }, { "green_50", "#2f7a48" }, { "yellow_50", "#b39b2c" }, { "orange_50", "#b4662a" }, { "red_50", "#9a2c30" }, { "pink_50", "#b34f86" }, { "purple_50", "#5f3b92" } }
local FLAMES = { { "blue", "#2f62ff" }, { "cyan", "#35d6ff" }, { "green", "#35e05a" }, { "lime_green", "#9be32b" }, { "yellow", "#ffe23d" }, { "red", "#ff2c33" }, { "hotpink", "#ff2f9b" }, { "pink", "#ff8fc6" }, { "purple", "#a045ff" }, { "violet", "#6d3bff" }, { "white", "#f4f6ff" } }
local function sizes()
    local options=table.create(33)
    for delta=-15,17 do
        local direction=delta<0 and "decrease" or "increase"
        options[delta+16]={string.format("%s_%02d",direction,math.abs(delta))}
    end
    return options
end

Drawers = {
	{ id = "paint", icon = "paint", view = "front34", lines = {
		{ id = "main", slot = "paint1_colour", price = 900, colours = true, name = "cmn_paint1_colour_", extra = { "paint1_specular", "cmn_paint1_specular_" } },
		{ id = "mainFinish", slot = "paint1_type", price = 400, choices = FINISH, name = "cmn_paint1_type_", under = "main" },
		{ id = "second", slot = "paint2_colour", price = 600, colours = true, name = "cmn_paint2_colour_", extra = { "paint2_specular", "cmn_paint2_specular_" } },
		{ id = "secondFinish", slot = "paint2_type", price = 300, choices = FINISH, name = "cmn_paint2_type_", under = "second" },
		{ id = "third", slot = "paint3_colour", price = 400, colours = true, name = "cmn_paint3_colour_", extra = { "paint3_specular", "cmn_paint3_specular_" } },
		{ id = "thirdFinish", slot = "paint3_type", price = 200, choices = FINISH, name = "cmn_paint3_type_", under = "third" },
		{ id = "roofColour", slot = "respray_ext_roof_colour", price = 400, colours = true, name = "cmn_respray_ext_roof_colour_", view = "roof" },
	} },
	{ id = "livery", icon = "livery", view = "side", lines = {
		{ id = "wrap", slot = "livery", price = 1100, wraps = true, name = "cmm_livery_x_lyr1_fill_" },
		{ id = "livery", slot = "livery", price = 1200, parts = "livery" },
		{ id = "livery2", slot = "livery_layer_2", price = 800, parts = "livery2" },
	} },
	{ id = "wheels", icon = "wheel", view = "wheel", lines = {
		{ id = "rims", slot = "rims", price = 1500, parts = "rims" },
		{ id = "rimSize", slot = "wheel_rim_size", price = 600, choices = sizes(), name = "cmn_statmod_rim_size_", numbered = true, under = "rims" },
		{ id = "rimColour", slot = "respray_wheel_rim1_colour", price = 400, colours = true, name = "cmn_respray_wheel_rim1_colour_" },
		{ id = "rimFinish", slot = "respray_wheel_rim1_type", price = 200, choices = RIM, name = "cmn_respray_wheel_rim1_type_", under = "rimColour" },
		{ id = "rimColour2", slot = "respray_wheel_rim2_colour", price = 300, colours = true, name = "cmn_respray_wheel_rim2_colour_" },
		{ id = "rimColour3", slot = "respray_wheel_rim3_colour", price = 300, colours = true, name = "cmn_respray_wheel_rim3_colour_" },
		{ id = "tyres", slot = "tyres", price = 600, parts = "tyres" },
		{ id = "sidewall", slot = "tyres_sidewall_sticker", price = 120, parts = "sidewall" },
		{ id = "calipers", slot = "calipers", price = 700, parts = "calipers" },
		{ id = "caliperColour", slot = "respray_wheel_brake_caliper", price = 200, made = "brake_caliper", name = "cmn_respray_brake_caliper_" },
		{ id = "discs", slot = "brakediscs", price = 700, parts = "discs" },
	} },
	{ id = "body", icon = "body", view = "front34", lines = {
		{ id = "bonnet", slot = "bonnet", price = 900, parts = "bonnet", view = "bonnet" },
		{ id = "bumperFront", slot = "bumper_f", price = 900, parts = "bumperFront", view = "front" },
		{ id = "splitter", slot = "splitter", price = 600, parts = "splitter", view = "front" },
		{ id = "bullbar", slot = "bullbars", price = 700, parts = "bullbar", view = "front" },
		{ id = "skidplate", slot = "skidplate", price = 400, parts = "skidplate", view = "front" },
		{ id = "intakes", slot = "intakes", price = 1500, parts = "intakes", view = "bonnet" },
		{ id = "skirts", slot = "skirt_splitter", price = 600, parts = "skirts", view = "side" },
		{ id = "mirrors", slot = "wing_mirrors", price = 300, parts = "mirrors", view = "front34" },
		{ id = "roof", slot = "roof_attachments", price = 700, parts = "roof", view = "roof" },
		{ id = "bumperRear", slot = "bumper_r", price = 900, parts = "bumperRear", view = "rear" },
		{ id = "diffuser", slot = "diffuser", price = 600, parts = "diffuser", view = "rear" },
		{ id = "exhaust", slot = "exhaust", price = 800, parts = "exhaust", view = "rear" },
		{ id = "spoiler", slot = "spoiler", price = 900, parts = "spoiler", view = "rear34" },
		{ id = "truckbed", slot = "truckbed_accessories", price = 700, parts = "truckbed", view = "rear34" },
		{ id = "towing", slot = "towing", price = 300, parts = "towing", view = "rear" },
	} },
	{ id = "materials", icon = "materials", view = "front34", lines = {
		{ id = "ofBonnet", slot = "respray_ext_bonnet", price = 700, made = "ext_bonnet", name = "cmn_respray_ext_bonnet_", view = "bonnet" },
		{ id = "ofBumperFront", slot = "respray_ext_bumper_f", price = 450, made = "ext_bumper_f", name = "cmn_respray_ext_bumper_f_", view = "front" },
		{ id = "ofBumperRear", slot = "respray_ext_bumper_r", price = 450, made = "ext_bumper_r", name = "cmn_respray_ext_bumper_r_", view = "rear" },
		{ id = "ofMirrors", slot = "respray_ext_mirrors", price = 250, made = "ext_mirrors", name = "cmn_respray_ext_mirrors_" },
		{ id = "ofTrim", slot = "respray_ext_trim1", price = 350, made = "ext_trim1", name = "cmn_respray_ext_trim1_" },
		{ id = "ofSpoiler", slot = "respray_ext_spoiler_body", price = 350, made = "ext_spoiler_body", name = "cmn_respray_ext_spoiler_body_", view = "rear34" },
		{ id = "ofExhaust", slot = "respray_eng_exh_tips", price = 250, made = "eng_exh_tips", name = "cmn_respray_eng_exh_tips_", view = "rear" },
	} },
	{ id = "lights", icon = "light", view = "front", lines = {
		{ id = "headlights", slot = "headlights", price = 350, choices = LAMPS, name = "cmn_lightmod_c_headlights_" },
		{ id = "neonSide", slot = "neonlights_side", price = 500, choices = NEON, name = "cmn_lightmod_neonlights_side_", view = "side" },
		{ id = "neonFront", slot = "neonlights_front", price = 300, choices = NEON, name = "cmn_lightmod_neonlights_front_" },
		{ id = "neonBack", slot = "neonlights_back", price = 300, choices = NEON, name = "cmn_lightmod_neonlights_back_", view = "rear" },
		{ id = "tint", slot = "window_tints", price = 400, choices = TINTS, name = "cmn_window_tints_", view = "side" },
		{ id = "roofLights", slot = "lights_roof", price = 500, parts = "roofLights", view = "roof" },
		{ id = "flames", slot = "exhaust_vfx", price = 600, choices = FLAMES, name = "cmn_exhaust_vfx_colorized_flames_", view = "rear" },
	} },
	{ id = "inside", icon = "seat", view = "inside", lines = {
		{ id = "inside1", slot = "respray_int_swatch1_colour", price = 350, colours = true, name = "cmn_respray_int_swatch1_colour_" },
		{ id = "inside2", slot = "respray_int_swatch2_colour", price = 300, colours = true, name = "cmn_respray_int_swatch2_colour_" },
		{ id = "inside3", slot = "respray_int_swatch3_colour", price = 250, colours = true, name = "cmn_respray_int_swatch3_colour_" },
		{ id = "inside4", slot = "respray_int_swatch4_colour", price = 250, colours = true, name = "cmn_respray_int_swatch4_colour_" },
		{ id = "stitching", slot = "respray_int_stitching", price = 150, colours = true, name = "cmn_respray_int_stitching_colour_" },
		{ id = "seats", slot = "seats", price = 900, parts = "seats", view = "seats" },
		{ id = "steering", slot = "steering", price = 400, parts = "wheel" },
		{ id = "shifter", slot = "interior_shifter_head", price = 120, parts = "shifter" },
		{ id = "cage", slot = "rollcage", price = 1100, parts = "cage", view = "seats" },
	} },
	{ id = "power", icon = "power", view = "engine", lines = {
		{ id = "engine", slot = "engine", price = 3000, choices = { { "1" }, { "2" }, { "3" }, { "4" } }, name = "cmn_statmod_engine", numbered = true },
		{ id = "boost", slot = "boost", price = 3500, choices = { { "turbo_1" }, { "turbo_2" }, { "turbo_3" }, { "supercharger_1" }, { "supercharger_2" }, { "supercharger_3" } }, name = "cmn_statmod_induction_" },
		{ id = "airFilter", slot = "airfilter", price = 800, choices = { { "01" }, { "02" }, { "03" } }, name = "cmn_statmod_airfilter_", numbered = true },
	} },
}
