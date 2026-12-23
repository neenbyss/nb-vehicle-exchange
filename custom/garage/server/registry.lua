-- custom/garage/server/registry.lua - no external garage: the resource's own vehicle registry is the source of truth.
if Integrations.garage ~= 'registry' then return end

Garage = { name = 'registry' }

local function toUnit(vehicle)
    return {
        unitId = vehicle.vehicleRef or ('registry:' .. tostring(vehicle.id)),
        ownerIdentifier = vehicle.ownerRef,
        plate = vehicle.plate,
        model = vehicle.model,
        props = vehicle.mods,
        garage = Config.Transfer.defaultGarage,
        state = 'garaged',
        color = vehicle.color,
        mileage = vehicle.mileage,
        engineHealth = vehicle.engineHealth,
        bodyHealth = vehicle.bodyHealth,
        registryId = vehicle.id,
    }
end

function Garage.listVehicles(identifier)
    local list = {}
    for _, vehicle in ipairs(VehicleRepository.listByOwner('player', identifier)) do
        list[#list + 1] = toUnit(vehicle)
    end
    return list
end

function Garage.findByPlate(identifier, plateNorm)
    local vehicle = VehicleRepository.getByPlateNorm(plateNorm)
    if not vehicle or vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= identifier then return nil end
    return toUnit(vehicle)
end

function Garage.findByPlateAny(plateNorm)
    local vehicle = VehicleRepository.getByPlateNorm(plateNorm)
    if not vehicle then return nil, nil end
    return toUnit(vehicle), vehicle.ownerType == 'player' and vehicle.ownerRef or nil
end

function Garage.transfer()
    return true, nil
end

function Garage.takeOwnership()
    return true, nil
end

function Garage.deliver(_, data)
    return true, data and data.unitId or nil, nil
end

function Garage.renamePlate()
    return true, nil
end
