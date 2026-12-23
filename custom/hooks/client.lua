-- custom/hooks/client.lua — owner integration points on the client. Safe defaults; replace the bodies
-- to connect your fuel or vehicle-keys resource.
Hooks = {}

---@param vehicle number
---@param level number 0-100
function Hooks.setFuel(vehicle, level)
    Entity(vehicle).state:set('fuel', level, true)
    SetVehicleFuelLevel(vehicle, level + 0.0)
end

---@param vehicle number
---@return number
function Hooks.getFuel(vehicle)
    return Entity(vehicle).state.fuel or GetVehicleFuelLevel(vehicle)
end
