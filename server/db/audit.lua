-- server/db/audit.lua - administrative audit trail.
AuditRepository = {}

local TABLE = 'nb_vehicle_exchange_audit'

local COLUMNS = '`id`, `admin_identifier`, `admin_name`, `action`, `reason`, `before_json`, `after_json`, `reference_type`, `reference_id`, `created_at`'

local function toRow(raw)
    return {
        id = tonumber(raw.id),
        adminIdentifier = raw.admin_identifier,
        adminName = raw.admin_name,
        action = raw.action,
        reason = raw.reason,
        before = DbHelpers.decode(raw.before_json),
        after = DbHelpers.decode(raw.after_json),
        referenceType = raw.reference_type,
        referenceId = raw.reference_id,
        createdAt = tonumber(raw.created_at),
    }
end

function AuditRepository.ready()
    Migrations.await()
end

---@param data table
---@return number|nil id
function AuditRepository.add(data)
    Migrations.await()
    return MySQL.insert.await(
        ('INSERT INTO `%s` (`admin_identifier`, `admin_name`, `action`, `reason`, `before_json`, `after_json`, `reference_type`, `reference_id`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'):format(TABLE),
        { data.adminIdentifier, data.adminName, data.action, data.reason, DbHelpers.encode(data.before),
          DbHelpers.encode(data.after), data.referenceType, data.referenceId and tostring(data.referenceId) or nil, os.time() })
end

---@param filters { admin?: string, action?: string, referenceType?: string, referenceId?: string, from?: number, to?: number, limit?: number, offset?: number }
---@return table[] entries, number total
function AuditRepository.list(filters)
    Migrations.await()
    filters = filters or {}
    local where = DbHelpers.where()
    if type(filters.admin) == 'string' and filters.admin ~= '' then
        local like = '%' .. DbHelpers.like(filters.admin) .. '%'
        where:add("(`admin_name` LIKE ? ESCAPE '!' OR `admin_identifier` LIKE ? ESCAPE '!')", like, like)
    end
    if type(filters.action) == 'string' and filters.action ~= '' then where:add('`action` = ?', filters.action) end
    if type(filters.referenceType) == 'string' and filters.referenceType ~= '' then where:add('`reference_type` = ?', filters.referenceType) end
    if filters.referenceId ~= nil then where:add('`reference_id` = ?', tostring(filters.referenceId)) end
    if tonumber(filters.from) then where:add('`created_at` >= ?', tonumber(filters.from)) end
    if tonumber(filters.to) then where:add('`created_at` <= ?', tonumber(filters.to)) end
    local limit = math.max(1, math.min(tonumber(filters.limit) or 60, 200))
    local offset = math.max(0, tonumber(filters.offset) or 0)
    local total = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(TABLE) .. where:sql(), where.params)) or 0
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s`%s ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(COLUMNS, TABLE, where:sql(), limit, offset),
        where.params) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list, total
end

---@param before number epoch seconds
---@return number deleted
function AuditRepository.trimOlderThan(before)
    Migrations.await()
    return tonumber(MySQL.update.await(('DELETE FROM `%s` WHERE `created_at` < ?'):format(TABLE), { before })) or 0
end
