-- server/db/operation.lua - idempotent operations ledger used by transfers and recoveries.
OperationRepository = {}

local TABLE = 'nb_vehicle_exchange_operations'

local COLUMNS = '`id`, `op_key`, `type`, `status`, `step`, `payload`, `result`, `error`, `created_at`, `updated_at`'

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        key = raw.op_key,
        type = raw.type,
        status = raw.status,
        step = raw.step,
        payload = DbHelpers.decode(raw.payload),
        result = DbHelpers.decode(raw.result),
        error = raw.error,
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
    }
end

function OperationRepository.ready()
    Migrations.await()
end

---@param key string
---@return table|nil
function OperationRepository.get(key)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `op_key` = ?'):format(COLUMNS, TABLE), { key }))
end

---Creates the operation row once. Returns the row that exists afterwards and whether this call created it.
---@param key string
---@param opType string
---@param payload table
---@return table operation, boolean created
function OperationRepository.claim(key, opType, payload)
    Migrations.await()
    local now = os.time()
    local inserted = MySQL.insert.await(
        ('INSERT IGNORE INTO `%s` (`op_key`, `type`, `status`, `step`, `payload`, `created_at`, `updated_at`) VALUES (?, ?, \'started\', \'init\', ?, ?, ?)'):format(TABLE),
        { key, opType, DbHelpers.encode(payload), now, now })
    local row = OperationRepository.get(key)
    return row, (tonumber(inserted) or 0) > 0
end

---@param key string
---@param fields { status?: string, step?: string, payload?: table, result?: table, error?: string }
---@return number affected
function OperationRepository.update(key, fields)
    Migrations.await()
    local sets, params = { '`updated_at` = ?' }, { os.time() }
    if fields.status then sets[#sets + 1] = '`status` = ?'; params[#params + 1] = fields.status end
    if fields.step then sets[#sets + 1] = '`step` = ?'; params[#params + 1] = fields.step end
    if fields.payload then sets[#sets + 1] = '`payload` = ?'; params[#params + 1] = DbHelpers.encode(fields.payload) end
    if fields.result then sets[#sets + 1] = '`result` = ?'; params[#params + 1] = DbHelpers.encode(fields.result) end
    if fields.error ~= nil then sets[#sets + 1] = '`error` = ?'; params[#params + 1] = fields.error end
    params[#params + 1] = key
    return MySQL.update.await(('UPDATE `%s` SET %s WHERE `op_key` = ?'):format(TABLE, table.concat(sets, ', ')), params) or 0
end

---@param statuses string[]
---@param limit? number
---@return table[]
function OperationRepository.listByStatus(statuses, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 50, 200))
    local marks, params = {}, {}
    for _, status in ipairs(statuses) do marks[#marks + 1] = '?'; params[#params + 1] = status end
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `status` IN (%s) ORDER BY `id` DESC LIMIT %d'):format(COLUMNS, TABLE, table.concat(marks, ', '), limit),
        params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param limit? number
---@return table[]
function OperationRepository.listRecent(limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 50, 200))
    local rows = MySQL.query.await(('SELECT %s FROM `%s` ORDER BY `id` DESC LIMIT %d'):format(COLUMNS, TABLE, limit)) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param key string
---@return number affected
function OperationRepository.remove(key)
    Migrations.await()
    return MySQL.update.await(('DELETE FROM `%s` WHERE `op_key` = ?'):format(TABLE), { key }) or 0
end
