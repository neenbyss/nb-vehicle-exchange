-- server/db/vehicle.lua - persistent vehicle registry, plate aliases and commercial history.
VehicleRepository = {}

local VEHICLES = 'nb_vehicle_exchange_vehicles'
local PLATES = 'nb_vehicle_exchange_vehicle_plates'
local EVENTS = 'nb_vehicle_exchange_vehicle_events'

local COLUMNS = [[`id`, `plate`, `plate_norm`, `model`, `model_label`, `class`, `category`, `color`, `mileage`,
    `engine_health`, `body_health`, `mods`, `photo_url`, `owner_type`, `owner_ref`, `owner_name`,
    `registration_status`, `transfer_status`, `source`, `vehicle_ref`, `acquired_at`, `created_at`, `updated_at`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        plate = raw.plate,
        plateNorm = raw.plate_norm,
        model = raw.model,
        modelLabel = raw.model_label,
        class = tonumber(raw.class),
        category = raw.category,
        color = raw.color,
        mileage = tonumber(raw.mileage),
        engineHealth = tonumber(raw.engine_health),
        bodyHealth = tonumber(raw.body_health),
        mods = DbHelpers.decode(raw.mods),
        photoUrl = raw.photo_url,
        ownerType = raw.owner_type,
        ownerRef = raw.owner_ref,
        ownerName = raw.owner_name,
        registrationStatus = raw.registration_status,
        transferStatus = raw.transfer_status,
        source = raw.source,
        vehicleRef = raw.vehicle_ref,
        acquiredAt = tonumber(raw.acquired_at),
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
    }
end

local function toEvent(raw)
    return {
        id = tonumber(raw.id),
        vehicleId = tonumber(raw.vehicle_id),
        type = raw.type,
        origin = raw.origin,
        actorIdentifier = raw.actor_identifier,
        actorName = raw.actor_name,
        dealerId = tonumber(raw.dealer_id),
        contractId = tonumber(raw.contract_id),
        details = DbHelpers.decode(raw.details),
        createdAt = tonumber(raw.created_at),
    }
end

function VehicleRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function VehicleRepository.getById(id)
    Migrations.await()
    local raw = MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COLUMNS, VEHICLES), { tonumber(id) or 0 })
    return toRow(raw)
end

---@param plateNorm string
---@return table|nil
function VehicleRepository.getByPlateNorm(plateNorm)
    Migrations.await()
    local raw = MySQL.single.await(('SELECT %s FROM `%s` WHERE `plate_norm` = ?'):format(COLUMNS, VEHICLES), { plateNorm })
    return toRow(raw)
end

---Finds a vehicle by its current plate or by any plate it used before.
---@param plateNorm string
---@return table|nil vehicle, boolean matchedAlias
function VehicleRepository.findByPlate(plateNorm)
    Migrations.await()
    local current = VehicleRepository.getByPlateNorm(plateNorm)
    if current then return current, false end
    local alias = MySQL.single.await(
        ('SELECT `vehicle_id` FROM `%s` WHERE `plate_norm` = ? ORDER BY `id` DESC LIMIT 1'):format(PLATES), { plateNorm })
    if not alias then return nil, false end
    return VehicleRepository.getById(alias.vehicle_id), true
end

---@param ownerType string 'player'|'dealer'|'none'
---@param ownerRef string|number
---@return table[]
function VehicleRepository.listByOwner(ownerType, ownerRef)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `owner_type` = ? AND `owner_ref` = ? ORDER BY `updated_at` DESC LIMIT 200'):format(COLUMNS, VEHICLES),
        { ownerType, tostring(ownerRef) }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param filters { search?: string, ownerType?: string, limit?: number, offset?: number }
---@return table[] vehicles, number total
function VehicleRepository.list(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if filters.ownerType then where:add('`owner_type` = ?', filters.ownerType) end
    if type(filters.search) == 'string' and filters.search ~= '' then
        local term = filters.search:match('^%s*(.-)%s*$') or ''
        if term ~= '' then
            local like = '%' .. DbHelpers.like(term) .. '%'
            where:add('(`plate_norm` LIKE ? ESCAPE \'!\' OR `plate` LIKE ? ESCAPE \'!\' OR `model` LIKE ? ESCAPE \'!\' OR `model_label` LIKE ? ESCAPE \'!\' OR `owner_name` LIKE ? ESCAPE \'!\' OR CAST(`id` AS CHAR) = ?)', like, like, like, like, like, term)
        end
    end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 50, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local total = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(VEHICLES) .. where:sql(), where.params)) or 0
    local params = {}
    for i, value in ipairs(where.params) do params[i] = value end
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `updated_at` DESC LIMIT %d OFFSET %d'):format(COLUMNS, VEHICLES, where:sql(), limit, offset),
        params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list, total
end

---@param data table
---@return number|nil id
function VehicleRepository.create(data)
    Migrations.await()
    local now = os.time()
    local id = MySQL.insert.await(([[INSERT INTO `%s` (`plate`, `plate_norm`, `model`, `model_label`, `class`, `category`, `color`,
        `mileage`, `engine_health`, `body_health`, `mods`, `photo_url`, `owner_type`, `owner_ref`, `owner_name`,
        `registration_status`, `transfer_status`, `source`, `vehicle_ref`, `acquired_at`, `created_at`, `updated_at`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(VEHICLES), {
        data.plate, data.plateNorm, data.model, data.modelLabel, data.class, data.category, data.color,
        data.mileage, data.engineHealth, data.bodyHealth, DbHelpers.encode(data.mods), data.photoUrl,
        data.ownerType or 'player', data.ownerRef and tostring(data.ownerRef) or nil, data.ownerName,
        data.registrationStatus or 'active', data.transferStatus or 'available', data.source or 'exchange',
        data.vehicleRef, data.acquiredAt or now, now, now,
    })
    return id
end

local UPDATE_COLUMNS = {
    plate = 'plate', plateNorm = 'plate_norm', model = 'model', modelLabel = 'model_label', class = 'class',
    category = 'category', color = 'color', mileage = 'mileage', engineHealth = 'engine_health',
    bodyHealth = 'body_health', photoUrl = 'photo_url', ownerType = 'owner_type', ownerRef = 'owner_ref',
    ownerName = 'owner_name', registrationStatus = 'registration_status', transferStatus = 'transfer_status',
    vehicleRef = 'vehicle_ref', acquiredAt = 'acquired_at',
}

---@param id number
---@param fields table
---@return number affected
function VehicleRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.mods ~= nil then clean.mods = DbHelpers.encode(fields.mods) end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.mods = 'mods'
    columns.updatedAt = 'updated_at'
    return DbHelpers.update(VEHICLES, id, clean, columns)
end

---@param vehicleId number
---@param plate string
---@param plateNorm string
---@param active boolean
function VehicleRepository.addPlateAlias(vehicleId, plate, plateNorm, active)
    Migrations.await()
    MySQL.insert.await(
        ('INSERT INTO `%s` (`vehicle_id`, `plate`, `plate_norm`, `active`, `created_at`) VALUES (?, ?, ?, ?, ?)'):format(PLATES),
        { vehicleId, plate, plateNorm, active and 1 or 0, os.time() })
end

---@param vehicleId number
function VehicleRepository.deactivatePlates(vehicleId)
    Migrations.await()
    MySQL.update.await(
        ('UPDATE `%s` SET `active` = 0, `replaced_at` = ? WHERE `vehicle_id` = ? AND `active` = 1'):format(PLATES),
        { os.time(), vehicleId })
end

---@param vehicleId number
---@return table[]
function VehicleRepository.platesFor(vehicleId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `id`, `plate`, `plate_norm`, `active`, `created_at`, `replaced_at` FROM `%s` WHERE `vehicle_id` = ? ORDER BY `id` DESC LIMIT 50'):format(PLATES),
        { vehicleId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do
        list[i] = {
            id = tonumber(raw.id), plate = raw.plate, plateNorm = raw.plate_norm,
            active = DbHelpers.bool(raw.active), createdAt = tonumber(raw.created_at), replacedAt = tonumber(raw.replaced_at),
        }
    end
    return list
end

---@param vehicleId number
---@param type string
---@param origin string
---@param actor { identifier?: string, name?: string }
---@param opts? { dealerId?: number, contractId?: number, details?: table }
---@return number|nil id
function VehicleRepository.addEvent(vehicleId, type, origin, actor, opts)
    Migrations.await()
    opts = opts or {}
    actor = actor or {}
    return MySQL.insert.await(
        ('INSERT INTO `%s` (`vehicle_id`, `type`, `origin`, `actor_identifier`, `actor_name`, `dealer_id`, `contract_id`, `details`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'):format(EVENTS),
        { vehicleId, type, origin or 'system', actor.identifier, actor.name, opts.dealerId, opts.contractId, DbHelpers.encode(opts.details), os.time() })
end

---@param vehicleId number
---@param limit? number
---@param offset? number
---@return table[] events, number total
function VehicleRepository.eventsFor(vehicleId, limit, offset)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 50, 200))
    offset = math.max(0, tonumber(offset) or 0)
    local total = tonumber(MySQL.scalar.await(
        ('SELECT COUNT(*) FROM `%s` WHERE `vehicle_id` = ?'):format(EVENTS), { vehicleId })) or 0
    local rows = MySQL.query.await(
        ('SELECT `id`, `vehicle_id`, `type`, `origin`, `actor_identifier`, `actor_name`, `dealer_id`, `contract_id`, `details`, `created_at` FROM `%s` WHERE `vehicle_id` = ? ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(EVENTS, limit, offset),
        { vehicleId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toEvent(raw) end
    return list, total
end

---@param vehicleId number
---@param contractId number
---@param type string
---@return boolean
function VehicleRepository.eventExists(vehicleId, contractId, type)
    Migrations.await()
    local count = MySQL.scalar.await(
        ('SELECT COUNT(*) FROM `%s` WHERE `vehicle_id` = ? AND `contract_id` = ? AND `type` = ?'):format(EVENTS),
        { vehicleId, contractId, type })
    return (tonumber(count) or 0) > 0
end

---@param vehicleId number
---@return number
function VehicleRepository.countEvents(vehicleId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE `vehicle_id` = ?'):format(EVENTS), { vehicleId })) or 0
end

---Locks a player-owned vehicle for an open deal. Only one deal can hold the lock.
---@param vehicleId number
---@return boolean locked
function VehicleRepository.lockForDeal(vehicleId)
    Migrations.await()
    local affected = MySQL.update.await(
        ("UPDATE `%s` SET `transfer_status` = 'locked', `updated_at` = ? WHERE `id` = ? AND `owner_type` = 'player' AND `transfer_status` = 'available'"):format(VEHICLES),
        { os.time(), vehicleId })
    return (tonumber(affected) or 0) > 0
end

---@param vehicleId number
---@return number affected
function VehicleRepository.unlockFromDeal(vehicleId)
    Migrations.await()
    return MySQL.update.await(
        ("UPDATE `%s` SET `transfer_status` = 'available', `updated_at` = ? WHERE `id` = ? AND `transfer_status` = 'locked'"):format(VEHICLES),
        { os.time(), vehicleId }) or 0
end

---Counts ownership changes for the public history counter.
---@param vehicleId number
---@return number
function VehicleRepository.countTransfers(vehicleId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE `vehicle_id` = ? AND `type` IN ('purchase','sale','transfer','dealer_intake','dealer_out')"):format(EVENTS),
        { vehicleId })) or 0
end

---@param vehicleId number
---@return number
function VehicleRepository.countOwnerChanges(vehicleId)
    return VehicleRepository.countTransfers(vehicleId)
end
