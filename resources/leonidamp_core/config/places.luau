-- Starter job network. Positions use Gellhorn route points and the marina spawn.
-- Edit here before first deployment. Static places never write player or /place records.
Config.places = {}
local function add(kind, name, label, x, y, z, icon, colour, options, heading)
    local data = options or {}
    data.icon, data.colour = icon, colour
    if icon then data.seen = "everyone" else data.blip = false end
    table.insert(Config.places, {
        type = kind, name = name, label = label, x = x, y = y, z = z,
        heading = heading or 0, data = data,
    })
end
local function bay(name, x, y, z, heading)
    add("vehiclespawn", name, "Vehicle bay", x, y, z, nil, nil, nil, heading)
end

add("jobcenter", "gellhorn", "Job Center", -6729.33,2313.32,18.57, "blip_marker_star","yellow")
add("office", "central", "Company management", -6721.33,2313.32,18.57, "blip_location_bank","purple")
add("delivery", "depot", "Courier depot", -6723.49,2211.06,17.92, "blip_van","yellow")
add("bank", "central", "Gellhorn Bank", -7083.55,2102.32,16.22, "blip_location_bank","green")
add("shop", "general", "General store", -6972.62,1987.07,22.28, "blip_store_convenience","teal",{stock="general"})
add("garage", "central", "Public garage", -6566.39,2057.20,18.68, "blip_garage","white")
bay("central",-6572.39,2054.45,18.68,115)
add("dealership", "autos", "Car dealership", -6448.92,2271.74,22.26, "blip_tips_car_premium","yellow",{garage="central"})
bay("autos",-6452.92,2265.74,22.26,145)
add("repair_shop", "customs", "Mechanic workshop", -6818.67,2097.52,17.92, "blip_store_mod_vehicle","teal",{company="mechanic"})
add("shop", "tools", "Hardware and repair kits", -6776.71,1976.90,15.73, "blip_store_convenience","white",{stock="hardware"})

add("jobcenter", "marina", "Marina job center", -41.07,43.54,2.79, "blip_marker_star","yellow")
add("fishing", "marina", "Marina fishing", -33.07,43.54,2.79, "blip_activity_fishing","teal")
add("shop", "tackle", "Fishing rods and tools", -33.07,35.54,2.79, "blip_store_convenience","white",{stock="hardware"})
add("fish_market", "quay", "Fish market", -41.07,35.54,2.79, "blip_store_food","green")

local function station(job, title, icon, colour, x,y,z, emergency)
    add("duty",job,title.." - Duty",x,y,z,icon,colour,{job=job})
    add("fleet",job,title.." - Vehicles",x+8,y,z,"blip_garage",colour,{job=job})
    bay(job,x+15,y,z,90)
    if emergency then
        add("armoury",job,title.." - Equipment",if job=="ambulance" then x else x-7,if job=="ambulance" then y-7 else y,z,nil,nil,{job=job,stock=job})
    end
end
station("taxi","Taxi stand","blip_taxi","yellow",-6910.36,2238.68,17.92,false)
station("police","Police","blip_location_police_station","white",-6937.61,2080.54,17.92,true)
station("ambulance","EMS","blip_marker_heart","red",-6658.69,1290.57,18.74,true)
add("hospital","medical","Hospital",-6658.69,1298.57,18.74,nil,nil)
