-- server/db/contract.lua - digital contracts, their corrections log and searches.
ContractRepository = {}

local CONTRACTS = 'nb_vehicle_exchange_contracts'
local CORRECTIONS = 'nb_vehicle_exchange_contract_corrections'

local COLUMNS = [[`id`, `number`, `type`, `status`, `version`, `dealer_id`, `dealer_name`, `vehicle_id`, `inventory_id`,
    `negotiation_id`, `plate`, `model`, `model_label`, `vehicle_ref`, `seller_identifier`, `seller_name`, `buyer_identifier`,
    `buyer_name`, `employee_id`, `employee_identifier`, `employee_name`, `price`, `payment_method`, `channel`, `cost_basis`,
    `dealer_revenue`, `owner_payout`, `commission_amount`, `commission_pending`, `commission`, `conditions`, `content`,
    `signatures`, `created_at`, `updated_at`, `completed_at`, `expires_at`, `physical_contract_id`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        number = raw.number,
        type = raw.type,
        status = raw.status,
        version = tonumber(raw.version) or 1,
        dealerId = tonumber(raw.dealer_id),
        dealerName = raw.dealer_name,
        vehicleId = tonumber(raw.vehicle_id),
        inventoryId = tonumber(raw.inventory_id),
        negotiationId = tonumber(raw.negotiation_id),
        plate = raw.plate,
        model = raw.model,
        modelLabel = raw.model_label,
        vehicleRef = raw.vehicle_ref,
        sellerIdentifier = raw.seller_identifier,
        sellerName = raw.seller_name,
        buyerIdentifier = raw.buyer_identifier,
        buyerName = raw.buyer_name,
        employeeId = tonumber(raw.employee_id),
        employeeIdentifier = raw.employee_identifier,
        employeeName = raw.employee_name,
        price = tonumber(raw.price) or 0,
        paymentMethod = raw.payment_method,
        channel = raw.channel,
        costBasis = tonumber(raw.cost_basis),
        dealerRevenue = tonumber(raw.dealer_revenue),
        ownerPayout = tonumber(raw.owner_payout),
        commissionAmount = tonumber(raw.commission_amount) or 0,
        commissionPending = DbHelpers.bool(raw.commission_pending),
        commission = DbHelpers.decode(raw.commission),
        conditions = DbHelpers.decode(raw.conditions),
        content = DbHelpers.decode(raw.content) or {},
        signatures = DbHelpers.decode(raw.signatures) or {},
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
        completedAt = tonumber(raw.completed_at),
        expiresAt = tonumber(raw.expires_at),
        physicalContractId = raw.physical_contract_id and tonumber(raw.physical_contract_id) or nil,
        distribution = (raw.owner_payout ~= nil and raw.dealer_revenue ~= nil) and {
            owner = tonumber(raw.owner_payout) or 0,
            dealer = tonumber(raw.dealer_revenue) or 0,
            total = tonumber(raw.price) or 0,
        } or nil,
    }
end

function ContractRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function ContractRepository.get(id)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COLUMNS, CONTRACTS), { tonumber(id) or 0 }))
end

---@param number string
---@return table|nil
function ContractRepository.getByNumber(number)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `number` = ? LIMIT 1'):format(COLUMNS, CONTRACTS), { number }))
end

---@param data table
---@return number|nil id
function ContractRepository.create(data)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(([[INSERT INTO `%s` (`number`, `type`, `status`, `version`, `dealer_id`, `dealer_name`,
        `vehicle_id`, `inventory_id`, `negotiation_id`, `plate`, `model`, `model_label`, `vehicle_ref`, `seller_identifier`,
        `seller_name`, `buyer_identifier`, `buyer_name`, `employee_id`, `employee_identifier`, `employee_name`, `price`,
        `payment_method`, `channel`, `cost_basis`, `dealer_revenue`, `owner_payout`, `commission_amount`, `commission_pending`,
        `commission`, `conditions`, `content`, `signatures`, `created_at`, `updated_at`, `expires_at`, `physical_contract_id`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(CONTRACTS), {
        data.number or '', data.type, data.status or 'pending_signature', data.version or 1, data.dealerId, data.dealerName,
        data.vehicleId, data.inventoryId, data.negotiationId, data.plate, data.model, data.modelLabel, data.vehicleRef,
        data.sellerIdentifier, data.sellerName, data.buyerIdentifier, data.buyerName, data.employeeId,
        data.employeeIdentifier, data.employeeName, data.price or 0, data.paymentMethod or 'bank', data.channel or 'negotiated',
        data.costBasis, data.dealerRevenue, data.ownerPayout, data.commissionAmount or 0, data.commissionPending and 1 or 0,
        DbHelpers.encode(data.commission), DbHelpers.encode(data.conditions), DbHelpers.encode(data.content or {}),
        DbHelpers.encode(data.signatures or {}), now, now, data.expiresAt, data.physicalContractId,
    })
end

---Assigns the document number once the row id is known.
---@param id number
---@param number string
function ContractRepository.setNumber(id, number)
    Migrations.await()
    MySQL.update.await(('UPDATE `%s` SET `number` = ?, `updated_at` = ? WHERE `id` = ?'):format(CONTRACTS), { number, os.time(), id })
end

local UPDATE_COLUMNS = {
    status = 'status', version = 'version', price = 'price', payment_method = 'payment_method',
    cost_basis = 'cost_basis', dealer_revenue = 'dealer_revenue', owner_payout = 'owner_payout',
    commission_amount = 'commission_amount', commission_pending = 'commission_pending', completed_at = 'completed_at',
    expires_at = 'expires_at', employee_id = 'employee_id', employee_identifier = 'employee_identifier',
    employee_name = 'employee_name', dealer_id = 'dealer_id', dealer_name = 'dealer_name',
    physical_contract_id = 'physical_contract_id',
}

---@param id number
---@param fields table
---@return number affected
function ContractRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.signatures ~= nil then clean.signatures = DbHelpers.encode(fields.signatures) end
    if fields.content ~= nil then clean.content = DbHelpers.encode(fields.content) end
    if fields.conditions ~= nil then clean.conditions = DbHelpers.encode(fields.conditions) end
    if fields.commission ~= nil then clean.commission = DbHelpers.encode(fields.commission) end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.signatures = 'signatures'
    columns.content = 'content'
    columns.conditions = 'conditions'
    columns.commission = 'commission'
    columns.updatedAt = 'updated_at'
    return DbHelpers.update(CONTRACTS, id, clean, columns)
end

---@param id number
---@param fromStatus string
---@param toStatus string
---@param extra table|nil
---@return boolean updated
function ContractRepository.transition(id, fromStatus, toStatus, extra)
    Migrations.await()
    extra = extra or {}
    local sets, params = { '`status` = ?', '`updated_at` = ?' }, { toStatus, os.time() }
    for field, column in pairs({ completedAt = 'completed_at', version = 'version', content = 'content', signatures = 'signatures' }) do
        if extra[field] ~= nil then
            sets[#sets + 1] = ('`%s` = ?'):format(column)
            local value = extra[field]
            if column == 'content' or column == 'signatures' then value = DbHelpers.encode(value) end
            params[#params + 1] = value
        end
    end
    params[#params + 1] = id
    params[#params + 1] = fromStatus
    local affected = MySQL.update.await(
        ('UPDATE `%s` SET %s WHERE `id` = ? AND `status` = ?'):format(CONTRACTS, table.concat(sets, ', ')), params)
    return (tonumber(affected) or 0) > 0
end

---Contracts where a player is seller or buyer.
---@param identifier string
---@param limit? number
---@return table[]
function ContractRepository.listForPlayer(identifier, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 60, 200))
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `seller_identifier` = ? OR `buyer_identifier` = ? ORDER BY `id` DESC LIMIT %d'):format(COLUMNS, CONTRACTS, limit),
        { identifier, identifier }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---Contracts of a dealership, optionally filtered by status or employee.
---@param dealerId number
---@param filters { status?: string, type?: string, employeeIdentifier?: string, limit?: number }
---@return table[]
function ContractRepository.listForDealer(dealerId, filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    where:add('`dealer_id` = ?', dealerId)
    if filters.status then where:add('`status` = ?', filters.status) end
    if filters.type then where:add('`type` = ?', filters.type) end
    if filters.employeeIdentifier then where:add('`employee_identifier` = ?', filters.employeeIdentifier) end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 80, 200))
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `id` DESC LIMIT %d'):format(COLUMNS, CONTRACTS, where:sql(), limit), where.params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---Global search for administrators.
---@param filters { number?: string, plate?: string, player?: string, dealerId?: number, employee?: string, type?: string, status?: string, from?: number, to?: number, limit?: number, offset?: number }
---@return table[] contracts, number total
function ContractRepository.search(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if type(filters.number) == 'string' and filters.number ~= '' then
        where:add("`number` LIKE ? ESCAPE '!'", '%' .. DbHelpers.like(filters.number:match('^%s*(.-)%s*$')) .. '%')
    end
    if type(filters.plate) == 'string' and filters.plate ~= '' then
        local norm = Rules.normalizePlate(filters.plate)
        where:add("REPLACE(REPLACE(`plate`, ' ', ''), '-', '') LIKE ?", '%' .. norm .. '%')
    end
    if type(filters.player) == 'string' and filters.player ~= '' then
        local like = '%' .. DbHelpers.like(filters.player:match('^%s*(.-)%s*$')) .. '%'
        where:add("(`seller_name` LIKE ? ESCAPE '!' OR `buyer_name` LIKE ? ESCAPE '!' OR `seller_identifier` LIKE ? ESCAPE '!' OR `buyer_identifier` LIKE ? ESCAPE '!')", like, like, like, like)
    end
    if tonumber(filters.dealerId) then where:add('`dealer_id` = ?', tonumber(filters.dealerId)) end
    if tonumber(filters.vehicleId) then where:add('`vehicle_id` = ?', tonumber(filters.vehicleId)) end
    if type(filters.employee) == 'string' and filters.employee ~= '' then
        local like = '%' .. DbHelpers.like(filters.employee:match('^%s*(.-)%s*$')) .. '%'
        where:add("(`employee_name` LIKE ? ESCAPE '!' OR `employee_identifier` LIKE ? ESCAPE '!')", like, like)
    end
    if filters.type then where:add('`type` = ?', filters.type) end
    if filters.status then where:add('`status` = ?', filters.status) end
    if tonumber(filters.from) then where:add('`created_at` >= ?', tonumber(filters.from)) end
    if tonumber(filters.to) then where:add('`created_at` <= ?', tonumber(filters.to)) end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 50, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local total = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(CONTRACTS) .. where:sql(), where.params)) or 0
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(COLUMNS, CONTRACTS, where:sql(), limit, offset),
        where.params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list, total
end

---Completed contracts of a dealership inside a period (statistics).
---@param dealerId number
---@param from number epoch seconds
---@param to number epoch seconds
---@return table[]
function ContractRepository.completedInPeriod(dealerId, from, to)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` WHERE `dealer_id` = ? AND `status` = 'completed' AND `completed_at` >= ? AND `completed_at` <= ? ORDER BY `completed_at` ASC LIMIT 1000"):format(COLUMNS, CONTRACTS),
        { dealerId, from, to }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---Pending contracts that can expire.
---@param now number
---@return table[]
function ContractRepository.listExpiredPending(now)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` WHERE `status` = 'pending_signature' AND `expires_at` IS NOT NULL AND `expires_at` > 0 AND `expires_at` <= ? LIMIT 100"):format(COLUMNS, CONTRACTS),
        { now }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

-- Corrections ------------------------------------------------------------------------------------------------------

---@param data table { contractId, adminIdentifier, adminName, reason, before, after }
function ContractRepository.addCorrection(data)
    Migrations.await()
    MySQL.insert.await(
        ('INSERT INTO `%s` (`contract_id`, `admin_identifier`, `admin_name`, `reason`, `before_json`, `after_json`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?)'):format(CORRECTIONS),
        { data.contractId, data.adminIdentifier, data.adminName, data.reason, DbHelpers.encode(data.before), DbHelpers.encode(data.after), os.time() })
end

---@param contractId number
---@return table[]
function ContractRepository.corrections(contractId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `id`, `contract_id`, `admin_identifier`, `admin_name`, `reason`, `before_json`, `after_json`, `created_at` FROM `%s` WHERE `contract_id` = ? ORDER BY `id` DESC LIMIT 100'):format(CORRECTIONS),
        { contractId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do
        list[i] = {
            id = tonumber(raw.id), contractId = tonumber(raw.contract_id), adminIdentifier = raw.admin_identifier,
            adminName = raw.admin_name, reason = raw.reason, before = DbHelpers.decode(raw.before_json),
            after = DbHelpers.decode(raw.after_json), createdAt = tonumber(raw.created_at),
        }
    end
    return list
end
