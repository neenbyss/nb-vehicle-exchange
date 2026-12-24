-- server/services/employee.lua - staff of each dealership: hiring, roles, permissions, suspension, dismissal,
-- rehiring and the employee record with activity and commissions.
EmployeeService = {}
EmployeeService.__index = EmployeeService

function EmployeeService.new(deps)
    return setmetatable({
        employeeRepo = deps.employees,
        dealerSvc = deps.dealers,
        contractSvc = deps.contracts,
        financeSvc = deps.finance,
        auditSvc = deps.audit,
    }, EmployeeService)
end

local function now()
    return os.time()
end

local function cleanName(name, fallback)
    if type(name) == 'string' then
        local trimmed = name:match('^%s*(.-)%s*$')
        if #trimmed >= 1 then return trimmed:sub(1, 100) end
    end
    return fallback or 'employee'
end

-- Repository pass-throughs so services can share one employee dependency. -----------------------------

function EmployeeService:getByDealerIdentifier(dealerId, identifier)
    return self.employeeRepo.getByDealerIdentifier(dealerId, identifier)
end

function EmployeeService:get(id)
    return self.employeeRepo.get(id)
end

function EmployeeService:create(data)
    return self.employeeRepo.create(data)
end

function EmployeeService:updateRecord(id, fields)
    return self.employeeRepo.update(id, fields)
end

function EmployeeService:addEvent(employeeId, dealerId, event, detail, actor)
    return self.employeeRepo.addEvent(employeeId, dealerId, event, detail, actor)
end

function EmployeeService:listByDealer(dealerId)
    return self.employeeRepo.listByDealer(dealerId)
end

function EmployeeService:countActive(dealerId)
    return self.employeeRepo.countActive(dealerId)
end

---@param identifier string
---@return table[]
function EmployeeService:memberships(identifier)
    return self.employeeRepo.listActiveByIdentifier(identifier)
end

---Active or suspended employee row of a player in a dealership.
---@param dealerId number
---@param identifier string
---@return table|nil
function EmployeeService:find(dealerId, identifier)
    local employee = self.employeeRepo.getByDealerIdentifier(dealerId, identifier)
    if not employee or employee.status == 'fired' then return nil end
    return employee
end

---Active employee allowed to act. Suspended or fired employees answer nil.
---@param dealerId number
---@param identifier string
---@return table|nil
function EmployeeService:active(dealerId, identifier)
    local employee = self:find(dealerId, identifier)
    if not employee or employee.status ~= 'active' then return nil end
    return employee
end

---@param employee table|nil
---@param permission string
---@return boolean
function EmployeeService:can(employee, permission)
    if not employee or employee.status ~= 'active' then return false end
    return Rules.dealerCan(employee.role, permission, employee.permissions)
end

---@param employee table|nil
---@param permission string
---@return boolean ok, string|nil error
function EmployeeService:require(employee, permission)
    if not employee then return false, 'not_employee' end
    if employee.status == 'suspended' then return false, 'employee_suspended' end
    if employee.status ~= 'active' then return false, 'not_employee' end
    if not self:can(employee, permission) then return false, 'forbidden' end
    return true, nil
end

---Resolves the employee row of a source player for a dealership.
---@param src number
---@param dealerId number
---@return table|nil employee, string|nil identifier
function EmployeeService:fromSource(src, dealerId)
    local identifier = Framework.getIdentifier(src)
    if not identifier then return nil, nil end
    return self:active(dealerId, identifier), identifier
end

---@param employee table
---@param from number epoch
---@param to number epoch
---@return table stats
function EmployeeService:activityStats(employee, from, to)
    local contracts = self.contractSvc.listForDealer(employee.dealerId, { employeeIdentifier = employee.identifier, status = 'completed', limit = 200 })
    local sales, purchases, soldAmount, margin = 0, 0, 0, 0
    for _, contract in ipairs(contracts) do
        if contract.completedAt and contract.completedAt >= from and contract.completedAt <= to then
            if contract.type == 'dealer_sale' then
                sales = sales + 1
                soldAmount = soldAmount + contract.price
                margin = margin + ((contract.dealerRevenue or contract.price) - (contract.costBasis or 0))
            elseif contract.type == 'dealer_purchase' then
                purchases = purchases + 1
            end
        end
    end
    local commissions = self.financeSvc.commissionTotalsForEmployee(employee.dealerId, employee.identifier, from, to)
    return {
        sales = sales, purchases = purchases, soldAmount = soldAmount, margin = margin,
        commissions = commissions,
    }
end

---@param dealerId number
---@return table[] employees with their activity totals
function EmployeeService:list(dealerId)
    local from, to = 0, now()
    local list = {}
    for _, employee in ipairs(self.employeeRepo.listByDealer(dealerId)) do
        local stats = self:activityStats(employee, from, to)
        list[#list + 1] = {
            id = employee.id, dealerId = employee.dealerId, identifier = employee.identifier, name = employee.name,
            role = employee.role, permissions = employee.permissions, status = employee.status,
            hiredAt = employee.hiredAt, firedAt = employee.firedAt,
            stats = stats,
        }
    end
    return list
end

---Resolves a hiring target from a nearby source or a provided identifier/name.
---@param payload table { targetSrc?: number, identifier?: string, name?: string }
---@return string|nil identifier, string|nil name, string|nil error
function EmployeeService:resolveTarget(payload)
    if tonumber(payload.targetSrc) then
        local src = tonumber(payload.targetSrc)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return nil, nil, 'invalid_player' end
        return identifier, Framework.getName(src), nil
    end
    if type(payload.identifier) == 'string' and #payload.identifier >= 3 and #payload.identifier <= 64 then
        local online = Framework.getSourceFromIdentifier(payload.identifier)
        local name = online and Framework.getName(online) or payload.name
        if not name or type(name) ~= 'string' or #name == 0 then return nil, nil, 'name_required' end
        return payload.identifier, cleanName(name), nil
    end
    return nil, nil, 'invalid_player'
end

---Hires a player or rehires a dismissed one. Keeps the same row so old operations stay linked.
---@param src number
---@param dealerId number
---@param payload table
---@return table envelope
function EmployeeService:hire(src, dealerId, payload)
    local actor, actorIdentifier = self:fromSource(src, dealerId)
    local ok, err = self:require(actor, 'hire_employees')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealerSvc.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local role = payload.role or 'receptionist'
    local validRole = false
    for _, value in ipairs(Config.Business.roles) do
        if value == role and value ~= 'owner' then validRole = true end
    end
    if not validRole then return { success = false, error = 'invalid_role' } end

    local identifier, name, targetErr = self:resolveTarget(payload)
    if not identifier then return { success = false, error = targetErr } end
    if identifier == dealer.ownerIdentifier and role ~= 'manager' then
        return { success = false, error = 'invalid_role' }
    end

    local existing = self.employeeRepo.getByDealerIdentifier(dealerId, identifier)
    if existing then
        if existing.status ~= 'fired' then return { success = false, error = 'already_employed' } end
        self.employeeRepo.update(existing.id, {
            name = name, role = role, permissions = payload.permissions or nil, status = 'active',
            hiredAt = now(), firedAt = 0,
        })
        self.employeeRepo.addEvent(existing.id, dealerId, 'rehired', { role = role }, {
            identifier = actorIdentifier, name = actor.name,
        })
        self.auditSvc:log(src, 'employee_rehired', {
            referenceType = 'employee', referenceId = existing.id, after = { identifier = identifier, role = role },
        })
        return { success = true, data = { employee = self.employeeRepo.get(existing.id) } }
    end

    local limit = Config.Business.limits.maxEmployeesPerDealer or 60
    if self.employeeRepo.countActive(dealerId) >= limit then return { success = false, error = 'employee_limit' } end
    local id = self.employeeRepo.create({
        dealerId = dealerId, identifier = identifier, name = name, role = role,
        permissions = payload.permissions, status = 'active', hiredAt = now(),
    })
    if not id then return { success = false, error = 'unknown' } end
    self.employeeRepo.addEvent(id, dealerId, 'hired', { role = role }, { identifier = actorIdentifier, name = actor.name })
    self.auditSvc:log(src, 'employee_hired', {
        referenceType = 'employee', referenceId = id, after = { identifier = identifier, name = name, role = role },
    })
    return { success = true, data = { employee = self.employeeRepo.get(id) } }
end

---Changes role and permission overrides of an employee. The owner role cannot be changed here.
---@param src number
---@param dealerId number
---@param employeeId number
---@param payload table { role?: string, permissions?: table<string, boolean> }
---@return table envelope
function EmployeeService:update(src, dealerId, employeeId, payload)
    local actor, actorIdentifier = self:fromSource(src, dealerId)
    local ok, err = self:require(actor, 'hire_employees')
    if not ok then return { success = false, error = err } end
    local employee = self.employeeRepo.get(employeeId)
    if not employee or employee.dealerId ~= dealerId then return { success = false, error = 'employee_missing' } end
    if employee.role == 'owner' then return { success = false, error = 'owner_protected' } end
    if employee.identifier == actorIdentifier and employee.id == actor.id then return { success = false, error = 'cannot_edit_self' } end

    local before = { role = employee.role, permissions = employee.permissions }
    local update = {}
    if payload.role ~= nil then
        local validRole = false
        for _, value in ipairs(Config.Business.roles) do
            if value == payload.role and value ~= 'owner' then validRole = true end
        end
        if not validRole then return { success = false, error = 'invalid_role' } end
        update.role = payload.role
    end
    if payload.permissions ~= nil then
        if type(payload.permissions) ~= 'table' then return { success = false, error = 'invalid_payload' } end
        local clean = {}
        for perm, value in pairs(payload.permissions) do
            if type(perm) == 'string' and type(value) == 'boolean' then clean[perm] = value end
        end
        update.permissions = clean
    end
    if next(update) == nil then return { success = false, error = 'invalid_payload' } end
    self.employeeRepo.update(employeeId, update)
    self.employeeRepo.addEvent(employeeId, dealerId, 'updated', { before = before, after = update }, {
        identifier = actorIdentifier, name = actor.name,
    })
    self.auditSvc:log(src, 'employee_updated', {
        referenceType = 'employee', referenceId = employeeId, before = before, after = update,
    })
    return { success = true, data = { employee = self.employeeRepo.get(employeeId) } }
end

---Suspends or reactivates an employee. Suspended employees keep their history but cannot act.
---@param src number
---@param dealerId number
---@param employeeId number
---@param suspended boolean
---@return table envelope
function EmployeeService:suspend(src, dealerId, employeeId, suspended)
    local actor, actorIdentifier = self:fromSource(src, dealerId)
    local ok, err = self:require(actor, 'hire_employees')
    if not ok then return { success = false, error = err } end
    local employee = self.employeeRepo.get(employeeId)
    if not employee or employee.dealerId ~= dealerId then return { success = false, error = 'employee_missing' } end
    if employee.role == 'owner' or employee.id == actor.id then return { success = false, error = 'owner_protected' } end
    if employee.status == 'fired' then return { success = false, error = 'employee_fired' } end
    local status = suspended and 'suspended' or 'active'
    self.employeeRepo.update(employeeId, { status = status })
    self.employeeRepo.addEvent(employeeId, dealerId, suspended and 'suspended' or 'reactivated', nil, {
        identifier = actorIdentifier, name = actor.name,
    })
    self.auditSvc:log(src, suspended and 'employee_suspended' or 'employee_reactivated', {
        referenceType = 'employee', referenceId = employeeId,
        before = { status = employee.status }, after = { status = status },
    })
    return { success = true, data = { employee = self.employeeRepo.get(employeeId) } }
end

---Dismisses an employee. Pending commissions are kept for the manager to resolve.
---@param src number
---@param dealerId number
---@param employeeId number
---@param reason string|nil
---@return table envelope
function EmployeeService:fire(src, dealerId, employeeId, reason)
    local actor, actorIdentifier = self:fromSource(src, dealerId)
    local ok, err = self:require(actor, 'fire_employees')
    if not ok then return { success = false, error = err } end
    local employee = self.employeeRepo.get(employeeId)
    if not employee or employee.dealerId ~= dealerId then return { success = false, error = 'employee_missing' } end
    if employee.role == 'owner' or employee.id == actor.id then return { success = false, error = 'owner_protected' } end
    if employee.status == 'fired' then return { success = false, error = 'employee_fired' } end
    self.employeeRepo.update(employeeId, { status = 'fired', firedAt = now() })
    self.employeeRepo.addEvent(employeeId, dealerId, 'fired', { reason = reason }, {
        identifier = actorIdentifier, name = actor.name,
    })
    self.auditSvc:log(src, 'employee_fired', {
        reason = reason, referenceType = 'employee', referenceId = employeeId,
        before = { status = employee.status }, after = { status = 'fired' },
    })
    return { success = true, data = { employee = self.employeeRepo.get(employeeId) } }
end

---Employee record with history, activity and commissions.
---@param src number
---@param dealerId number
---@param employeeId number
---@return table envelope
function EmployeeService:detail(src, dealerId, employeeId)
    local actor, _ = self:fromSource(src, dealerId)
    local canHire, err = self:require(actor, 'hire_employees')
    local canFinance = self:can(actor, 'view_finance')
    if not canHire and not canFinance and not SafeEvent.Can(src, 'admin') then
        return { success = false, error = err or 'forbidden' }
    end
    local employee = self.employeeRepo.get(employeeId)
    if not employee or employee.dealerId ~= dealerId then return { success = false, error = 'employee_missing' } end
    local events = self.employeeRepo.eventsFor(employeeId, 80)
    local stats = self:activityStats(employee, 0, now())
    local commissions = self.financeSvc.listCommissions({ dealerId = dealerId, employeeIdentifier = employee.identifier, limit = 100 })
    local contracts = self.contractSvc.listForDealer(dealerId, { employeeIdentifier = employee.identifier, limit = 100 })
    return {
        success = true,
        data = {
            employee = {
                id = employee.id, identifier = employee.identifier, name = employee.name, role = employee.role,
                permissions = employee.permissions, status = employee.status, hiredAt = employee.hiredAt,
                firedAt = employee.firedAt, stats = stats,
            },
            events = events,
            commissions = commissions,
            contracts = contracts,
        },
    }
end
