-- UI calls never cross the client/server boundary.
for _, name in {"prompt", "blipKinds", "roadHud", "clearScreen", "task", "loadingScreen",
    "vitals", "voicePulse", "vehicleHud", "worldLabels", "keeperPose", "keeperAimed", "holdNumbers"} do
    local key = name
    provide(key, function(...)
        return call("leonidamp_core", key, ...)
    end)
end
