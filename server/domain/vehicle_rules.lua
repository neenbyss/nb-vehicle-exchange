-- server/domain/vehicle_rules.lua - pure rules about which vehicles can be traded and how garage rows map to the registry.
VehicleRules = {}

---@param vehicle table|nil
---@param ctx { openNegotiation?: boolean, activeListing?: boolean, consignment?: boolean, ownerIdentifier?: string }
---@return boolean ok, string|nil error
function VehicleRules.canSell(vehicle, ctx)
    ctx = ctx or {}
    if not vehicle then return false, 'vehicle_missing' end
    if vehicle.ownerType ~= 'player' then return false, 'vehicle_not_owned' end
    if ctx.ownerIdentifier and vehicle.ownerRef ~= ctx.ownerIdentifier then return false, 'vehicle_not_owned' end
    if vehicle.registrationStatus and vehicle.registrationStatus ~= 'active' then return false, 'vehicle_restricted' end
    if vehicle.transferStatus == 'restricted' then return false, 'vehicle_restricted' end
    if vehicle.transferStatus == 'consignment' or ctx.consignment then return false, 'vehicle_in_consignment' end
    if vehicle.transferStatus == 'locked' then return false, 'vehicle_locked' end
    if ctx.openNegotiation then return false, 'vehicle_in_deal' end
    if ctx.activeListing then return false, 'vehicle_in_deal' end
    return true, nil
end

---Condition values are percentages; anything outside 0-100 would not fit the column, so it is clamped.
local function clampPercent(value)
    value = tonumber(value)
    if not value then return nil end
    return math.max(0, math.min(100, value))
end

-- Garage adapters store the whole vehicle property table (colors, fuel, wheel type...); only these are upgrades.
local UPGRADE_PROPS = {
    engine = 'modEngine', brakes = 'modBrakes', transmission = 'modTransmission',
    suspension = 'modSuspension', armor = 'modArmor', turbo = 'modTurbo', wheels = 'modFrontWheels',
}
local BODY_PROPS = {
    'modSpoilers', 'modFrontBumper', 'modRearBumper', 'modSideSkirt', 'modExhaust', 'modFrame',
    'modGrille', 'modHood', 'modFender', 'modRightFender', 'modRoof',
}

local function isVehicleProps(mods)
    if mods.plate ~= nil or mods.model ~= nil then return true end
    for _, prop in pairs(UPGRADE_PROPS) do
        if mods[prop] ~= nil then return true end
    end
    for _, prop in ipairs(BODY_PROPS) do
        if mods[prop] ~= nil then return true end
    end
    return false
end

---Reduces stored vehicle properties to installed upgrades: { engine = level, turbo = true, ... }.
---A table that is not a property dump is already in that shape and is returned unchanged.
---@param mods table|nil
---@return table|nil
function VehicleRules.upgrades(mods)
    if type(mods) ~= 'table' or not isVehicleProps(mods) then return mods end
    local installed = {}
    for name, prop in pairs(UPGRADE_PROPS) do
        local value = mods[prop]
        if value == true then
            installed[name] = true
        -- Mod indexes start at 0 and -1 means stock.
        elseif type(value) == 'number' and value >= 0 then
            installed[name] = name == 'wheels' and true or math.floor(value) + 1
        end
    end
    for _, prop in ipairs(BODY_PROPS) do
        if type(mods[prop]) == 'number' and mods[prop] >= 0 then
            installed.body = true
            break
        end
    end
    return installed
end

---Maps a garage adapter unit into the registry columns.
---@param unit table
---@return table
function VehicleRules.fromGarageUnit(unit)
    return {
        plate = Rules.displayPlate(unit.plate),
        plateNorm = Rules.normalizePlate(unit.plate),
        model = tostring(unit.model or ''):lower(),
        modelHash = tonumber(unit.modelHash) or nil,
        mods = type(unit.props) == 'table' and unit.props or nil,
        vehicleRef = unit.unitId ~= nil and tostring(unit.unitId) or nil,
        color = unit.color,
        mileage = tonumber(unit.mileage),
        engineHealth = clampPercent(unit.engineHealth),
        bodyHealth = clampPercent(unit.bodyHealth),
    }
end

---Default transfer status of a newly registered vehicle.
---@return string
function VehicleRules.defaultTransferStatus()
    return 'available'
end

---Events that count as a transfer of ownership for the public counter.
---@param eventType string
---@return boolean
function VehicleRules.isOwnershipChange(eventType)
    return eventType == 'purchase' or eventType == 'sale' or eventType == 'transfer' or eventType == 'dealer_out' or eventType == 'dealer_intake'
end

---Events visible in the public history when the server allows it.
---@param eventType string
---@return boolean
function VehicleRules.isPublicEvent(eventType)
    return eventType == 'registered' or eventType == 'imported' or eventType == 'transfer' or eventType == 'sale' or eventType == 'purchase'
end

---Maps a public event to its locale key.
---@param eventType string
---@return string
function VehicleRules.eventKey(eventType)
    return 'vehicle.event.' .. tostring(eventType)
end

---Returns the condition bucket used by the interface.
---@param health number|nil
---@return string
function VehicleRules.conditionBucket(health)
    local value = tonumber(health)
    if not value then return 'unknown' end
    if value >= 85 then return 'excellent' end
    if value >= 65 then return 'good' end
    if value >= 40 then return 'fair' end
    return 'poor'
end
