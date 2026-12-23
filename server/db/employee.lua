-- server/db/employee.lua - dealership staff and their employment history.
EmployeeRepository = {}

local EMPLOYEES = 'nb_vehicle_exchange_employees'
local EVENTS = 'nb_vehicle_exchange_employee_events'

local COLUMNS = [[`id`, `dealer_id`, `identifier`, `name`, `role`, `permissions`, `status`, `hired_at`, `fired_at`, `created_at`, `updated_at`]]

local function toRow(raw)
    if not raw then return nil end
    return {
        id = tonumber(raw.id),
        dealerId = tonumber(raw.dealer_id),
        identifier = raw.identifier,
        name = raw.name,
        role = raw.role,
        permissions = DbHelpers.decode(raw.permissions),
        status = raw.status,
        hiredAt = tonumber(raw.hired_at),
        firedAt = tonumber(raw.fired_at),
        createdAt = tonumber(raw.created_at),
        updatedAt = tonumber(raw.updated_at),
    }
end

function EmployeeRepository.ready()
    Migrations.await()
end

---@param id number
---@return table|nil
function EmployeeRepository.get(id)
    Migrations.await()
    return toRow(MySQL.single.await(('SELECT %s FROM `%s` WHERE `id` = ?'):format(COLUMNS, EMPLOYEES), { tonumber(id) or 0 }))
end

---@param dealerId number
---@param identifier string
---@return table|nil
function EmployeeRepository.getByDealerIdentifier(dealerId, identifier)
    Migrations.await()
    return toRow(MySQL.single.await(
        ('SELECT %s FROM `%s` WHERE `dealer_id` = ? AND `identifier` = ?'):format(COLUMNS, EMPLOYEES),
        { dealerId, identifier }))
end

---@param dealerId number
---@return table[]
function EmployeeRepository.listByDealer(dealerId)
    Migrations.await()
    local rows = MySQL.query.await(
        ('SELECT %s FROM `%s` WHERE `dealer_id` = ? ORDER BY FIELD(`status`, \'active\', \'suspended\', \'fired\'), `name` ASC LIMIT 200'):format(COLUMNS, EMPLOYEES),
        { dealerId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---All active or suspended memberships of a player across dealerships.
---@param identifier string
---@return table[]
function EmployeeRepository.listActiveByIdentifier(identifier)
    Migrations.await()
    local rows = MySQL.query.await(
        ("SELECT %s FROM `%s` WHERE `identifier` = ? AND `status` IN ('active','suspended') ORDER BY `id` ASC LIMIT 50"):format(COLUMNS, EMPLOYEES),
        { identifier }) or {}
    local list = {}
    for i, raw in ipairs(rows) do list[i] = toRow(raw) end
    return list
end

---@param dealerId number
---@return number
function EmployeeRepository.countActive(dealerId)
    Migrations.await()
    return tonumber(MySQL.scalar.await(
        ("SELECT COUNT(*) FROM `%s` WHERE `dealer_id` = ? AND `status` IN ('active','suspended')"):format(EMPLOYEES), { dealerId })) or 0
end

---@param data table
---@return number|nil id
function EmployeeRepository.create(data)
    Migrations.await()
    local now = os.time()
    return MySQL.insert.await(
        ('INSERT INTO `%s` (`dealer_id`, `identifier`, `name`, `role`, `permissions`, `status`, `hired_at`, `created_at`, `updated_at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'):format(EMPLOYEES),
        { data.dealerId, data.identifier, data.name, data.role or 'receptionist', DbHelpers.encode(data.permissions),
          data.status or 'active', data.hiredAt or now, now, now })
end

local UPDATE_COLUMNS = {
    name = 'name', role = 'role', status = 'status', hiredAt = 'hired_at', firedAt = 'fired_at',
}

---@param id number
---@param fields table
---@return number affected
function EmployeeRepository.update(id, fields)
    Migrations.await()
    local clean = {}
    for field, value in pairs(fields) do
        if UPDATE_COLUMNS[field] then clean[field] = value end
    end
    if fields.permissions ~= nil then clean.permissions = DbHelpers.encode(fields.permissions) end
    clean.updatedAt = os.time()
    local columns = {}
    for field, column in pairs(UPDATE_COLUMNS) do columns[field] = column end
    columns.permissions = 'permissions'
    columns.updatedAt = 'updated_at'
    return DbHelpers.update(EMPLOYEES, id, clean, columns)
end

---@param employeeId number
---@param dealerId number
---@param event string
---@param detail table|nil
---@param actor { identifier?: string, name?: string }|nil
function EmployeeRepository.addEvent(employeeId, dealerId, event, detail, actor)
    Migrations.await()
    actor = actor or {}
    MySQL.insert.await(
        ('INSERT INTO `%s` (`employee_id`, `dealer_id`, `event`, `detail`, `actor_identifier`, `actor_name`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?)'):format(EVENTS),
        { employeeId, dealerId, event, DbHelpers.encode(detail), actor.identifier, actor.name, os.time() })
end

---@param employeeId number
---@param limit? number
---@return table[]
function EmployeeRepository.eventsFor(employeeId, limit)
    Migrations.await()
    limit = math.max(1, math.min(tonumber(limit) or 50, 200))
    local rows = MySQL.query.await(
        ('SELECT `id`, `employee_id`, `dealer_id`, `event`, `detail`, `actor_identifier`, `actor_name`, `created_at` FROM `%s` WHERE `employee_id` = ? ORDER BY `id` DESC LIMIT %d'):format(EVENTS, limit),
        { employeeId }) or {}
    local list = {}
    for i, raw in ipairs(rows) do
        list[i] = {
            id = tonumber(raw.id), employeeId = tonumber(raw.employee_id), dealerId = tonumber(raw.dealer_id),
            event = raw.event, detail = DbHelpers.decode(raw.detail), actorIdentifier = raw.actor_identifier,
            actorName = raw.actor_name, createdAt = tonumber(raw.created_at),
        }
    end
    return list
end
