-- server/services/vehicle.lua - persistent vehicle registry, imports from the garage, history visibility and corrections.
VehicleService = {}
VehicleService.__index = VehicleService

function VehicleService.new(deps)
    return setmetatable({
        vehicles = deps.vehicles,
        catalog = deps.catalog,
        valuation = deps.valuation,
        negotiations = deps.negotiations,
        inventory = deps.inventory,
        audit = deps.audit,
    }, VehicleService)
end

local function now()
    return os.time()
end

---@param vehicle table
---@param details table
function VehicleService:event(vehicleId, eventType, origin, actor, details, opts)
    return self.vehicles.addEvent(vehicleId, eventType, origin, actor or {}, {
        dealerId = opts and opts.dealerId,
        contractId = opts and opts.contractId,
        details = details,
    })
end

---Registers a garage unit into the registry when it is not known yet. Returns the registry vehicle.
---@param identifier string
---@param name string|nil
---@param unit table garage unit
---@return table|nil vehicle, boolean created
function VehicleService:registerUnit(identifier, name, unit)
    local plateNorm = Rules.normalizePlate(unit.plate)
    if plateNorm == '' then return nil, false end
    local existing = self.vehicles.findByPlate(plateNorm)
    if existing then
        -- Condition and upgrades change in the world after registration.
        if existing.ownerType == 'player' and existing.ownerRef == identifier and Integrations.garage ~= 'registry' then
            local fresh = VehicleRules.fromGarageUnit(unit)
            local fields = { mods = fresh.mods, engineHealth = fresh.engineHealth, bodyHealth = fresh.bodyHealth, vehicleRef = fresh.vehicleRef }
            self.vehicles.update(existing.id, fields)
            for key, value in pairs(fields) do existing[key] = value end
        end
        return existing, false
    end

    local mapped = VehicleRules.fromGarageUnit(unit)
    local category = mapped.category or self.catalog:category(mapped.model)
    local id = self.vehicles.create({
        plate = mapped.plate,
        plateNorm = plateNorm,
        model = mapped.model,
        modelLabel = self.catalog:label(mapped.model),
        class = mapped.class,
        category = category,
        color = mapped.color,
        mileage = mapped.mileage,
        engineHealth = mapped.engineHealth,
        bodyHealth = mapped.bodyHealth,
        mods = mapped.mods,
        ownerType = 'player',
        ownerRef = identifier,
        ownerName = name,
        registrationStatus = 'active',
        transferStatus = VehicleRules.defaultTransferStatus(),
        source = 'garage_sync',
        vehicleRef = mapped.vehicleRef,
        acquiredAt = now(),
    })
    if not id then return nil, false end
    self.vehicles.addPlateAlias(id, mapped.plate, plateNorm, true)
    self:event(id, 'imported', 'system', { identifier = identifier, name = name }, { source = 'garage_sync' })
    return self.vehicles.getById(id), true
end

---Imports every garage vehicle of a player that is not in the registry yet.
---@param identifier string
---@param name string|nil
---@return number imported
function VehicleService:importFromGarage(identifier, name)
    if Integrations.garage == 'registry' then return 0 end
    local units = Garage.listVehicles(identifier) or {}
    local imported = 0
    for _, unit in ipairs(units) do
        local _, created = self:registerUnit(identifier, name, unit)
        if created then imported = imported + 1 end
    end
    return imported
end

---Finds the registry vehicle for a plate the player owns; registers it from the garage if needed.
---@param identifier string
---@param name string|nil
---@param plateNorm string
---@return table|nil vehicle
function VehicleService:ensureOwnedVehicle(identifier, name, plateNorm)
    local vehicle = self.vehicles.findByPlate(plateNorm)
    if vehicle then return vehicle end
    if Integrations.garage == 'registry' then return nil end
    local unit = Garage.findByPlate(identifier, plateNorm)
    if not unit then return nil end
    return (self:registerUnit(identifier, name, unit))
end

---Returns the vehicles of a player with the flags the interface needs.
---@param identifier string
---@param name string|nil
---@return table[]
function VehicleService:listMine(identifier, name)
    if Config.Transfer.imports.autoRegisterOnOpen then
        self:importFromGarage(identifier, name)
    end
    local list = {}
    for _, vehicle in ipairs(self.vehicles.listByOwner('player', identifier)) do
        local decorated = self.catalog:decorateVehicle(vehicle)
        local openNegotiation = self.negotiations.getOpenForVehicle(vehicle.id)
        local listing = self.inventory.getActiveByVehicle(vehicle.id)
        local ok, err = VehicleRules.canSell(vehicle, {
            ownerIdentifier = identifier,
            openNegotiation = openNegotiation ~= nil,
            activeListing = listing ~= nil,
            consignment = vehicle.transferStatus == 'consignment',
        })
        decorated.canSell = ok
        decorated.sellBlockedReason = err
        decorated.negotiationId = openNegotiation and openNegotiation.id or nil
        decorated.listingId = listing and listing.id or nil
        decorated.valuation = ValuationRules.publicView(self.valuation:estimate(vehicle))
        list[#list + 1] = decorated
    end
    return list
end

---Private vehicle file: the owner, or staff of the dealership that holds it.
---@param identifier string
---@param vehicleId number
---@param isStaff fun(dealerId: number): boolean
---@return table|nil detail
function VehicleService:detailForOwner(identifier, vehicleId, isStaff)
    local vehicle = self.vehicles.getById(vehicleId)
    if not vehicle then return nil end
    local isOwner = vehicle.ownerType == 'player' and vehicle.ownerRef == identifier
    local isDealerVehicle = vehicle.ownerType == 'dealer' and isStaff(tonumber(vehicle.ownerRef))
    if not isOwner and not isDealerVehicle then return nil end
    local decorated = self.catalog:decorateVehicle(vehicle)
    local events = self.vehicles.eventsFor(vehicleId, 100, 0)
    decorated.events = self:formatEvents(events, isOwner or isDealerVehicle)
    decorated.plates = self.vehicles.platesFor(vehicleId)
    decorated.transferCount = self.vehicles.countTransfers(vehicleId)
    decorated.valuation = ValuationRules.publicView(self.valuation:estimate(vehicle))
    return decorated
end

---@param events table[]
---@param full boolean
---@return table[]
function VehicleService:formatEvents(events, full)
    local list = {}
    for _, entry in ipairs(events) do
        list[#list + 1] = {
            id = entry.id,
            type = entry.type,
            origin = entry.origin,
            createdAt = entry.createdAt,
            actorName = full and entry.actorName or nil,
            actorIdentifier = full and entry.actorIdentifier or nil,
            dealerId = entry.dealerId,
            contractId = entry.contractId,
            details = full and entry.details or nil,
        }
    end
    return list
end

---History visible for a role: public, owner, dealer, police, admin.
---@param role string
---@param vehicleId number
---@return table|nil
function VehicleService:historyFor(role, vehicleId)
    local vehicle = self.vehicles.getById(vehicleId)
    if not vehicle then return nil end
    local full = role == 'owner' or role == 'admin' or role == 'dealer' or role == 'police'
    local events, total = self.vehicles.eventsFor(vehicleId, 100, 0)
    local visible = {}
    for _, entry in ipairs(events) do
        if full or VehicleRules.isPublicEvent(entry.type) then
            visible[#visible + 1] = {
                id = entry.id,
                type = entry.type,
                origin = role == 'public' and nil or entry.origin,
                createdAt = entry.createdAt,
                actorName = full and entry.actorName or nil,
                details = full and entry.details or nil,
                contractId = full and entry.contractId or nil,
            }
        end
    end
    local history = {
        vehicleId = vehicle.id,
        plate = vehicle.plate,
        model = vehicle.model,
        modelLabel = vehicle.modelLabel or self.catalog:label(vehicle.model),
        events = visible,
        total = total,
        transfers = (Config.Transfer.history.publicTransfers or full) and self.vehicles.countTransfers(vehicleId) or nil,
    }
    if role == 'owner' or role == 'admin' then
        history.plates = self.vehicles.platesFor(vehicleId)
    end
    if role == 'admin' or role == 'owner' then
        history.registrationStatus = vehicle.registrationStatus
        history.transferStatus = vehicle.transferStatus
    end
    if role == 'public' then
        if Config.Transfer.history.publicOwnerNames then history.ownerName = vehicle.ownerName end
        local listing = self.inventory.getActiveByVehicle(vehicleId)
        if listing and (listing.status == 'available' or listing.status == 'consignment') then
            history.listedPrice = listing.listedPrice
            history.available = true
            history.dealerId = listing.dealerId
        else
            history.available = false
        end
    end
    return history
end

---Public lookup by plate: returns only commercial data enabled by the server.
---@param plate string
---@return table|nil
function VehicleService:publicLookup(plate)
    local vehicle = self.vehicles.findByPlate(Rules.normalizePlate(plate))
    if not vehicle then return nil end
    return self:historyFor('public', vehicle.id)
end

---Administrative plate change. Keeps the previous plate as a search alias.
---@param src number
---@param vehicleId number
---@param newPlate string
---@param reason string
---@return table envelope
function VehicleService:changePlate(src, vehicleId, newPlate, reason)
    local vehicle = self.vehicles.getById(vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if not Rules.validPlate(newPlate) then return { success = false, error = 'invalid_plate' } end
    local newNorm = Rules.normalizePlate(newPlate)
    if newNorm == vehicle.plateNorm then return { success = false, error = 'plate_unchanged' } end
    local other = self.vehicles.getByPlateNorm(newNorm)
    if other and other.id ~= vehicle.id then return { success = false, error = 'plate_in_use' } end
    local open = self.negotiations.getOpenForVehicle(vehicle.id)
    if open then return { success = false, error = 'vehicle_in_deal' } end

    local display = Rules.displayPlate(newPlate)
    if vehicle.ownerType == 'player' and vehicle.ownerRef and vehicle.vehicleRef then
        Garage.renamePlate(vehicle.vehicleRef, vehicle.plate, display, vehicle.ownerRef)
    end
    self.vehicles.deactivatePlates(vehicle.id)
    self.vehicles.update(vehicle.id, { plate = display, plateNorm = newNorm })
    self.vehicles.addPlateAlias(vehicle.id, display, newNorm, true)
    local before = { plate = vehicle.plate, plateNorm = vehicle.plateNorm }
    local after = { plate = display, plateNorm = newNorm }
    self:event(vehicle.id, 'plate_change', 'admin', { identifier = Framework.getIdentifier(src), name = Framework.getName(src) }, {
        from = vehicle.plate, to = display, reason = reason,
    })
    self.audit:log(src, 'vehicle_plate_change', {
        reason = reason, before = before, after = after, referenceType = 'vehicle', referenceId = vehicle.id,
    })
    return { success = true, data = { vehicleId = vehicle.id, plate = display } }
end

---Administrative correction of vehicle data. Records before and after in the audit trail and the history.
---@param src number
---@param vehicleId number
---@param fields table { color?, mileage?, engineHealth?, bodyHealth?, modelLabel?, category?, registrationStatus? }
---@param reason string
---@return table envelope
function VehicleService:correct(src, vehicleId, fields, reason)
    local vehicle = self.vehicles.getById(vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if type(reason) ~= 'string' or #reason < 3 then return { success = false, error = 'reason_required' } end
    local allowed = { 'color', 'mileage', 'engineHealth', 'bodyHealth', 'modelLabel', 'category', 'registrationStatus' }
    local before, after, update = {}, {}, {}
    for _, key in ipairs(allowed) do
        if fields[key] ~= nil then
            before[key] = vehicle[key]
            after[key] = fields[key]
            update[key] = fields[key]
        end
    end
    if next(update) == nil then return { success = false, error = 'invalid_payload' } end
    self.vehicles.update(vehicleId, update)
    self:event(vehicleId, 'admin_correction', 'admin', { identifier = Framework.getIdentifier(src), name = Framework.getName(src) }, {
        before = before, after = after, reason = reason,
    })
    self.audit:log(src, 'vehicle_correction', {
        reason = reason, before = before, after = after, referenceType = 'vehicle', referenceId = vehicleId,
    })
    return { success = true, data = { vehicleId = vehicleId } }
end

---Registers a vehicle that already exists in the server so its history starts now. Does not invent past owners.
---@param src number
---@param plate string
---@param ownerIdentifier string
---@param ownerName string
---@return table envelope
function VehicleService:importVehicle(src, plate, ownerIdentifier, ownerName)
    local plateNorm = Rules.normalizePlate(plate)
    if not Rules.validPlate(plate) then return { success = false, error = 'invalid_plate' } end
    local existing = self.vehicles.findByPlate(plateNorm)
    if existing then return { success = false, error = 'vehicle_exists' } end
    local unit = Garage.findByPlate(ownerIdentifier, plateNorm)
    if not unit then
        -- With a garage resource the car has to exist there; only the standalone registry can declare it.
        if Integrations.garage ~= 'registry' then return { success = false, error = 'vehicle_missing' } end
        unit = { unitId = nil, plate = Rules.displayPlate(plate), model = 'unknown', ownerIdentifier = ownerIdentifier }
    end
    local vehicle = self:registerUnit(ownerIdentifier, ownerName, unit)
    if not vehicle then return { success = false, error = 'unknown' } end
    self.audit:log(src, 'vehicle_import', {
        reason = 'manual_import', before = nil, after = { vehicleId = vehicle.id, plate = vehicle.plate, owner = ownerIdentifier },
        referenceType = 'vehicle', referenceId = vehicle.id,
    })
    return { success = true, data = { vehicleId = vehicle.id } }
end

---Updates the stored photo of a vehicle. Only http(s) or resource-relative paths are accepted.
---@param src number
---@param vehicleId number
---@param url string
---@return table envelope
function VehicleService:setPhoto(src, vehicleId, url)
    local vehicle = self.vehicles.getById(vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if type(url) ~= 'string' or #url > 512 then return { success = false, error = 'invalid_payload' } end
    if url ~= '' and not url:match('^https?://') and not url:match('^nui://') then return { success = false, error = 'invalid_photo' } end
    self.vehicles.update(vehicleId, { photoUrl = url })
    self.audit:log(src, 'vehicle_photo', {
        reason = 'photo_update', before = { photoUrl = vehicle.photoUrl }, after = { photoUrl = url },
        referenceType = 'vehicle', referenceId = vehicleId,
    })
    return { success = true, data = { vehicleId = vehicleId, photo = self.catalog:photo(vehicle.model, url) } }
end
