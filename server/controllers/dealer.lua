-- server/controllers/dealer.lua - business tablet operations for dealership employees.
DealerController = {}

local ID = { type = 'integer', required = true, min = 1 }
local OPT_ID = { type = 'integer', min = 1 }
local MONEY = { type = 'integer', required = true, min = 1, max = 1000000000000 }
local NOTE = { type = 'string', maxLength = 160, pattern = '^[^%c]*$' }
local REASON = { type = 'string', maxLength = 240, pattern = '^[^%c]*$' }
local TEXT = { type = 'string', maxLength = 600, pattern = '^[^%c]*$' }
local COORDS = { type = 'table', required = true, properties = {
    x = { type = 'number', required = true, min = -100000, max = 100000 },
    y = { type = 'number', required = true, min = -100000, max = 100000 },
    z = { type = 'number', required = true, min = -10000, max = 10000 },
    heading = { type = 'number', min = -360, max = 360 },
} }
local PERIOD = { type = 'string', enum = { 'today', '7d', 'month', 'prev_month', 'custom' } }

local function nearbyPlayers(src, radius)
    local ped = GetPlayerPed(src)
    if not ped or ped <= 0 then return {} end
    local origin = GetEntityCoords(ped)
    local list = {}
    for _, other in ipairs(Framework.getPlayers()) do
        other = tonumber(other)
        if other and other ~= src then
            local otherPed = GetPlayerPed(other)
            if otherPed and otherPed > 0 then
                local distance = #(origin - GetEntityCoords(otherPed))
                if distance <= radius then
                    list[#list + 1] = { src = other, identifier = Framework.getIdentifier(other), name = Framework.getName(other), distance = math.floor(distance * 10 + 0.5) / 10 }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    return list
end

local function permissionMap(employee)
    local map = {}
    for permission in pairs(Config.Business.permissionLabels) do
        map[permission] = Rules.dealerCan(employee.role, permission, employee.permissions)
    end
    return map
end

local function staffContext(src, dealerId)
    local identifier = Framework.getIdentifier(src)
    if not identifier then return nil, 'invalid_player' end
    local employee = App.employee:find(dealerId, identifier)
    if not employee then return nil, 'not_employee' end
    if employee.status == 'suspended' then return nil, 'employee_suspended' end
    if employee.status ~= 'active' then return nil, 'not_employee' end
    return employee, nil, identifier
end

local function requirePermission(src, dealerId, permission)
    local employee, err, identifier = staffContext(src, dealerId)
    if not employee then return nil, nil, err end
    if not Rules.dealerCan(employee.role, permission, employee.permissions) then return nil, nil, 'forbidden' end
    return employee, identifier, nil
end

RpcRouter.operation('dealerSnapshot', {
    schema = { dealerId = ID, period = PERIOD, from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 } },
    rateLimit = { maxRequests = 12, windowMs = 1000 },
    handler = function(src, payload)
        local employee, identifier, err = staffContext(src, payload.dealerId)
        if not employee then return { success = false, error = err } end
        local dealer = App.dealer:staffView(payload.dealerId)
        if not dealer then return { success = false, error = 'dealer_missing' } end
        local permissions = permissionMap(employee)
        DealerRules.redactStaffView(dealer, permissions)
        local report = permissions.view_stats and App.stats:report(payload.dealerId, payload.period or 'today', payload.from, payload.to) or nil
        local negotiations = App.negotiation:listForDealer(payload.dealerId, nil, identifier)
        local contracts = permissions.view_contracts and App.contract:listDealer(payload.dealerId, { limit = 30 }, permissions.view_finance) or {}
        local employees = (permissions.hire_employees or permissions.view_stats or permissions.view_finance) and App.employee:list(payload.dealerId) or {}
        local finance = nil
        if permissions.view_finance then
            local movements = App.finance:movements(payload.dealerId, { limit = 40 })
            local commissions = App.finance:commissions(payload.dealerId, { limit = 60 })
            finance = {
                balance = App.finance:balance(App.db.dealer.get(payload.dealerId)),
                movements = movements,
                commissions = commissions,
                totals = App.finance:commissionTotals(payload.dealerId),
            }
        end
        local inventory = permissions.view_inventory and App.inventory:list(src, payload.dealerId, { limit = 100 }) or { success = false, data = { items = {}, total = 0 } }
        return { success = true, data = {
            dealer = dealer, me = { identifier = identifier, id = employee.id, name = employee.name, role = employee.role, permissions = employee.permissions },
            permissions = permissions, report = report, negotiations = negotiations, contracts = contracts,
            employees = employees, finance = finance, inventory = inventory.data,
            nearby = nearbyPlayers(src, (Config.Transfer.dealerDistance or 4) + 10),
            config = { currency = Config.Business.currency, roles = Config.Business.roles, permissionLabels = Config.Business.permissionLabels, paymentMethods = { 'bank', 'cash' } },
        } }
    end,
})

RpcRouter.operation('dealerInventory', {
    schema = {
        dealerId = ID, status = { type = 'string', maxLength = 24 }, search = { type = 'string', maxLength = 64 },
        category = { type = 'string', maxLength = 32 }, minPrice = OPT_ID, maxPrice = OPT_ID,
        from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 },
        sort = { type = 'string', enum = { 'price_asc', 'price_desc', 'oldest', 'age' } },
        limit = { type = 'integer', min = 1, max = 100 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.inventory:list(src, payload.dealerId, payload)
    end,
})

RpcRouter.operation('dealerInventoryDetail', {
    schema = { dealerId = ID, inventoryId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.inventory:detail(src, payload.dealerId, payload.inventoryId)
    end,
})

RpcRouter.operation('dealerUpdatePrice', {
    schema = { dealerId = ID, inventoryId = ID, listedPrice = MONEY, minPrice = { type = 'integer', min = 0, max = 1000000000000 } },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.inventory:updatePrice(src, payload.dealerId, payload.inventoryId, payload)
    end,
})

RpcRouter.operation('dealerWithdrawInventory', {
    schema = { dealerId = ID, inventoryId = ID, reason = REASON },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.inventory:withdraw(src, payload.dealerId, payload.inventoryId, payload.reason)
    end,
})

RpcRouter.operation('dealerPlayerVehicles', {
    schema = { dealerId = ID, playerIdentifier = { type = 'string', required = true, minLength = 3, maxLength = 64 } },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(src, payload)
        local employee, _, err = staffContext(src, payload.dealerId)
        if not employee then return { success = false, error = err } end
        -- Buying a car and taking it on consignment both start by picking one of the customer's vehicles.
        if not Rules.dealerCan(employee.role, 'buy_vehicles', employee.permissions)
            and not Rules.dealerCan(employee.role, 'manage_consignment', employee.permissions) then
            return { success = false, error = 'forbidden' }
        end
        local dealer = App.db.dealer.get(payload.dealerId)
        if not dealer then return { success = false, error = 'dealer_missing' } end
        local playerSrc = Framework.getSourceFromIdentifier(payload.playerIdentifier)
        if not playerSrc then return { success = false, error = 'party_offline' } end
        local vehicles = {}
        for _, vehicle in ipairs(App.db.vehicle.listByOwner('player', payload.playerIdentifier)) do
            local open = App.db.negotiation.getOpenForVehicle(vehicle.id)
            local listing = App.db.inventory.getActiveByVehicle(vehicle.id)
            local sellable, reason = VehicleRules.canSell(vehicle, { ownerIdentifier = payload.playerIdentifier, openNegotiation = open ~= nil, activeListing = listing ~= nil })
            local decorated = App.catalog:decorateVehicle(vehicle)
            decorated.canSell = sellable
            decorated.sellBlockedReason = reason
            decorated.estimate = App.valuation:estimate(vehicle, dealer.settings)
            vehicles[#vehicles + 1] = decorated
        end
        return { success = true, data = {
            player = { identifier = payload.playerIdentifier, name = Framework.getName(playerSrc) },
            vehicles = vehicles,
            settings = DealerRules.settings(dealer.settings),
        } }
    end,
})

RpcRouter.operation('dealerPurchaseOffer', {
    schema = {
        dealerId = ID, vehicleId = ID, playerIdentifier = { type = 'string', required = true, minLength = 3, maxLength = 64 },
        price = MONEY, note = NOTE,
    },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'buy_vehicles')
        if not employee then return { success = false, error = err } end
        local playerSrc = Framework.getSourceFromIdentifier(payload.playerIdentifier)
        if not playerSrc then return { success = false, error = 'party_offline' } end
        local inRange = SafeEvent.ValidateDistance(src, GetEntityCoords(GetPlayerPed(playerSrc)), (Config.Transfer.dealerDistance or 4) + 5.0)
        if not inRange then return { success = false, error = 'too_far' } end
        return App.negotiation:createDealerPurchase(src, payload)
    end,
})

RpcRouter.operation('dealerSaleOffer', {
    schema = {
        dealerId = ID, inventoryId = ID, buyerIdentifier = { type = 'string', required = true, minLength = 3, maxLength = 64 },
        price = MONEY, note = NOTE, paymentMethod = { type = 'string', enum = { 'bank', 'cash' } },
    },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'sell_vehicles')
        if not employee then return { success = false, error = err } end
        local buyerSrc = Framework.getSourceFromIdentifier(payload.buyerIdentifier)
        if not buyerSrc then return { success = false, error = 'party_offline' } end
        local inRange = SafeEvent.ValidateDistance(src, GetEntityCoords(GetPlayerPed(buyerSrc)), (Config.Transfer.dealerDistance or 4) + 8.0)
        if not inRange then return { success = false, error = 'too_far' } end
        return App.negotiation:createDealerSale(src, payload)
    end,
})

RpcRouter.operation('dealerNegotiationAction', {
    schema = { dealerId = ID, negotiationId = ID, action = { type = 'string', required = true, enum = { 'accept', 'reject', 'cancel', 'approve' } }, amount = MONEY, note = NOTE },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = staffContext(src, payload.dealerId)
        if not employee then return { success = false, error = err } end
        local negotiation = App.db.negotiation.get(payload.negotiationId)
        if not negotiation or negotiation.dealerId ~= payload.dealerId then return { success = false, error = 'negotiation_missing' } end
        if payload.action == 'accept' then return App.negotiation:accept(src, payload.negotiationId) end
        if payload.action == 'reject' then return App.negotiation:reject(src, payload.negotiationId) end
        if payload.action == 'cancel' then return App.negotiation:cancel(src, payload.negotiationId) end
        if payload.action == 'approve' then return App.negotiation:approve(src, payload.negotiationId) end
        return { success = false, error = 'invalid_payload' }
    end,
})

RpcRouter.operation('dealerContract', {
    schema = { dealerId = ID, contractId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local employee, err = staffContext(src, payload.dealerId)
        if not employee then return { success = false, error = err } end
        local contract = App.db.contract.get(payload.contractId)
        if not contract or contract.dealerId ~= payload.dealerId then return { success = false, error = 'contract_missing' } end
        return App.contract:getForViewer(src, payload.contractId)
    end,
})

RpcRouter.operation('dealerEmployees', {
    schema = { dealerId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local employee, _, err = staffContext(src, payload.dealerId)
        if not employee then return { success = false, error = err } end
        local allowed = Rules.dealerCan(employee.role, 'hire_employees', employee.permissions)
            or Rules.dealerCan(employee.role, 'view_stats', employee.permissions)
            or Rules.dealerCan(employee.role, 'view_finance', employee.permissions)
        if not allowed then return { success = false, error = 'forbidden' } end
        return { success = true, data = { employees = App.employee:list(payload.dealerId) } }
    end,
})

RpcRouter.operation('dealerHire', {
    schema = {
        dealerId = ID, targetSrc = { type = 'integer', min = 1 }, identifier = { type = 'string', minLength = 3, maxLength = 64 },
        name = { type = 'string', maxLength = 100, pattern = '^[^%c]*$' }, role = { type = 'string', required = true, enum = Config.Business.roles },
    },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'hire_employees')
        if not employee then return { success = false, error = err } end
        if payload.targetSrc then
            local inRange = SafeEvent.ValidateDistance(src, GetEntityCoords(GetPlayerPed(payload.targetSrc)), (Config.Transfer.dealerDistance or 4) + 5.0)
            if not inRange then return { success = false, error = 'too_far' } end
        end
        return App.employee:hire(src, payload.dealerId, payload)
    end,
})

RpcRouter.operation('dealerUpdateEmployee', {
    schema = {
        dealerId = ID, employeeId = ID, role = { type = 'string', enum = Config.Business.roles },
        permissions = { type = 'table' },
    },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'hire_employees')
        if not employee then return { success = false, error = err } end
        return App.employee:update(src, payload.dealerId, payload.employeeId, payload)
    end,
})

RpcRouter.operation('dealerSuspendEmployee', {
    schema = { dealerId = ID, employeeId = ID, suspended = { type = 'boolean', required = true } },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'hire_employees')
        if not employee then return { success = false, error = err } end
        return App.employee:suspend(src, payload.dealerId, payload.employeeId, payload.suspended)
    end,
})

RpcRouter.operation('dealerFireEmployee', {
    schema = { dealerId = ID, employeeId = ID, reason = REASON },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'fire_employees')
        if not employee then return { success = false, error = err } end
        return App.employee:fire(src, payload.dealerId, payload.employeeId, payload.reason)
    end,
})

RpcRouter.operation('dealerEmployeeDetail', {
    schema = { dealerId = ID, employeeId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.employee:detail(src, payload.dealerId, payload.employeeId)
    end,
})

RpcRouter.operation('dealerFinance', {
    schema = {
        dealerId = ID, type = { type = 'string', maxLength = 32 }, from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 },
        limit = { type = 'integer', min = 1, max = 200 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'view_finance')
        if not employee then return { success = false, error = err } end
        local dealer = App.db.dealer.get(payload.dealerId)
        if not dealer then return { success = false, error = 'dealer_missing' } end
        local movements = App.finance:movements(payload.dealerId, payload)
        local commissions = App.finance:commissions(payload.dealerId, { limit = 120 })
        return { success = true, data = {
            balance = App.finance:balance(dealer), movements = movements, commissions = commissions,
            totals = App.finance:commissionTotals(payload.dealerId),
        } }
    end,
})

RpcRouter.operation('dealerPayCommissions', {
    schema = { dealerId = ID, ids = { type = 'array', required = true, items = { type = 'integer', min = 1 } } },
    rateLimit = { maxRequests = 6, windowMs = 3000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'pay_commissions')
        if not employee then return { success = false, error = err } end
        if #payload.ids > 50 then return { success = false, error = 'invalid_payload' } end
        return App.finance:payCommissions(src, payload.dealerId, payload.ids)
    end,
})

RpcRouter.operation('dealerWithdrawFunds', {
    schema = { dealerId = ID, amount = MONEY, reason = REASON },
    rateLimit = { maxRequests = 4, windowMs = 3000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'withdraw_funds')
        if not employee then return { success = false, error = err } end
        return App.finance:withdraw(src, payload.dealerId, payload.amount, payload.reason)
    end,
})

RpcRouter.operation('dealerStats', {
    schema = { dealerId = ID, period = PERIOD, from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 } },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'view_stats')
        if not employee then return { success = false, error = err } end
        local period = payload.period or 'today'
        return { success = true, data = {
            report = App.stats:report(payload.dealerId, period, payload.from, payload.to),
            employees = App.stats:employees(payload.dealerId, period, payload.from, payload.to),
        } }
    end,
})

RpcRouter.operation('dealerUpdateSettings', {
    schema = { dealerId = ID, settings = { type = 'table', required = true }, reason = REASON },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_settings')
        if not employee then return { success = false, error = err } end
        return App.dealer:updateSettings(src, payload.dealerId, payload.settings, payload.reason)
    end,
})

RpcRouter.operation('dealerUpdateProfile', {
    schema = {
        dealerId = ID, name = { type = 'string', required = true, minLength = 2, maxLength = 80, pattern = '^[^%c]*$' },
        description = TEXT, logo = { type = 'string', maxLength = 255 }, accent = { type = 'string', maxLength = 16 },
        attention = { type = 'table', properties = {
            x = { type = 'number', required = true, min = -100000, max = 100000 },
            y = { type = 'number', required = true, min = -100000, max = 100000 },
            z = { type = 'number', required = true, min = -10000, max = 10000 },
            heading = { type = 'number', min = -360, max = 360 },
        } },
    },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_settings')
        if not employee then return { success = false, error = err } end
        return App.dealer:updateProfile(src, payload.dealerId, payload)
    end,
})

RpcRouter.operation('dealerAddSlot', {
    schema = { dealerId = ID, code = { type = 'string', maxLength = 24 }, coords = COORDS, heading = { type = 'number', min = -360, max = 360 } },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_slots')
        if not employee then return { success = false, error = err } end
        return App.dealer:addSlot(src, payload.dealerId, payload)
    end,
})

RpcRouter.operation('dealerUpdateSlot', {
    schema = { dealerId = ID, slotId = ID, code = { type = 'string', maxLength = 24 }, coords = COORDS, heading = { type = 'number', min = -360, max = 360 } },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_slots')
        if not employee then return { success = false, error = err } end
        return App.dealer:updateSlot(src, payload.dealerId, payload.slotId, payload)
    end,
})

RpcRouter.operation('dealerRemoveSlot', {
    schema = { dealerId = ID, slotId = ID },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_slots')
        if not employee then return { success = false, error = err } end
        return App.dealer:removeSlot(src, payload.dealerId, payload.slotId)
    end,
})

RpcRouter.operation('dealerAssignSlot', {
    schema = { dealerId = ID, inventoryId = ID, slotId = { type = 'integer', min = 0 } },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        local employee, _, err = requirePermission(src, payload.dealerId, 'edit_slots')
        if not employee then return { success = false, error = err } end
        return App.dealer:assignSlot(src, payload.dealerId, payload.inventoryId, payload.slotId and payload.slotId > 0 and payload.slotId or nil)
    end,
})
