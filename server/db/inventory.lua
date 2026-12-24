-- server/db/inventory.lua - commercial inventory per dealership, joined with the vehicle registry for filters.
InventoryRepository = {}

local TABLE = 'nb_vehicle_exchange_inventory'
local VEHICLES = 'nb_vehicle_exchange_vehicles'

local SELECT = [[i.`id`, i.`dealer_id`, i.`vehicle_id`, i.`status`, i.`source`, i.`acquisition_price`, i.`listed_price`,
    i.`min_price`, i.`consignment`, i.`acquired_from`, i.`employee_id`, i.`slot_id`, i.`contract_id`, i.`sale_contract_id`,
    i.`created_at`, i.`updated_at`, i.`sold_at`, i.`closed_at`,
    v.`plate`, v.`model`, v.`model_label`, v.`class`, v.`category`, v.`color`, v.`mileage`, v.`engine_health`, v.`body_health`,
    v.`mods`, v.`photo_url`, v.`owner_type`, v.`owner_ref`, v.`owner_name`, v.`registration_status`, v.`transfer_status`, v.`vehicle_ref`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        dealerId = tonumber(raw.dealer_id),
        vehicleId = tonumber(raw.vehicle_id),
        status = raw.status,
        source = raw.source,
        acquisitionPrice = tonumber(raw.acquisition_price) or 0,
        listedPrice = tonumber(raw.listed_price) or 0,
        minPrice = tonumber(raw.min_price) or 0,
        consignment = DbHelpers.decode(raw.consignment),
        acquiredFrom = raw.acquired_from,
        employeeId = tonumber(raw.employee_id),
        slotId = tonumber(raw.slot_id),
        contractId = tonumber(raw.contract_id),
        saleContractId = tonumber(raw.sale_contract_id),
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
        soldAt = tonumber(raw.sold_at),
        closedAt = tonumber(raw.closed_at),
        vehicle = {
            id = tonumber(raw.vehicle_id),
            plate = raw.plate,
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
            vehicleRef = raw.vehicle_ref,
        },
    }
end

function InventoryRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function InventoryRepository.get(id)
    Migrations.await()
    local raw = MySQL.single.await(
        ('SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id` WHERE i.`id` = ?'):format(SELECT, TABLE, VEHICLES),
        { tonumber(id) or 0 })
    return toRow(raw)
end

---Active listing of a vehicle (not sold or withdrawn), across every dealership.
---@param vehicleId number
---@return table|nil
function InventoryRepository.getActiveByVehicle(vehicleId)
    Migrations.await()
    local raw = MySQL.single.await(
        ("SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id` WHERE i.`vehicle_id` = ? AND i.`status` NOT IN ('sold','withdrawn') ORDER BY i.`id` DESC LIMIT 1"):format(SELECT, TABLE, VEHICLES),
        { vehicleId })
    return toRow(raw)
end

---@param dealerId number
---@return table[]
function InventoryRepository.listActiveByDealer(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id` WHERE i.`dealer_id` = ? AND i.`status` NOT IN ('sold','withdrawn') ORDER BY i.`created_at` DESC LIMIT 200"):format(SELECT, TABLE, VEHICLES),
        { dealerId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---Filtered list for the manager panel and the public catalog.
---@param filters { dealerId?: number, status?: string, search?: string, category?: string, minPrice?: number, maxPrice?: number, from?: number, to?: number, sort?: string, limit?: number, offset?: number, onlyAvailable?: boolean }
---@return table[] items, number total
function InventoryRepository.list(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if filters.dealerId then where:add('i.`dealer_id` = ?', filters.dealerId) end
    if filters.onlyAvailable then
        where:add("i.`status` IN ('available','consignment')")
    elseif filters.status then
        if filters.status == 'closed' then
            where:add("i.`status` IN ('sold','withdrawn')")
        else
            where:add('i.`status` = ?', filters.status)
        end
    end
    if type(filters.search) == 'string' and filters.search:match('%S') then
        local term = filters.search:match('^%s*(.-)%s*$')
        local like = '%' .. DbHelpers.like(term) .. '%'
        where:add("(v.`plate_norm` LIKE ? ESCAPE '!' OR v.`model` LIKE ? ESCAPE '!' OR v.`model_label` LIKE ? ESCAPE '!')", like, like, like)
    end
    if type(filters.category) == 'string' and filters.category ~= '' then
        where:add('v.`category` = ?', filters.category)
    end
    if tonumber(filters.minPrice) then where:add('i.`listed_price` >= ?', tonumber(filters.minPrice)) end
    if tonumber(filters.maxPrice) then where:add('i.`listed_price` <= ?', tonumber(filters.maxPrice)) end
    if tonumber(filters.from) then where:add('i.`created_at` >= ?', tonumber(filters.from)) end
    if tonumber(filters.to) then where:add('i.`created_at` <= ?', tonumber(filters.to)) end

    local order = 'i.`created_at` DESC'
    if filters.sort == 'price_asc' then order = 'i.`listed_price` ASC'
    elseif filters.sort == 'price_desc' then order = 'i.`listed_price` DESC'
    elseif filters.sort == 'oldest' then order = 'i.`created_at` ASC'
    elseif filters.sort == 'age' then order = 'i.`created_at` ASC'
    end

    local limit = math.max(1, math.min(tonumber(filters.limit) or 60, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local countSql = ('SELECT COUNT(*) FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id`%s'):format(TABLE, VEHICLES, where:sql())
    local total = tonumber(MySQL.scalar.await(countSql, where.params)) or 0
    local params = {}
    for i, value in ipairs(where.params) do params[i] = value end
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id`%s ORDER BY %s LIMIT %d OFFSET %d'):format(SELECT, TABLE, VEHICLES, where:sql(), order, limit, offset),
        params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list, total
end

---@param nowTs number
---@param limit number
---@return table[]
function InventoryRepository.listExpiredConsignments(nowTs, limit)
    Migrations.await()
    local rows = MySQL.query.await(
        ([[SELECT `id` FROM `%s` WHERE `status` = 'consignment'
            AND CAST(JSON_UNQUOTE(JSON_EXTRACT(`consignment`, '$.expiresAt')) AS UNSIGNED) BETWEEN 1 AND ? LIMIT %d]]):format(TABLE, limit),
        { nowTs }) or {}
    local expired = {}
    for i, row in ipairs(rows) do expired[i] = InventoryRepository.get(tonumber(row.id)) end
    return expired
end

---@param contractId number
---@return table|nil
function InventoryRepository.getByContract(contractId)
    Migrations.await()
    local raw = MySQL.single.await(
        ('SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id` WHERE i.`contract_id` = ? ORDER BY i.`id` ASC LIMIT 1'):format(SELECT, TABLE, VEHICLES),
        { tonumber(contractId) or 0 })
    return toRow(raw)
end

---@param dealerId number
---@return table<string, number> counts per status
function InventoryRepository.countByStatus(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `status`, COUNT(*) AS `total` FROM `%s` WHERE `dealer_id` = ? GROUP BY `status`'):format(TABLE), { dealerId }) or {}
    local counts = {}
    for _, raw in ipairs(rows) do counts[raw.status] = tonumber(raw.total) or 0 end
    return counts
end

---@param dealerId number
---@return number
function InventoryRepository.countOpen(dealerId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE `dealer_id` = ? AND `status` NOT IN ('sold','withdrawn')"):format(TABLE), { dealerId })) or 0
end

---@param data table
---@return number|nil id
function InventoryRepository.create(data)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(([[INSERT INTO `%s` (`dealer_id`, `vehicle_id`, `status`, `source`, `acquisition_price`,
        `listed_price`, `min_price`, `consignment`, `acquired_from`, `employee_id`, `slot_id`, `contract_id`,
        `created_at`, `updated_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(TABLE), {
        data.dealerId, data.vehicleId, data.status or 'available', data.source or 'purchase',
        data.acquisitionPrice or 0, data.listedPrice or 0, data.minPrice or 0, DbHelpers.encode(data.consignment),
        data.acquiredFrom, data.employeeId, data.slotId, data.contractId, now, now,
    })
end

local UPDATE_COLUMNS = {
    status = 'status', acquisitionPrice = 'acquisition_price', listedPrice = 'listed_price', minPrice = 'min_price',
    acquiredFrom = 'acquired_from', employeeId = 'employee_id', slotId = 'slot_id', contractId = 'contract_id',
    saleContractId = 'sale_contract_id', soldAt = 'sold_at', closedAt = 'closed_at',
}

---@param id number
---@param fields table
---@return number affected
function InventoryRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.consignment ~= nil then clean.consignment = DbHelpers.encode(fields.consignment) end
    -- 0 clears the slot reference: NULL is written explicitly because nil fields are skipped by the helper.
    if fields.slotId == 0 then
        clean.slotId = 0
    end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.consignment = 'consignment'
    columns.updatedAt = 'updated_at'
    if clean.slotId == 0 then
        local sets, params = {}, {}
        for field, column in pairs(columns) do
            if field ~= 'slotId' and clean[field] ~= nil then
                sets[#sets + 1] = ('`%s` = ?'):format(column)
                params[#params + 1] = clean[field]
            end
        end
        sets[#sets + 1] = '`slot_id` = NULL'
        params[#params + 1] = id
        return MySQL.update.await(('UPDATE `%s` SET %s WHERE `id` = ?'):format(TABLE, table.concat(sets, ', ')), params) or 0
    end
    return DbHelpers.update(TABLE, id, clean, columns)
end

---Moves an inventory item to a new status only when it is still in one of the allowed statuses.
---@param id number
---@param fromStatuses string[]
---@param toStatus string
---@param extra table|nil additional columns to set
---@return boolean updated
function InventoryRepository.transition(id, fromStatuses, toStatus, extra)
    Migrations.await()
    local sets, params = { '`status` = ?', '`updated_at` = ?' }, { toStatus, os.time() }
    extra = extra or {}
    for field, column in pairs({ soldAt = 'sold_at', closedAt = 'closed_at', saleContractId = 'sale_contract_id', contractId = 'contract_id', slotId = 'slot_id' }) do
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
        ('UPDATE `%s` SET %s WHERE `id` = ? AND `status` IN (%s)'):format(TABLE, table.concat(sets, ', '), table.concat(marks, ', ')),
        params)
    return (tonumber(affected) or 0) > 0
end

---@param dealerId number
---@param since number epoch seconds
---@param employeeId number|nil
---@return number total acquisition spend today by an employee
function InventoryRepository.employeeSpendSince(dealerId, since, employeeId)
    Migrations.await()
    if not employeeId then return 0 end
    return tonumber(MySQL.scalar.await(
        ('SELECT COALESCE(SUM(`acquisition_price`), 0) FROM `%s` WHERE `dealer_id` = ? AND `employee_id` = ? AND `source` = \'purchase\' AND `created_at` >= ?'):format(TABLE),
        { dealerId, employeeId, since })) or 0
end

---@param dealerId number
---@return table[]
function InventoryRepository.soldItems(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` i JOIN `%s` v ON v.`id` = i.`vehicle_id` WHERE i.`dealer_id` = ? AND i.`status` = 'sold' ORDER BY i.`sold_at` DESC LIMIT 500"):format(SELECT, TABLE, VEHICLES),
        { dealerId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end
