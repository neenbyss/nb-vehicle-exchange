-- server/services/admin.lua - global administration: search, corrections, operation recovery and overview.
AdminService = {}
AdminService.__index = AdminService

function AdminService.new(deps)
    return setmetatable({
        -- Instance properties. Must NOT share a name with any AdminService prototype method
        -- (Lua instance lookup shadows prototype methods).
        vehicleSvc = deps.vehicles,        -- VehicleService
        dealerSvc = deps.dealers,          -- DealerService
        inventorySvc = deps.inventory,     -- InventoryService
        contractSvc = deps.contracts,      -- ContractService
        financeSvc = deps.finance,         -- FinanceService
        employeeSvc = deps.employees,      -- EmployeeService
        negotiationSvc = deps.negotiations, -- NegotiationService
        auditSvc = deps.audit,             -- AuditService
        operationRepo = deps.operations,   -- OperationRepository
        transfer = deps.transfer,          -- TransferService
        vehicleRepo = deps.vehicleRepo,    -- VehicleRepository (by-plate lookups)
        catalog = deps.catalog,            -- CatalogService
        inventoryRepo = deps.inventoryRepo, -- InventoryRepository (active listing by vehicle)
    }, AdminService)
end

---Connected characters, so staff pick a person by name instead of looking up an identifier.
---@return { src: number, identifier: string, name: string }[]
function AdminService:onlinePlayers()
    local list = {}
    for _, src in ipairs(Framework.getPlayers()) do
        src = tonumber(src)
        local identifier = src and Framework.getIdentifier(src)
        if identifier then
            list[#list + 1] = { src = src, identifier = identifier, name = Framework.getName(src) or identifier }
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end

---Global overview for the administration panel.
---@return table
function AdminService:overview()
    local dealers = self.dealerSvc:adminList()
    local counts = { dealers = #dealers, published = 0, draft = 0, disabled = 0 }
    for _, dealer in ipairs(dealers) do
        if dealer.status == 'published' then counts.published = counts.published + 1
        elseif dealer.status == 'draft' then counts.draft = counts.draft + 1
        elseif dealer.status == 'disabled' then counts.disabled = counts.disabled + 1 end
    end
    local contractsTotal = select(2, self.contractSvc:search({ limit = 1 }))
    local vehiclesTotal = select(2, self.vehicleRepo.list({ limit = 1 }))
    local failed = self.operationRepo.listByStatus({ 'failed', 'started' }, 50)
    return {
        counts = counts, contracts = contractsTotal, vehicles = vehiclesTotal,
        operations = { pending = #failed },
    }
end

---@param query string
---@return table results
function AdminService:globalSearch(query)
    query = type(query) == 'string' and query:match('^%s*(.-)%s*$') or ''
    local results = { vehicles = {}, contracts = {}, dealers = {}, employees = {}, inventory = {} }
    if #query < 2 then return results end
    local term = query:sub(1, 64)

    local vehicle, matchedAlias = self.vehicleRepo.findByPlate(Rules.normalizePlate(term))
    local vehicles = {}
    if vehicle then
        vehicles[#vehicles + 1] = vehicle
    elseif tonumber(term) then
        local byId = self.vehicleRepo.getById(tonumber(term))
        if byId then vehicles[#vehicles + 1] = byId end
    end
    local listed = self.vehicleRepo.list({ search = term, limit = 20 })
    local seen = {}
    for _, item in ipairs(vehicles) do seen[item.id] = true end
    for _, item in ipairs(listed) do
        if not seen[item.id] then seen[item.id] = true; vehicles[#vehicles + 1] = item end
    end
    for i, item in ipairs(vehicles) do
        local decorated = self.catalog:decorateVehicle(item)
        decorated.matchedAlias = matchedAlias or nil
        results.vehicles[i] = decorated
    end

    local contracts = self.contractSvc:search({ number = term, limit = 10 })
    local byPlate = self.contractSvc:search({ plate = term, limit = 10 })
    local byPlayer = self.contractSvc:search({ player = term, limit = 10 })
    local contractSeen = {}
    for _, list in ipairs({ contracts, byPlate, byPlayer }) do
        for _, contract in ipairs(list) do
            if not contractSeen[contract.id] then
                contractSeen[contract.id] = true
                results.contracts[#results.contracts + 1] = self.contractSvc:view(contract, true)
            end
        end
    end

    local lower = term:lower()
    for _, dealer in ipairs(self.dealerSvc:adminList()) do
        if dealer.name:lower():find(lower, 1, true) or tostring(dealer.id) == term then
            results.dealers[#results.dealers + 1] = dealer
        end
    end
    for _, dealer in ipairs(self.dealerSvc:adminList()) do
        for _, employee in ipairs(self.employeeSvc:list(dealer.id)) do
            if employee.name:lower():find(lower, 1, true) or employee.identifier:lower():find(lower, 1, true) then
                results.employees[#results.employees + 1] = {
                    id = employee.id, dealerId = dealer.id, dealerName = dealer.name, name = employee.name,
                    identifier = employee.identifier, role = employee.role, status = employee.status,
                }
            end
        end
    end
    local items = self.inventoryRepo.list({ search = term, limit = 10 })
    for _, item in ipairs(items) do
        results.inventory[#results.inventory + 1] = {
            id = item.id, dealerId = item.dealerId, vehicleId = item.vehicleId, status = item.status,
            listedPrice = item.listedPrice, plate = item.vehicle.plate, model = item.vehicle.model,
            modelLabel = item.vehicle.modelLabel, source = item.source,
        }
    end
    return results
end

---@param filters table
---@return table[] vehicles, number total
function AdminService:vehicles(filters)
    local list, total = self.vehicleRepo.list(filters)
    local out = {}
    for i, vehicle in ipairs(list) do
        local decorated = self.catalog:decorateVehicle(vehicle)
        decorated.transfers = self.vehicleRepo.countTransfers(vehicle.id)
        decorated.listing = self.inventoryRepo.getActiveByVehicle(vehicle.id) ~= nil
        out[i] = decorated
    end
    return out, total
end

---@param vehicleId number
---@return table|nil
function AdminService:vehicleDetail(vehicleId)
    local vehicle = self.vehicleRepo.getById(vehicleId)
    if not vehicle then return nil end
    local decorated = self.catalog:decorateVehicle(vehicle)
    decorated.events = self.vehicleSvc:formatEvents((self.vehicleRepo.eventsFor(vehicleId, 150, 0)), true)
    decorated.plates = self.vehicleRepo.platesFor(vehicleId)
    decorated.transfers = self.vehicleRepo.countTransfers(vehicleId)
    decorated.listing = self.inventoryRepo.getActiveByVehicle(vehicleId)
    decorated.contracts = self.contractSvc:search({ vehicleId = vehicle.id, limit = 20 })
    return decorated
end

---@return table[] recent operations
function AdminService:operationsList()
    return self.operationRepo.listRecent(80)
end

---Retries a failed or interrupted operation. The transfer engine is idempotent.
---@param src number
---@param key string
---@return table envelope
function AdminService:retryOperation(src, key)
    local operation = self.operationRepo.get(key)
    if not operation then return { success = false, error = 'operation_missing' } end
    if operation.status == 'committed' then return { success = true, data = { operation = operation } } end
    local contractId = operation.payload and tonumber(operation.payload.contractId) or nil
    if not contractId then return { success = false, error = 'operation_invalid' } end
    -- The money may not be where it should, so running the payment again could take it twice.
    if TransferService.needsManualReview(operation) then
        return { success = false, error = operation.error == 'reversal_failed' and 'reversal_failed' or 'money_unverified' }
    end
    if operation.status == 'failed' then
        -- Keep the failed step: the transfer engine resumes from the last completed step and never repeats a step that already happened.
        self.operationRepo.update(key, { status = 'started', error = nil })
    end
    local result = self.transfer:complete(src, contractId)
    self.auditSvc:log(src, 'operation_retried', {
        referenceType = 'operation', referenceId = key, after = { success = result.success, error = result.error },
    })
    return result
end

---@return table[] audit entries, number total
function AdminService:auditList(filters)
    return self.auditSvc:list(filters)
end