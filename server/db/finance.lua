-- server/db/finance.lua - dealership movements and commissions.
FinanceRepository = {}

local MOVEMENTS = 'nb_vehicle_exchange_movements'
local COMMISSIONS = 'nb_vehicle_exchange_commissions'

local MOVEMENT_COLUMNS = [[`id`, `dealer_id`, `type`, `amount`, `balance_after`, `reference_type`, `reference_id`,
    `contract_id`, `employee_id`, `description`, `meta`, `created_at`]]

local function movementRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        dealerId = tonumber(raw.dealer_id),
        type = raw.type,
        amount = tonumber(raw.amount) or 0,
        balanceAfter = tonumber(raw.balance_after),
        referenceType = raw.reference_type,
        referenceId = tonumber(raw.reference_id),
        contractId = tonumber(raw.contract_id),
        employeeId = tonumber(raw.employee_id),
        description = raw.description,
        meta = DbHelpers.decode(raw.meta),
        createdAt = tonumber(raw.created_at),
    }
end

local COMMISSION_COLUMNS = [[`id`, `dealer_id`, `employee_id`, `employee_identifier`, `employee_name`, `contract_id`,
    `movement_id`, `kind`, `base_amount`, `rate`, `rule_type`, `amount`, `status`, `created_at`, `paid_at`, `paid_by`]]

local function commissionRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        dealerId = tonumber(raw.dealer_id),
        employeeId = tonumber(raw.employee_id),
        employeeIdentifier = raw.employee_identifier,
        employeeName = raw.employee_name,
        contractId = tonumber(raw.contract_id),
        movementId = tonumber(raw.movement_id),
        kind = raw.kind,
        baseAmount = tonumber(raw.base_amount) or 0,
        rate = tonumber(raw.rate) or 0,
        ruleType = raw.rule_type,
        amount = tonumber(raw.amount) or 0,
        status = raw.status,
        createdAt = tonumber(raw.created_at),
        paidAt = tonumber(raw.paid_at),
        paidBy = raw.paid_by,
    }
end

function FinanceRepository.ready()
    Migrations.await()
end

---@param data table
---@return number|nil id
function FinanceRepository.addMovement(data)
    Migrations.await()
    return MySQL.insert.await(([[INSERT INTO `%s` (`dealer_id`, `type`, `amount`, `balance_after`, `reference_type`,
        `reference_id`, `contract_id`, `employee_id`, `description`, `meta`, `created_at`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(MOVEMENTS), {
        data.dealerId, data.type, math.floor(tonumber(data.amount) or 0), data.balanceAfter, data.referenceType,
        data.referenceId, data.contractId, data.employeeId, data.description, DbHelpers.encode(data.meta), os.time(),
    })
end

---@param id number
---@return table|nil
function FinanceRepository.getMovement(id)
    Migrations.await()
    return movementRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(MOVEMENT_COLUMNS, MOVEMENTS), { tonumber(id) or 0 }))
end

---@param filters { dealerId?: number, type?: string, from?: number, to?: number, contractId?: number, limit?: number, offset?: number }
---@return table[] movements, number total
function FinanceRepository.isReversed(movementId)
    Migrations.await()
    return (tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE `reference_type` = 'movement' AND `reference_id` = ?"):format(MOVEMENTS),
        { movementId })) or 0) > 0
end

---@param filters table
---@return table[] movements, number total
function FinanceRepository.listMovements(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if filters.dealerId then where:add('`dealer_id` = ?', filters.dealerId) end
    if filters.type and filters.type ~= '' then where:add('`type` = ?', filters.type) end
    if tonumber(filters.from) then where:add('`created_at` >= ?', tonumber(filters.from)) end
    if tonumber(filters.to) then where:add('`created_at` <= ?', tonumber(filters.to)) end
    if tonumber(filters.contractId) then where:add('`contract_id` = ?', tonumber(filters.contractId)) end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 80, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local total = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(MOVEMENTS) .. where:sql(), where.params)) or 0
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(MOVEMENT_COLUMNS, MOVEMENTS, where:sql(), limit, offset),
        where.params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = movementRow(raw) end
    return list, total
end

---@param dealerId number
---@param from number
---@param to number
---@return table<string, number> sums per movement type
function FinanceRepository.sumByType(dealerId, from, to)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `type`, COALESCE(SUM(`amount`), 0) AS `total` FROM `%s` WHERE `dealer_id` = ? AND `created_at` >= ? AND `created_at` <= ? GROUP BY `type`'):format(MOVEMENTS),
        { dealerId, from, to }) or {}
    local sums = {}
    for _, raw in ipairs(rows) do sums[raw.type] = tonumber(raw.total) or 0 end
    return sums
end

---@param data table
---@return number|nil id
function FinanceRepository.addCommission(data)
    Migrations.await()
    local paid = data.status == 'paid'
    return MySQL.insert.await(([[INSERT INTO `%s` (`dealer_id`, `employee_id`, `employee_identifier`, `employee_name`,
        `contract_id`, `movement_id`, `kind`, `base_amount`, `rate`, `rule_type`, `amount`, `status`, `created_at`, `paid_at`, `paid_by`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(COMMISSIONS), {
        data.dealerId, data.employeeId, data.employeeIdentifier, data.employeeName, data.contractId, data.movementId,
        data.kind or 'sale', data.baseAmount or 0, data.rate or 0, data.ruleType or 'none', data.amount or 0,
        data.status or 'pending', os.time(), paid and os.time() or nil, paid and (data.paidBy or 'auto') or nil,
    })
end

---@param id number
---@return table|nil
function FinanceRepository.getCommission(id)
    Migrations.await()
    return commissionRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COMMISSION_COLUMNS, COMMISSIONS), { tonumber(id) or 0 }))
end

---@param contractId number
---@return table[]
function FinanceRepository.commissionsByContract(contractId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `contract_id` = ? ORDER BY `id` ASC LIMIT 20'):format(COMMISSION_COLUMNS, COMMISSIONS), { contractId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = commissionRow(raw) end
    return list
end

---@param filters { dealerId?: number, status?: string, employeeIdentifier?: string, contractId?: number, limit?: number, offset?: number }
---@return table[] commissions, number total
function FinanceRepository.listCommissions(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if filters.dealerId then where:add('`dealer_id` = ?', filters.dealerId) end
    if filters.status and filters.status ~= '' then where:add('`status` = ?', filters.status) end
    if filters.employeeIdentifier and filters.employeeIdentifier ~= '' then where:add('`employee_identifier` = ?', filters.employeeIdentifier) end
    if tonumber(filters.contractId) then where:add('`contract_id` = ?', tonumber(filters.contractId)) end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 100, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local total = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(COMMISSIONS) .. where:sql(), where.params)) or 0
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(COMMISSION_COLUMNS, COMMISSIONS, where:sql(), limit, offset),
        where.params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = commissionRow(raw) end
    return list, total
end

---Marks a pending commission as paid only once.
---@param id number
---@param paidBy string
---@return boolean paid
function FinanceRepository.payCommission(id, paidBy)
    Migrations.await()
    local affected = MySQL.update.await(
        ("UPDATE `%s` SET `status` = 'paid', `paid_at` = ?, `paid_by` = ? WHERE `id` = ? AND `status` = 'pending'"):format(COMMISSIONS),
        { os.time(), paidBy, tonumber(id) or 0 })
    return (tonumber(affected) or 0) > 0
end

---@param id number
---@return number affected
function FinanceRepository.setCommissionMovement(id, movementId)
    Migrations.await()
    return MySQL.update.await(('UPDATE `%s` SET `movement_id` = ? WHERE `id` = ?'):format(COMMISSIONS), { movementId, id }) or 0
end

---@param id number
---@return number affected
function FinanceRepository.cancelCommission(id)
    Migrations.await()
    return MySQL.update.await(
        ("UPDATE `%s` SET `status` = 'cancelled' WHERE `id` = ? AND `status` = 'pending'"):format(COMMISSIONS), { id }) or 0
end

---@param dealerId number
---@return table<string, number> commission sums by status
function FinanceRepository.commissionTotals(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT `status`, COALESCE(SUM(`amount`), 0) AS `total`, COUNT(*) AS `count` FROM `%s` WHERE `dealer_id` = ? GROUP BY `status`"):format(COMMISSIONS),
        { dealerId }) or {}
    local totals = {}
    for _, raw in ipairs(rows) do
        totals[raw.status] = { total = tonumber(raw.total) or 0, count = tonumber(raw.count) or 0 }
    end
    return totals
end

---@param dealerId number
---@param employeeIdentifier string
---@param from number
---@param to number
---@return table { generated, paid, pending }
function FinanceRepository.commissionTotalsForEmployee(dealerId, employeeIdentifier, from, to)
    Migrations.await()
    local row = MySQL.single.await(
        ([[SELECT
            COALESCE(SUM(CASE WHEN `status` IN ('pending','paid') THEN `amount` ELSE 0 END), 0) AS `generated`,
            COALESCE(SUM(CASE WHEN `status` = 'paid' THEN `amount` ELSE 0 END), 0) AS `paid`,
            COALESCE(SUM(CASE WHEN `status` = 'pending' THEN `amount` ELSE 0 END), 0) AS `pending`
            FROM `%s` WHERE `dealer_id` = ? AND `employee_identifier` = ? AND `created_at` >= ? AND `created_at` <= ?]]):format(COMMISSIONS),
        { dealerId, employeeIdentifier, from, to })
    return {
        generated = tonumber(row and row.generated) or 0,
        paid = tonumber(row and row.paid) or 0,
        pending = tonumber(row and row.pending) or 0,
    }
end
