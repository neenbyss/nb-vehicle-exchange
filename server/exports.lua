exports('GetApiVersion', function() return 1 end)

exports('IsAdmin', function(src)
    src = tonumber(src)
    return src ~= nil and src > 0 and GetPlayerName(src) ~= nil and SafeEvent.Can(src, 'admin')
end)

local function policeAllowed(src)
    src = tonumber(src) or 0
    if src > 0 and SafeEvent.Can(src, 'admin') then return true end
    local invoking = GetInvokingResource()
    if invoking and Integrations.police == 'nb-police-creator' and invoking == 'nb-police-creator' then return true end
    if src > 0 and Integrations.police == 'nb-police-creator' then
        local ok, allowed = pcall(function()
            return exports['nb-police-creator']:HasPermission(src, Config.Integrations.policePermission or 'vehicle_records')
        end)
        if ok and allowed == true then return true end
    end
    return false
end

local function buildRecord(vehicle, includeOwner)
    local events = VehicleRepository.eventsFor(vehicle.id, 100, 0)
    local plates = VehicleRepository.platesFor(vehicle.id)
    local previousPlates = {}
    for _, entry in ipairs(plates) do
        if entry.plateNorm ~= vehicle.plateNorm then previousPlates[#previousPlates + 1] = entry.plate end
    end
    local transfers, owners = {}, {}
    -- The actor of an event is the employee who handled it; whoever gave the vehicle up is named on its contract.
    local function previousOwner(event)
        local contract = event.contractId and ContractRepository.get(event.contractId)
        if not contract then return nil end
        local name = contract.sellerIdentifier and contract.sellerName or contract.dealerName
        return name and { name = name, identifier = contract.sellerIdentifier, date = event.createdAt, type = event.type } or nil
    end
    for _, event in ipairs(events) do
        if event.type == 'purchase' or event.type == 'sale' or event.type == 'transfer' or event.type == 'dealer_intake' or event.type == 'dealer_out' then
            local detail = event.details or {}
            local entry = {
                date = event.createdAt, type = event.type,
                from = type(detail.from) == 'string' and detail.from or nil,
                to = type(detail.to) == 'string' and detail.to or nil,
                actorName = includeOwner and event.actorName or nil,
                contractId = includeOwner and event.contractId or nil,
            }
            transfers[#transfers + 1] = entry
            if includeOwner then owners[#owners + 1] = previousOwner(event) end
        end
    end
    local contracts = ContractRepository.search({ vehicleId = vehicle.id, limit = 20 })
    local references = {}
    for i, contract in ipairs(contracts) do
        references[i] = { number = contract.number, type = contract.type, date = contract.completedAt or contract.createdAt, status = contract.status }
    end
    local record = {
        vehicleId = vehicle.id,
        plate = vehicle.plate,
        previousPlates = previousPlates,
        model = vehicle.model,
        modelLabel = vehicle.modelLabel,
        category = vehicle.category,
        registrationStatus = vehicle.registrationStatus,
        transferStatus = vehicle.transferStatus,
        ownerType = vehicle.ownerType,
        ownerName = vehicle.ownerName,
        transfers = transfers,
        transferCount = #transfers,
        contractReferences = references,
        updatedAt = vehicle.updatedAt,
    }
    if includeOwner then
        record.owner = { type = vehicle.ownerType, identifier = vehicle.ownerRef, name = vehicle.ownerName }
        record.previousOwners = owners
        record.plates = plates
    end
    return record
end

---Authorized vehicle record for police systems. Returns nil when the caller lacks police permission.
exports('GetVehicleRecord', function(src, plate)
    if not policeAllowed(src) then return nil end
    local vehicle = VehicleRepository.findByPlate(Rules.normalizePlate(plate))
    if not vehicle then return nil end
    return buildRecord(vehicle, true)
end)

---Full event history for an authorized police or administrative caller.
exports('GetVehicleHistory', function(src, plate)
    if not policeAllowed(src) then return nil end
    local vehicle = VehicleRepository.findByPlate(Rules.normalizePlate(plate))
    if not vehicle then return nil end
    local events = VehicleRepository.eventsFor(vehicle.id, 200, 0)
    local list = {}
    for i, event in ipairs(events) do
        list[i] = {
            id = event.id, type = event.type, origin = event.origin, createdAt = event.createdAt,
            actorName = event.actorName, contractId = event.contractId, dealerId = event.dealerId, details = event.details,
        }
    end
    return list
end)

---Public commercial data of a vehicle by plate, for any server resource.
exports('GetPublicVehicle', function(plate)
    local history = App.vehicle:publicLookup(tostring(plate or ''))
    return history
end)

---Published dealerships with their public summary.
exports('GetDealers', function()
    return App.dealer:publicList()
end)

---Vehicle record by persistent id for administrative integrations.
exports('GetVehicleById', function(vehicleId)
    local vehicle = VehicleRepository.getById(tonumber(vehicleId) or 0)
    if not vehicle then return nil end
    return buildRecord(vehicle, true)
end)
