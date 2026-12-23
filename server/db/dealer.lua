-- server/db/dealer.lua - dealerships and exhibition slots.
DealerRepository = {}

local DEALERS = 'nb_vehicle_exchange_dealers'
local SLOTS = 'nb_vehicle_exchange_slots'

local COLUMNS = [[`id`, `name`, `description`, `logo`, `accent`, `location`, `attention`, `society`, `society_account`,
    `owner_identifier`, `owner_name`, `manager_identifier`, `status`, `draft`, `settings`, `balance`, `created_by`,
    `created_at`, `updated_at`, `published_at`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        name = raw.name,
        description = raw.description or '',
        logo = raw.logo or '',
        accent = raw.accent or '',
        location = DbHelpers.decode(raw.location),
        attention = DbHelpers.decode(raw.attention),
        society = raw.society or '',
        societyAccount = raw.society_account or '',
        ownerIdentifier = raw.owner_identifier,
        ownerName = raw.owner_name,
        managerIdentifier = raw.manager_identifier,
        status = raw.status,
        draft = DbHelpers.decode(raw.draft),
        settings = DbHelpers.decode(raw.settings),
        balance = tonumber(raw.balance) or 0,
        createdBy = raw.created_by,
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
        publishedAt = tonumber(raw.published_at),
    }
end

local function slotRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        dealerId = tonumber(raw.dealer_id),
        code = raw.code,
        coords = DbHelpers.decode(raw.coords),
        heading = tonumber(raw.heading) or 0,
        status = raw.status,
        vehicleId = tonumber(raw.vehicle_id),
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
    }
end

function DealerRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function DealerRepository.get(id)
    Migrations.await()
    local raw = MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COLUMNS, DEALERS), { tonumber(id) or 0 })
    return toRow(raw)
end

---@return table[]
function DealerRepository.listAll()
    Migrations.await()
    local rows = MySQL.query.await(('SELECT %s FROM `%s` ORDER BY `id` ASC LIMIT 200'):format(COLUMNS, DEALERS)) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@return table[]
function DealerRepository.listPublished()
    Migrations.await()
    local rows = MySQL.query.await(("SELECT %s FROM `%s` WHERE `status` = 'published' ORDER BY `name` ASC LIMIT 200"):format(COLUMNS, DEALERS)) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@return number
function DealerRepository.count()
    Migrations.await()
    return tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(DEALERS))) or 0
end

---@param data table
---@return number|nil id
function DealerRepository.create(data)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(([[INSERT INTO `%s` (`name`, `description`, `logo`, `accent`, `location`, `attention`, `society`,
        `society_account`, `owner_identifier`, `owner_name`, `manager_identifier`, `status`, `draft`, `settings`, `balance`,
        `created_by`, `created_at`, `updated_at`, `published_at`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]]):format(DEALERS), {
        data.name or 'Draft', data.description or '', data.logo or '', data.accent or '',
        DbHelpers.encode(data.location), DbHelpers.encode(data.attention), data.society or '', data.societyAccount or '',
        data.ownerIdentifier, data.ownerName, data.managerIdentifier, data.status or 'draft',
        DbHelpers.encode(data.draft), DbHelpers.encode(data.settings), data.balance or 0, data.createdBy, now, now,
        data.status == 'published' and now or nil,
    })
end

local UPDATE_COLUMNS = {
    name = 'name', description = 'description', logo = 'logo', accent = 'accent', society = 'society',
    societyAccount = 'society_account', ownerIdentifier = 'owner_identifier', ownerName = 'owner_name',
    managerIdentifier = 'manager_identifier', status = 'status', balance = 'balance', publishedAt = 'published_at',
}

---@param id number
---@param fields table
---@return number affected
function DealerRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.location ~= nil then clean.location = DbHelpers.encode(fields.location) end
    if fields.attention ~= nil then clean.attention = DbHelpers.encode(fields.attention) end
    if fields.draft ~= nil then clean.draft = DbHelpers.encode(fields.draft) end
    if fields.settings ~= nil then clean.settings = DbHelpers.encode(fields.settings) end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.location = 'location'
    columns.attention = 'attention'
    columns.draft = 'draft'
    columns.settings = 'settings'
    columns.updatedAt = 'updated_at'
    return DbHelpers.update(DEALERS, id, clean, columns)
end

---Atomically adds to the internal ledger balance and returns the resulting balance, or nil when it would go negative.
---@param id number
---@param delta number positive credit, negative debit
---@return number|nil balanceAfter
function DealerRepository.applyBalance(id, delta)
    Migrations.await()
    delta = math.floor(tonumber(delta) or 0)
    if delta < 0 then
        local affected = MySQL.update.await(
            ('UPDATE `%s` SET `balance` = `balance` + ?, `updated_at` = ? WHERE `id` = ? AND `balance` >= ?'):format(DEALERS),
            { delta, os.time(), id, -delta })
        if (tonumber(affected) or 0) == 0 then return nil end
    else
        local affected = MySQL.update.await(
            ('UPDATE `%s` SET `balance` = `balance` + ?, `updated_at` = ? WHERE `id` = ?'):format(DEALERS),
            { delta, os.time(), id })
        if (tonumber(affected) or 0) == 0 then return nil end
    end
    return tonumber(MySQL.scalar.await(('SELECT `balance` FROM `%s` WHERE `id` = ?'):format(DEALERS), { id }))
end

---@param id number
---@return number
function DealerRepository.getBalance(id)
    Migrations.await()
    return tonumber(MySQL.scalar.await(('SELECT `balance` FROM `%s` WHERE `id` = ?'):format(DEALERS), { id })) or 0
end

-- Slots ---------------------------------------------------------------------------------------------------------

---@param dealerId number
---@return table[]
function DealerRepository.listSlots(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT `id`, `dealer_id`, `code`, `coords`, `heading`, `status`, `vehicle_id`, `created_at`, `updated_at` FROM `%s` WHERE `dealer_id` = ? ORDER BY `id` ASC LIMIT 200'):format(SLOTS),
        { dealerId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = slotRow(raw) end
    return list
end

---@param dealerId number
---@return table[]
function DealerRepository.listAllSlots(dealerId)
    return DealerRepository.listSlots(dealerId)
end

---@param id number
---@return table|nil
function DealerRepository.getSlot(id)
    Migrations.await()
    local raw = MySQL.single.await(
        ('SELECT `id`, `dealer_id`, `code`, `coords`, `heading`, `status`, `vehicle_id`, `created_at`, `updated_at` FROM `%s` WHERE `id` = ?'):format(SLOTS),
        { tonumber(id) or 0 })
    return slotRow(raw)
end

---@param dealerId number
---@param slot table { code, coords, heading }
---@return number|nil id
function DealerRepository.createSlot(dealerId, slot)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(
        ('INSERT INTO `%s` (`dealer_id`, `code`, `coords`, `heading`, `status`, `created_at`, `updated_at`) VALUES (?, ?, ?, ?, \'available\', ?, ?)'):format(SLOTS),
        { dealerId, slot.code, DbHelpers.encode(slot.coords), tonumber(slot.heading) or 0, now, now })
end

---@param id number
---@param fields table { code?, coords?, heading?, status?, vehicleId? }
---@return number affected
function DealerRepository.updateSlot(id, fields)
    Migrations.await()
    local sets, params = {}, {}
    if fields.code ~= nil then sets[#sets + 1] = '`code` = ?'; params[#params + 1] = fields.code end
    if fields.coords ~= nil then sets[#sets + 1] = '`coords` = ?'; params[#params + 1] = DbHelpers.encode(fields.coords) end
    if fields.heading ~= nil then sets[#sets + 1] = '`heading` = ?'; params[#params + 1] = tonumber(fields.heading) or 0 end
    if fields.status ~= nil then sets[#sets + 1] = '`status` = ?'; params[#params + 1] = fields.status end
    if fields.vehicleId ~= nil then
        sets[#sets + 1] = '`vehicle_id` = ?'
        params[#params + 1] = fields.vehicleId == 0 and nil or fields.vehicleId
    end
    if #sets == 0 then return 0 end
    sets[#sets + 1] = '`updated_at` = ?'
    params[#params + 1] = os.time()
    params[#params + 1] = id
    return MySQL.update.await(('UPDATE `%s` SET %s WHERE `id` = ?'):format(SLOTS, table.concat(sets, ', ')), params) or 0
end

---@param id number
---@return number affected
function DealerRepository.deleteSlot(id)
    Migrations.await()
    return MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(SLOTS), { tonumber(id) or 0 }) or 0
end

---Releases a slot: it becomes available and no longer points at a vehicle.
---@param id number
---@return number affected
function DealerRepository.clearSlot(id)
    Migrations.await()
    return MySQL.update.await(
        ("UPDATE `%s` SET `status` = 'available', `vehicle_id` = NULL, `updated_at` = ? WHERE `id` = ?"):format(SLOTS),
        { os.time(), tonumber(id) or 0 }) or 0
end

---@param vehicleId number
---@param dealerId number
---@return number affected
function DealerRepository.clearSlotByVehicle(vehicleId, dealerId)
    Migrations.await()
    return MySQL.update.await(
        ("UPDATE `%s` SET `status` = 'available', `vehicle_id` = NULL, `updated_at` = ? WHERE `vehicle_id` = ? AND `dealer_id` = ?"):format(SLOTS),
        { os.time(), tonumber(vehicleId) or 0, tonumber(dealerId) or 0 }) or 0
end

---@param dealerId number
---@return number
function DealerRepository.countSlots(dealerId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE `dealer_id` = ?'):format(SLOTS), { dealerId })) or 0
end
