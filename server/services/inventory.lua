-- server/services/inventory.lua - dealership inventory: listing, filters, prices, withdrawal and detail.
InventoryService = {}
InventoryService.__index = InventoryService

function InventoryService.new(deps)
    return setmetatable({
        inventory = deps.inventory,
        vehicles = deps.vehicles,
        dealers = deps.dealers,
        employees = deps.employees,
        negotiations = deps.negotiations,
        contracts = deps.contracts,
        catalog = deps.catalog,
        valuation = deps.valuation,
        audit = deps.audit,
    }, InventoryService)
end

local function now()
    return os.time()
end

---@param item table
---@param employee table the staff member who will read it
---@return table
function InventoryService:decorate(item, employee)
    local function can(permission) return Rules.dealerCan(employee.role, permission, employee.permissions) end
    local seesCost = DealerRules.seesCost({ view_finance = can('view_finance'), buy_vehicles = can('buy_vehicles'), edit_prices = can('edit_prices') })
    local vehicle = self.catalog:decorateVehicle(item.vehicle)
    local ageSeconds = math.max(0, now() - (item.createdAt or now()))
    local settings = self.dealers.get(item.dealerId)
    local valuation = self.valuation:estimate(item.vehicle, settings and settings.settings or nil)
    return {
        id = item.id, dealerId = item.dealerId, vehicleId = item.vehicleId, status = item.status, source = item.source,
        acquisitionPrice = seesCost and item.acquisitionPrice or nil, listedPrice = item.listedPrice, minPrice = item.minPrice,
        consignment = item.consignment, acquiredFrom = item.acquiredFrom, employeeId = item.employeeId,
        slotId = item.slotId, contractId = item.contractId, saleContractId = item.saleContractId,
        createdAt = item.createdAt, updatedAt = item.updatedAt, soldAt = item.soldAt, closedAt = item.closedAt,
        ageDays = math.floor(ageSeconds / 86400), ageHours = math.floor(ageSeconds / 3600),
        margin = seesCost and item.status == 'sold' and item.source ~= 'consignment' and (item.listedPrice - item.acquisitionPrice) or nil,
        valuation = valuation,
        vehicle = {
            id = vehicle.id, plate = vehicle.plate, model = vehicle.model, modelLabel = vehicle.modelLabel,
            photo = vehicle.photo, class = vehicle.class, category = vehicle.category, color = vehicle.color,
            mileage = vehicle.mileage, engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth,
            mods = vehicle.mods, registrationStatus = vehicle.registrationStatus, transferStatus = vehicle.transferStatus,
            ownerType = vehicle.ownerType, ownerRef = vehicle.ownerRef, ownerName = vehicle.ownerName,
        },
    }
end

---@param src number
---@param dealerId number
---@param filters table|nil
---@return table envelope
function InventoryService:list(src, dealerId, filters)
    local employee = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'view_inventory')
    if not ok then return { success = false, error = err } end
    filters = type(filters) == 'table' and filters or {}
    local items, total = self.inventory.list({
        dealerId = dealerId, status = filters.status, search = filters.search, category = filters.category,
        minPrice = filters.minPrice, maxPrice = filters.maxPrice, from = filters.from, to = filters.to,
        sort = filters.sort, limit = filters.limit, offset = filters.offset,
    })
    local list = {}
    for i, item in ipairs(items) do list[i] = self:decorate(item, employee) end
    return { success = true, data = { items = list, total = total } }
end

---@param src number
---@param dealerId number
---@param inventoryId number
---@return table envelope
function InventoryService:detail(src, dealerId, inventoryId)
    local employee = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'view_inventory')
    if not ok then return { success = false, error = err } end
    local item = self.inventory.get(inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    local view = self:decorate(item, employee)
    local seesFinance = Rules.dealerCan(employee.role, 'view_finance', employee.permissions)
    local related = {}
    for _, contract in ipairs(seesFinance and self.contracts:listDealer(dealerId, { limit = 100 }, true) or {}) do
        if contract.vehicleId == item.vehicleId then related[#related + 1] = contract end
    end
    view.contracts = related
    local events = {}
    for i, event in ipairs((self.vehicles.eventsFor(item.vehicleId, 60, 0))) do
        events[i] = {
            id = event.id, type = event.type, origin = event.origin, createdAt = event.createdAt,
            actorName = event.actorName, details = seesFinance and event.details or nil,
        }
    end
    view.events = events
    view.openNegotiation = self.negotiations.getOpenForInventory(item.id)
    return { success = true, data = view }
end

---@param src number
---@param dealerId number
---@param inventoryId number
---@param payload { listedPrice?: number, minPrice?: number }
---@return table envelope
function InventoryService:updatePrice(src, dealerId, inventoryId, payload)
    local employee, identifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'edit_prices')
    if not ok then return { success = false, error = err } end
    local item = self.inventory.get(inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    if Rules.INVENTORY_CLOSED[item.status] then return { success = false, error = 'inventory_closed' } end
    local dealer = self.dealers.get(dealerId)
    local settings = DealerRules.settings(dealer.settings)
    local listed = payload.listedPrice ~= nil and tonumber(payload.listedPrice) or item.listedPrice
    local minPrice = payload.minPrice ~= nil and tonumber(payload.minPrice) or item.minPrice
    if not Rules.isMoney(listed) or listed <= 0 then return { success = false, error = 'invalid_amount' } end
    if not Rules.isMoney(minPrice) or minPrice < 0 then return { success = false, error = 'invalid_amount' } end
    if minPrice > listed then return { success = false, error = 'min_above_listed' } end
    if listed < settings.minSalePrice then return { success = false, error = 'below_min_price' } end
    if listed > settings.maxSalePrice then return { success = false, error = 'above_max_price' } end
    if item.source == 'consignment' then
        local consignment = item.consignment or {}
        if consignment.minPrice and minPrice < consignment.minPrice then return { success = false, error = 'below_consignment_min' } end
        if listed < (consignment.minPrice or 0) then return { success = false, error = 'below_consignment_min' } end
    end
    self.inventory.update(inventoryId, { listedPrice = math.floor(listed), minPrice = math.floor(minPrice) })
    self.audit:log(src, 'inventory_price_updated', {
        referenceType = 'inventory', referenceId = inventoryId,
        before = { listedPrice = item.listedPrice, minPrice = item.minPrice },
        after = { listedPrice = listed, minPrice = minPrice, by = identifier },
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { item = self:decorate(self.inventory.get(inventoryId), employee) } }
end

---Withdraws a purchased vehicle from sale. Consigned vehicles are handled through the consignment flow.
---@param src number
---@param dealerId number
---@param inventoryId number
---@param reason string|nil
---@return table envelope
function InventoryService:withdraw(src, dealerId, inventoryId, reason)
    local employee = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'edit_prices')
    if not ok then return { success = false, error = err } end
    local item = self.inventory.get(inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    if item.source == 'consignment' then return { success = false, error = 'use_consignment_cancel' } end
    if Rules.INVENTORY_CLOSED[item.status] then return { success = false, error = 'inventory_closed' } end
    if self.negotiations.getOpenForInventory(item.id) then return { success = false, error = 'vehicle_in_deal' } end
    if not self.inventory.transition(item.id, { 'available', 'reserved', 'pending_receipt' }, 'withdrawn', { closedAt = now() }) then
        return { success = false, error = 'inventory_conflict' }
    end
    self.dealers.clearSlotByVehicle(item.vehicleId, dealerId)
    self.audit:log(src, 'inventory_withdrawn', {
        reason = reason, referenceType = 'inventory', referenceId = inventoryId,
        before = { status = item.status }, after = { status = 'withdrawn' },
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { item = self:decorate(self.inventory.get(inventoryId), employee) } }
end

---Returns consigned vehicles whose agreement ran out to their owners. A listing under negotiation waits for it to close.
---@param nowTs number
---@return number released
function InventoryService:expireConsignments(nowTs)
    local released = 0
    for _, item in ipairs(self.inventory.listExpiredConsignments(nowTs, 50)) do
        if not self.negotiations.getOpenForInventory(item.id)
            and self.inventory.transition(item.id, { 'consignment', 'available' }, 'withdrawn', { closedAt = nowTs }) then
            self.vehicles.update(item.vehicleId, { transferStatus = 'available' })
            self.vehicles.addEvent(item.vehicleId, 'consignment_end', 'system', {}, {
                dealerId = item.dealerId, details = { expired = true },
            })
            self.dealers.clearSlotByVehicle(item.vehicleId, item.dealerId)
            PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = item.dealerId })
            released = released + 1
        end
    end
    return released
end

---Public catalog of a published dealership: only available vehicles and commercial data.
---@param dealerId number
---@param filters table|nil
---@return table envelope
function InventoryService:publicCatalog(dealerId, filters)
    local dealer = self.dealers.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    filters = type(filters) == 'table' and filters or {}
    local items = self.inventory.list({
        dealerId = dealerId, onlyAvailable = true, search = filters.search, category = filters.category,
        minPrice = filters.minPrice, maxPrice = filters.maxPrice, sort = filters.sort,
        limit = math.min(tonumber(filters.limit) or 40, 100), offset = filters.offset,
    })
    local settings = DealerRules.settings(dealer.settings)
    local list = {}
    for _, item in ipairs(items) do
        local vehicle = self.catalog:decorateVehicle(item.vehicle)
        list[#list + 1] = {
            id = item.id, status = item.status, source = item.source, listedPrice = item.listedPrice,
            ageDays = math.floor(math.max(0, now() - item.createdAt) / 86400),
            vehicle = {
                id = vehicle.id, plate = vehicle.plate, model = vehicle.model, modelLabel = vehicle.modelLabel,
                photo = vehicle.photo, category = vehicle.category, color = vehicle.color, mileage = vehicle.mileage,
                engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth, mods = vehicle.mods,
                engineCondition = VehicleRules.conditionBucket(vehicle.engineHealth),
                bodyCondition = VehicleRules.conditionBucket(vehicle.bodyHealth),
            },
        }
    end
    return { success = true, data = {
        dealer = { id = dealer.id, name = dealer.name, description = dealer.description, logo = dealer.logo, accent = dealer.accent, location = dealer.location, attention = dealer.attention },
        items = list,
        open = DealerRules.isOpenAt(settings, DealerRules.hourOf(now())),
        autoSaleEnabled = settings.autoSaleEnabled == true and DealerRules.autoSaleAvailable(settings, DealerRules.hourOf(now())),
        autoBuyEnabled = settings.autoBuyEnabled == true,
    } }
end
