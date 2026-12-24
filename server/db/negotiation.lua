-- server/db/negotiation.lua - negotiations and their offer timeline.
NegotiationRepository = {}

local NEGOTIATIONS = 'nb_vehicle_exchange_negotiations'
local OFFERS = 'nb_vehicle_exchange_offers'

local COLUMNS = [[`id`, `type`, `dealer_id`, `vehicle_id`, `inventory_id`, `seller_identifier`, `seller_name`,
    `buyer_identifier`, `buyer_name`, `employee_id`, `employee_identifier`, `employee_name`, `status`, `initial_price`,
    `current_price`, `last_actor_side`, `approval`, `meta`, `expires_at`, `contract_id`, `created_at`, `updated_at`, `closed_at`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        type = raw.type,
        dealerId = tonumber(raw.dealer_id),
        vehicleId = tonumber(raw.vehicle_id),
        inventoryId = tonumber(raw.inventory_id),
        sellerIdentifier = raw.seller_identifier,
        sellerName = raw.seller_name,
        buyerIdentifier = raw.buyer_identifier,
        buyerName = raw.buyer_name,
        employeeId = tonumber(raw.employee_id),
        employeeIdentifier = raw.employee_identifier,
        employeeName = raw.employee_name,
        status = raw.status,
        initialPrice = tonumber(raw.initial_price) or 0,
        currentPrice = tonumber(raw.current_price) or 0,
        lastActorSide = raw.last_actor_side,
        approval = DbHelpers.decode(raw.approval),
        meta = DbHelpers.decode(raw.meta),
        expiresAt = tonumber(raw.expires_at),
        contractId = tonumber(raw.contract_id),
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
        closedAt = tonumber(raw.closed_at),
    }
end

local function offerRow(raw)
    return {
        id = tonumber(raw.id),
        negotiationId = tonumber(raw.negotiation_id),
        side = raw.side,
        actorIdentifier = raw.actor_identifier,
        actorName = raw.actor_name,
        action = raw.action,
        amount = tonumber(raw.amount),
        note = raw.note,
        createdAt = tonumber(raw.created_at),
    }
end

function NegotiationRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function NegotiationRepository.get(id)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COLUMNS, NEGOTIATIONS), { tonumber(id) or 0 }))
end

---@param vehicleId number
---@return table|nil open negotiation of a vehicle
function NegotiationRepository.getOpenForVehicle(vehicleId)
    Migrations.await()
    local raw = MySQL.single.await(
        ("SELECT %s FROM `%s` WHERE `vehicle_id` = ? AND `status` IN ('pending','negotiating','price_agreed','pending_signature') ORDER BY `id` DESC LIMIT 1"):format(COLUMNS, NEGOTIATIONS),
        { vehicleId })
    return toRow(raw)
end

---@param inventoryId number
---@return table|nil open negotiation of an inventory listing
function NegotiationRepository.getOpenForInventory(inventoryId, excludeId)
    Migrations.await()
    local raw = MySQL.single.await(
        ("SELECT %s FROM `%s` WHERE `inventory_id` = ? AND `id` <> ? AND `status` IN ('pending','negotiating','price_agreed','pending_signature') ORDER BY `id` DESC LIMIT 1"):format(COLUMNS, NEGOTIATIONS),
        { inventoryId, tonumber(excludeId) or 0 })
    return toRow(raw)
end

---@param contractId number
---@return table|nil
function NegotiationRepository.getByContract(contractId)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `contract_id` = ? LIMIT 1'):format(COLUMNS, NEGOTIATIONS), { contractId }))
end

---@param data table
---@return number|nil id
function NegotiationRepository.create(data)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(([[INSERT INTO `%s` (`type`, `dealer_id`, `vehicle_id`, `inventory_id`, `seller_identifier`,
        `seller_name`, `buyer_identifier`, `buyer_name`, `employee_id`, `employee_identifier`, `employee_name`, `status`,
        `initial_price`, `current_price`, `last_actor_side`, `approval`, `meta`, `expires_at`, `created_at`, `updated_at`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(NEGOTIATIONS), {
        data.type, data.dealerId, data.vehicleId, data.inventoryId, data.sellerIdentifier, data.sellerName,
        data.buyerIdentifier, data.buyerName, data.employeeId, data.employeeIdentifier, data.employeeName,
        data.status or 'pending', data.initialPrice or 0, data.currentPrice or 0, data.lastActorSide,
        DbHelpers.encode(data.approval), DbHelpers.encode(data.meta), data.expiresAt, now, now,
    })
end

local UPDATE_COLUMNS = {
    status = 'status', currentPrice = 'current_price', lastActorSide = 'last_actor_side', expiresAt = 'expires_at',
    contractId = 'contract_id', closedAt = 'closed_at', employeeId = 'employee_id', employeeIdentifier = 'employee_identifier',
    employeeName = 'employee_name', buyerIdentifier = 'buyer_identifier', buyerName = 'buyer_name',
}

---@param id number
---@param fields table
---@return number affected
function NegotiationRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.approval ~= nil then clean.approval = DbHelpers.encode(fields.approval) end
    if fields.meta ~= nil then clean.meta = DbHelpers.encode(fields.meta) end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.approval = 'approval'
    columns.meta = 'meta'
    columns.updatedAt = 'updated_at'
    return DbHelpers.update(NEGOTIATIONS, id, clean, columns)
end

---Moves a negotiation to a new status only when it is still in one of the allowed statuses.
---@param id number
---@param fromStatuses string[]
---@param toStatus string
---@param extra table|nil
---@return boolean updated
function NegotiationRepository.transition(id, fromStatuses, toStatus, extra)
    Migrations.await()
    extra = extra or {}
    local sets, params = { '`status` = ?', '`updated_at` = ?' }, { toStatus, os.time() }
    for field, column in pairs({ currentPrice = 'current_price', lastActorSide = 'last_actor_side', contractId = 'contract_id', closedAt = 'closed_at', expiresAt = 'expires_at' }) do
        if extra[field] ~= nil then
            sets[#sets + 1] = ('`%s` = ?'):format(column)
            params[#params + 1] = extra[field]
        end
    end
    -- Placeholder order in the statement: id first, then the status list.
    params[#params + 1] = id
    local marks = {}
    for _, status in ipairs(fromStatuses) do
        marks[#marks + 1] = '?'
        params[#params + 1] = status
    end
    local affected = MySQL.update.await(
        ('UPDATE `%s` SET %s WHERE `id` = ? AND `status` IN (%s)'):format(NEGOTIATIONS, table.concat(sets, ', '), table.concat(marks, ', ')),
        params)
    return (tonumber(affected) or 0) > 0
end

---@param negotiationId number
---@param offer table { side, actorIdentifier, actorName, action, amount, note }
function NegotiationRepository.addOffer(negotiationId, offer)
    Migrations.await()
    MySQL.insert.await(
        ('INSERT INTO `%s` (`negotiation_id`, `side`, `actor_identifier`, `actor_name`, `action`, `amount`, `note`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'):format(OFFERS),
        { negotiationId, offer.side, offer.actorIdentifier, offer.actorName, offer.action, offer.amount, offer.note, os.time() })
end

---@param negotiationId number
---@return table[]
function NegotiationRepository.offers(negotiationId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `id`, `negotiation_id`, `side`, `actor_identifier`, `actor_name`, `action`, `amount`, `note`, `created_at` FROM `%s` WHERE `negotiation_id` = ? ORDER BY `id` ASC LIMIT 200'):format(OFFERS),
        { negotiationId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = offerRow(raw) end
    return list
end

---Negotiations a player takes part in, as any side.
---@param identifier string
---@param limit? number
---@return table[]
function NegotiationRepository.listForPlayer(identifier, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 60, 200))
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `seller_identifier` = ? OR `buyer_identifier` = ? OR `employee_identifier` = ? ORDER BY `updated_at` DESC LIMIT %d'):format(COLUMNS, NEGOTIATIONS, limit),
        { identifier, identifier, identifier }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param dealerId number
---@param statuses string[]|nil
---@param limit? number
---@return table[]
function NegotiationRepository.listForDealer(dealerId, statuses, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 80, 200))
    local params = { dealerId }
    local filter = ''
    if statuses and #statuses > 0 then
        local marks = {}
        for _, status in ipairs(statuses) do marks[#marks + 1] = '?'; params[#params + 1] = status end
        filter = (' AND `status` IN (%s)'):format(table.concat(marks, ', '))
    end
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `dealer_id` = ?%s ORDER BY `updated_at` DESC LIMIT %d'):format(COLUMNS, NEGOTIATIONS, filter, limit),
        params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---Open negotiations whose expiry passed; used by the maintenance loop.
---@param now number
---@param limit? number
---@return table[]
function NegotiationRepository.listExpired(now, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 100, 500))
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` WHERE `status` IN ('pending','negotiating','price_agreed') AND `expires_at` IS NOT NULL AND `expires_at` > 0 AND `expires_at` <= ? ORDER BY `expires_at` ASC LIMIT %d"):format(COLUMNS, NEGOTIATIONS, limit),
        { now }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param identifier string
---@return number
function NegotiationRepository.countOpenForPlayer(identifier)
    Migrations.await()
    return tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE (`seller_identifier` = ? OR `buyer_identifier` = ? OR `employee_identifier` = ?) AND `status` IN ('pending','negotiating','price_agreed','pending_signature')"):format(NEGOTIATIONS),
        { identifier, identifier, identifier })) or 0
end

---@param dealerId number
---@return number
function NegotiationRepository.countOpenForDealer(dealerId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE `dealer_id` = ? AND `status` IN ('pending','negotiating','price_agreed','pending_signature')"):format(NEGOTIATIONS),
        { dealerId })) or 0
end
