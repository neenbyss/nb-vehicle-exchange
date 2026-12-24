-- server/services/negotiation.lua - offers, counter-offers, acceptance, approvals and expiry for every trade type.
NegotiationService = {}
NegotiationService.__index = NegotiationService

function NegotiationService.new(deps)
    return setmetatable({
        negotiations = deps.negotiations,
        vehicles = deps.vehicles,
        inventory = deps.inventory,
        dealers = deps.dealers,
        employees = deps.employees,
        contracts = deps.contracts,
        catalog = deps.catalog,
        audit = deps.audit,
    }, NegotiationService)
end

local function now()
    return os.time()
end

local function expirySeconds()
    return (Config.Business.negotiation.expiryMinutes or 1440) * 60
end

local function openStatuses()
    return { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }
end

function NegotiationService:actor(src)
    return { identifier = Framework.getIdentifier(src), name = Framework.getName(src) or Framework.getIdentifier(src) }
end

---@param dealerId number
---@param key string
---@param params table|nil
---@param kind string|nil
---@param exceptIdentifier string|nil
function NegotiationService:notifyDealer(dealerId, key, params, kind, exceptIdentifier)
    for _, employee in ipairs(self.employees:listByDealer(dealerId)) do
        if employee.status == 'active' and employee.identifier ~= exceptIdentifier then
            local src = Framework.getSourceFromIdentifier(employee.identifier)
            if src then Notify.send(src, key, params, kind) end
        end
    end
end

---@param negotiation table
---@param side string
---@return string|nil identifier
function NegotiationService:identifierOf(negotiation, side)
    if side == 'seller' then return negotiation.sellerIdentifier end
    if side == 'buyer' then return negotiation.buyerIdentifier end
    if side == 'dealer' then return negotiation.employeeIdentifier end
    return nil
end

---@param negotiation table
---@param src number
---@return string|nil side, table|nil employee, string|nil error
function NegotiationService:sideFor(negotiation, src)
    local identifier = Framework.getIdentifier(src)
    if not identifier then return nil, nil, 'invalid_player' end
    if negotiation.type == 'player_sale' then
        if identifier == negotiation.sellerIdentifier then return 'seller', nil, nil end
        if identifier == negotiation.buyerIdentifier then return 'buyer', nil, nil end
        return nil, nil, 'forbidden'
    elseif negotiation.type == 'dealer_purchase' then
        if identifier == negotiation.sellerIdentifier then return 'seller', nil, nil end
        local employee = self.employees:find(negotiation.dealerId, identifier)
        if employee then
            if employee.status ~= 'active' then return nil, employee, 'employee_suspended' end
            if not Rules.dealerCan(employee.role, 'buy_vehicles', employee.permissions) then return nil, employee, 'forbidden' end
            return 'dealer', employee, nil
        end
        return nil, nil, 'forbidden'
    elseif negotiation.type == 'dealer_sale' then
        if identifier == negotiation.buyerIdentifier then return 'buyer', nil, nil end
        local employee = self.employees:find(negotiation.dealerId, identifier)
        if employee then
            if employee.status ~= 'active' then return nil, employee, 'employee_suspended' end
            if not Rules.dealerCan(employee.role, 'sell_vehicles', employee.permissions) then return nil, employee, 'forbidden' end
            return 'dealer', employee, nil
        end
        return nil, nil, 'forbidden'
    elseif negotiation.type == 'consignment' or negotiation.type == 'consignment_cancel' then
        if identifier == negotiation.sellerIdentifier then return 'seller', nil, nil end
        local employee = self.employees:find(negotiation.dealerId, identifier)
        if employee then
            if employee.status ~= 'active' then return nil, employee, 'employee_suspended' end
            if not Rules.dealerCan(employee.role, 'manage_consignment', employee.permissions) then return nil, employee, 'forbidden' end
            return 'dealer', employee, nil
        end
        return nil, nil, 'forbidden'
    end
    return nil, nil, 'forbidden'
end

---@param negotiation table
---@return table settings
function NegotiationService:settingsOf(negotiation)
    local dealer = negotiation.dealerId and self.dealers.get(negotiation.dealerId) or nil
    if not dealer then return DealerRules.settings(nil) end
    return DealerRules.settings(dealer.settings)
end

---Checks the limits of a price proposed or accepted by the dealership side.
---@param negotiation table
---@param price number
---@param employee table|nil
---@return boolean ok, string|nil error, boolean requiresApproval
function NegotiationService:checkDealerPrice(negotiation, price, employee)
    local dealer = negotiation.dealerId and self.dealers.get(negotiation.dealerId) or nil
    if not dealer then return false, 'dealer_missing', false end
    local settings = DealerRules.settings(dealer.settings)
    local canApprove = employee and Rules.dealerCan(employee.role, 'approve_purchases', employee.permissions)
    if negotiation.type == 'dealer_purchase' then
        local vehicle = self.vehicles.getById(negotiation.vehicleId)
        local employeeId = employee and employee.id or negotiation.employeeId
        local todayStart = now() - (now() % 86400)
        local spent = employeeId and self.inventory.employeeSpendSince(dealer.id, todayStart, employeeId) or 0
        local check = DealerRules.checkPurchase(settings, vehicle, price, {
            employeeRole = employee and employee.role or nil,
            employeeSpentToday = spent,
            inventoryCount = self.inventory.countOpen(dealer.id),
            balance = Billing.getBalance(dealer),
        })
        if not check.ok then return false, check.error, false end
        local approval = check.requiresApproval
        if approval and canApprove then approval = false end
        return true, nil, approval
    elseif negotiation.type == 'dealer_sale' then
        local item = negotiation.inventoryId and self.inventory.get(negotiation.inventoryId) or nil
        if not item then return false, 'inventory_missing', false end
        local check = DealerRules.checkSale(settings, item, price, {
            canDiscount = employee ~= nil and Rules.dealerCan(employee.role, 'apply_discount', employee.permissions),
            canApprove = employee ~= nil and Rules.dealerCan(employee.role, 'approve_discounts', employee.permissions),
        })
        if not check.ok then return false, check.error, false end
        return true, nil, check.requiresApproval
    end
    return true, nil, false
end

-- Creation --------------------------------------------------------------------------------------------------------

---@param src number
---@param payload table
---@return table envelope
function NegotiationService:createPlayerSale(src, payload)
    local actor = self:actor(src)
    if not actor.identifier then return { success = false, error = 'invalid_player' } end
    local vehicle = self.vehicles.getById(payload.vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= actor.identifier then return { success = false, error = 'vehicle_not_owned' } end
    local openNegotiation = self.negotiations.getOpenForVehicle(vehicle.id)
    local listing = self.inventory.getActiveByVehicle(vehicle.id)
    local ok, err = VehicleRules.canSell(vehicle, { ownerIdentifier = actor.identifier, openNegotiation = openNegotiation ~= nil, activeListing = listing ~= nil })
    if not ok then return { success = false, error = err } end
    if not Rules.isMoney(payload.price) or payload.price <= 0 then return { success = false, error = 'invalid_amount' } end

    local buyerId, buyerName, buyerSrc
    if tonumber(payload.buyerSrc) then
        buyerSrc = tonumber(payload.buyerSrc)
        buyerId = Framework.getIdentifier(buyerSrc)
        buyerName = Framework.getName(buyerSrc)
    elseif type(payload.buyerIdentifier) == 'string' and payload.buyerIdentifier ~= '' then
        buyerId = payload.buyerIdentifier
        buyerSrc = Framework.getSourceFromIdentifier(buyerId)
        buyerName = payload.buyerName or (buyerSrc and Framework.getName(buyerSrc)) or buyerId
    end
    if not buyerId then return { success = false, error = 'buyer_required' } end
    if buyerId == actor.identifier then return { success = false, error = 'cannot_trade_self' } end
    if not buyerSrc then return { success = false, error = 'buyer_offline' } end

    local paymentMethod = payload.paymentMethod or Config.Transfer.defaultPaymentMethod
    local methodAllowed = false
    for _, method in ipairs(Config.Transfer.paymentMethods or {}) do
        if method == paymentMethod then methodAllowed = true end
    end
    if not methodAllowed then return { success = false, error = 'invalid_payment_method' } end

    local limit = Config.Business.limits.maxOpenNegotiationsPerPlayer or 30
    if self.negotiations.countOpenForPlayer(actor.identifier) >= limit then return { success = false, error = 'too_many_negotiations' } end
    if not self.vehicles.lockForDeal(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end

    local id = self.negotiations.create({
        type = 'player_sale', vehicleId = vehicle.id, sellerIdentifier = actor.identifier, sellerName = actor.name,
        buyerIdentifier = buyerId, buyerName = buyerName, status = 'pending', initialPrice = payload.price,
        currentPrice = payload.price, lastActorSide = 'seller', expiresAt = now() + expirySeconds(),
        meta = { paymentMethod = paymentMethod },
    })
    if not id then
        self.vehicles.unlockFromDeal(vehicle.id)
        return { success = false, error = 'unknown' }
    end
    self.negotiations.addOffer(id, { side = 'seller', actorIdentifier = actor.identifier, actorName = actor.name, action = 'offer', amount = payload.price, note = payload.note })
    Notify.send(buyerSrc, 'notify.new_offer', { vehicle = vehicle.modelLabel or vehicle.model, price = payload.price, player = actor.name }, 'inform')
    return { success = true, data = { negotiationId = id } }
end

---@param src number
---@param payload table
---@return table envelope
function NegotiationService:createDealerPurchase(src, payload)
    local dealerId = tonumber(payload.dealerId) or 0
    local employee, identifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'buy_vehicles')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealers.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    local settings = DealerRules.settings(dealer.settings)
    if not settings.buyEnabled then return { success = false, error = 'purchases_disabled' } end

    local vehicle = self.vehicles.getById(payload.vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if vehicle.ownerType ~= 'player' then return { success = false, error = 'vehicle_not_owned' } end
    local sellerSrc = Framework.getSourceFromIdentifier(vehicle.ownerRef)
    if not sellerSrc then return { success = false, error = 'party_offline' } end
    local openNegotiation = self.negotiations.getOpenForVehicle(vehicle.id)
    local listing = self.inventory.getActiveByVehicle(vehicle.id)
    local sellable, sellErr = VehicleRules.canSell(vehicle, { ownerIdentifier = vehicle.ownerRef, openNegotiation = openNegotiation ~= nil, activeListing = listing ~= nil })
    if not sellable then return { success = false, error = sellErr } end
    if not Rules.isMoney(payload.price) or payload.price <= 0 then return { success = false, error = 'invalid_amount' } end

    local todayStart = now() - (now() % 86400)
    local check = DealerRules.checkPurchase(settings, vehicle, payload.price, {
        employeeRole = employee.role,
        employeeSpentToday = self.inventory.employeeSpendSince(dealerId, todayStart, employee.id),
        inventoryCount = self.inventory.countOpen(dealerId),
        balance = Billing.getBalance(dealer),
    })
    if not check.ok then return { success = false, error = check.error } end
    local canApprove = Rules.dealerCan(employee.role, 'approve_purchases', employee.permissions)
    local approval = { required = check.requiresApproval, approved = (not check.requiresApproval) or canApprove, kind = 'purchase', approvedBy = canApprove and employee.name or nil }

    if not self.vehicles.lockForDeal(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end
    local id = self.negotiations.create({
        type = 'dealer_purchase', dealerId = dealerId, vehicleId = vehicle.id,
        sellerIdentifier = vehicle.ownerRef, sellerName = vehicle.ownerName,
        employeeId = employee.id, employeeIdentifier = identifier, employeeName = employee.name,
        status = 'pending', initialPrice = payload.price, currentPrice = payload.price,
        lastActorSide = 'dealer', expiresAt = now() + expirySeconds(), approval = approval,
        meta = { paymentMethod = 'society' },
    })
    if not id then
        self.vehicles.unlockFromDeal(vehicle.id)
        return { success = false, error = 'unknown' }
    end
    self.negotiations.addOffer(id, { side = 'dealer', actorIdentifier = identifier, actorName = employee.name, action = 'offer', amount = payload.price, note = payload.note })
    Notify.send(sellerSrc, 'notify.dealer_offer', { dealer = dealer.name, price = payload.price }, 'inform')
    return { success = true, data = { negotiationId = id, requiresApproval = approval.required and not approval.approved } }
end

---@param src number
---@param payload table
---@return table envelope
function NegotiationService:createDealerSale(src, payload)
    local dealerId = tonumber(payload.dealerId) or 0
    local employee, identifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'sell_vehicles')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealers.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    local settings = DealerRules.settings(dealer.settings)
    if not settings.sellEnabled then return { success = false, error = 'sales_disabled' } end

    local item = self.inventory.get(payload.inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    if item.status ~= 'available' and item.status ~= 'consignment' then return { success = false, error = 'inventory_unavailable' } end
    if self.negotiations.getOpenForInventory(item.id) then return { success = false, error = 'vehicle_in_deal' } end
    if not Rules.isMoney(payload.price) or payload.price <= 0 then return { success = false, error = 'invalid_amount' } end

    local buyerId, buyerName, buyerSrc
    if tonumber(payload.buyerSrc) then
        buyerSrc = tonumber(payload.buyerSrc)
        buyerId = Framework.getIdentifier(buyerSrc)
        buyerName = Framework.getName(buyerSrc)
    elseif type(payload.buyerIdentifier) == 'string' and payload.buyerIdentifier ~= '' then
        buyerId = payload.buyerIdentifier
        buyerSrc = Framework.getSourceFromIdentifier(buyerId)
        buyerName = payload.buyerName or (buyerSrc and Framework.getName(buyerSrc)) or buyerId
    end
    if not buyerId then return { success = false, error = 'buyer_required' } end
    if buyerId == identifier or (item.consignment and buyerId == item.consignment.ownerIdentifier) then
        return { success = false, error = 'cannot_trade_self' }
    end
    if not buyerSrc then return { success = false, error = 'buyer_offline' } end

    local canDiscount = Rules.dealerCan(employee.role, 'apply_discount', employee.permissions)
    local canApprove = Rules.dealerCan(employee.role, 'approve_discounts', employee.permissions)
    local check = DealerRules.checkSale(settings, item, payload.price, { canDiscount = canDiscount, canApprove = canApprove })
    if not check.ok then return { success = false, error = check.error } end
    local approval = {
        required = check.requiresApproval, approved = (not check.requiresApproval) or canApprove,
        kind = 'sale', discountPercent = check.discountPercent, approvedBy = canApprove and employee.name or nil,
    }

    if not self.inventory.transition(item.id, { 'available', 'consignment' }, 'negotiating') then
        return { success = false, error = 'vehicle_in_deal' }
    end
    local paymentMethod = payload.paymentMethod == 'cash' and 'cash' or 'bank'
    local id = self.negotiations.create({
        type = 'dealer_sale', dealerId = dealerId, vehicleId = item.vehicleId, inventoryId = item.id,
        buyerIdentifier = buyerId, buyerName = buyerName,
        employeeId = employee.id, employeeIdentifier = identifier, employeeName = employee.name,
        status = 'pending', initialPrice = payload.price, currentPrice = payload.price,
        lastActorSide = 'dealer', expiresAt = now() + expirySeconds(), approval = approval,
        meta = { paymentMethod = paymentMethod },
    })
    if not id then
        self.inventory.transition(item.id, { 'negotiating' }, item.source == 'consignment' and 'consignment' or 'available')
        return { success = false, error = 'unknown' }
    end
    self.negotiations.addOffer(id, { side = 'dealer', actorIdentifier = identifier, actorName = employee.name, action = 'offer', amount = payload.price, note = payload.note })
    Notify.send(buyerSrc, 'notify.dealer_offer', { dealer = dealer.name, price = payload.price }, 'inform')
    return { success = true, data = { negotiationId = id, requiresApproval = approval.required and not approval.approved } }
end

---Registers a consignment agreement. Creates the agreement document for both parties to confirm.
---@param src number
---@param payload table
---@return table envelope
function NegotiationService:createConsignment(src, payload)
    local dealerId = tonumber(payload.dealerId) or 0
    local actor = self:actor(src)
    local employee, employeeIdentifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(employee, 'manage_consignment')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealers.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    local settings = DealerRules.settings(dealer.settings)
    if not settings.consignmentEnabled then return { success = false, error = 'consignment_disabled' } end

    local vehicle = self.vehicles.getById(payload.vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if vehicle.ownerType ~= 'player' then return { success = false, error = 'vehicle_not_owned' } end
    local ownerSrc = Framework.getSourceFromIdentifier(vehicle.ownerRef)
    if not ownerSrc then return { success = false, error = 'party_offline' } end
    local openNegotiation = self.negotiations.getOpenForVehicle(vehicle.id)
    local listing = self.inventory.getActiveByVehicle(vehicle.id)
    local sellable, sellErr = VehicleRules.canSell(vehicle, { ownerIdentifier = vehicle.ownerRef, openNegotiation = openNegotiation ~= nil, activeListing = listing ~= nil })
    if not sellable then return { success = false, error = sellErr } end

    local listedPrice, minPrice = tonumber(payload.listedPrice), tonumber(payload.minPrice)
    if not Rules.isMoney(listedPrice) or listedPrice <= 0 then return { success = false, error = 'invalid_amount' } end
    if not Rules.isMoney(minPrice) or minPrice <= 0 then return { success = false, error = 'invalid_amount' } end
    if minPrice > listedPrice then return { success = false, error = 'min_above_listed' } end
    if listedPrice < settings.minSalePrice then return { success = false, error = 'below_min_price' } end
    if listedPrice > settings.maxSalePrice then return { success = false, error = 'above_max_price' } end
    local commissionPercent = tonumber(payload.commissionPercent) or 10
    if commissionPercent < 0 or commissionPercent > 100 then return { success = false, error = 'invalid_commission' } end
    local durationDays = math.floor(tonumber(payload.durationDays) or 30)
    if durationDays < 1 or durationDays > 365 then return { success = false, error = 'invalid_duration' } end
    local allowDiscount = payload.allowDiscount == true
    local discountMaxPercent = Rules.clamp(tonumber(payload.discountMaxPercent) or 0, 0, 100)
    if discountMaxPercent > 0 and not allowDiscount then return { success = false, error = 'invalid_payload' } end

    if not self.vehicles.lockForDeal(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end
    local expiresAt = now() + durationDays * 86400
    local conditions = {
        listedPrice = listedPrice, minPrice = minPrice, commissionPercent = commissionPercent,
        durationDays = durationDays, expiresAt = expiresAt, allowDiscount = allowDiscount,
        discountMaxPercent = discountMaxPercent,
        withdrawalConditions = type(payload.withdrawalConditions) == 'string' and payload.withdrawalConditions:sub(1, 240) or '',
        notes = type(payload.notes) == 'string' and payload.notes:sub(1, 300) or nil,
    }
    local id = self.negotiations.create({
        type = 'consignment', dealerId = dealerId, vehicleId = vehicle.id,
        sellerIdentifier = vehicle.ownerRef, sellerName = vehicle.ownerName,
        employeeId = employee.id, employeeIdentifier = employeeIdentifier, employeeName = employee.name,
        status = 'negotiating', initialPrice = listedPrice, currentPrice = listedPrice, lastActorSide = 'dealer',
        expiresAt = expiresAt, meta = { conditions = conditions, paymentMethod = 'none' },
        approval = { required = false, approved = true, kind = 'consignment' },
    })
    if not id then
        self.vehicles.unlockFromDeal(vehicle.id)
        return { success = false, error = 'unknown' }
    end
    self.negotiations.addOffer(id, { side = 'dealer', actorIdentifier = employeeIdentifier, actorName = employee.name, action = 'offer', amount = listedPrice, note = 'consignment' })
    local negotiation = self.negotiations.get(id)
    local contract, contractErr = self.contracts:createForNegotiation(negotiation)
    if not contract then
        self.negotiations.transition(id, { 'negotiating' }, 'cancelled', { closedAt = now() })
        self.vehicles.unlockFromDeal(vehicle.id)
        return { success = false, error = contractErr or 'contract_write_failed' }
    end
    Notify.send(ownerSrc, 'notify.consignment_pending', { dealer = dealer.name, price = listedPrice }, 'inform')
    return { success = true, data = { negotiationId = id, contractId = contract.id } }
end

---Requests the withdrawal of a consigned vehicle. The owner signs; the manager confirms. A manager may
---end it directly, which signs the dealership side and leaves the cancellation ready.
---@param src number
---@param payload table { inventoryId, reason?, endByDealer? }
---@return table envelope
function NegotiationService:requestConsignmentEnd(src, payload)
    local item = self.inventory.get(payload.inventoryId)
    if not item or item.source ~= 'consignment' then return { success = false, error = 'inventory_missing' } end
    if item.status == 'sold' or item.status == 'withdrawn' then return { success = false, error = 'inventory_closed' } end
    local dealer = self.dealers.get(item.dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local actor = self:actor(src)
    local employee, employeeIdentifier = self.employees:fromSource(src, item.dealerId)
    local isOwner = item.consignment and item.consignment.ownerIdentifier == actor.identifier
    local isManager = employee ~= nil and Rules.dealerCan(employee.role, 'manage_consignment', employee.permissions)
    if not isOwner and not isManager then return { success = false, error = 'forbidden' } end
    local side = isOwner and 'seller' or 'dealer'
    -- The owner waits for a live offer or an earlier request; the dealership ending it cancels them.
    if side == 'seller' and self.negotiations.getOpenForInventory(item.id) then
        return { success = false, error = 'vehicle_in_deal' }
    end
    local conditions = { reason = type(payload.reason) == 'string' and payload.reason:sub(1, 240) or nil, inventoryId = item.id, endedBy = side }
    local id = self.negotiations.create({
        type = 'consignment_cancel', dealerId = item.dealerId, vehicleId = item.vehicleId, inventoryId = item.id,
        sellerIdentifier = item.consignment.ownerIdentifier, sellerName = item.consignment.ownerName,
        employeeId = employee and employee.id or nil, employeeIdentifier = employeeIdentifier, employeeName = employee and employee.name or nil,
        status = 'negotiating', initialPrice = 0, currentPrice = 0, lastActorSide = side,
        expiresAt = now() + expirySeconds(), meta = { conditions = conditions, paymentMethod = 'none' },
        approval = { required = false, approved = true, kind = 'consignment_cancel' },
    })
    if not id then return { success = false, error = 'unknown' } end
    local negotiation = self.negotiations.get(id)
    local contract, contractErr = self.contracts:createForNegotiation(negotiation)
    if not contract then
        self.negotiations.transition(id, { 'negotiating' }, 'cancelled', { closedAt = now() })
        return { success = false, error = contractErr or 'contract_write_failed' }
    end
    -- The side that requested the cancellation confirms its part right away.
    local role = side == 'seller' and 'owner' or 'dealer'
    local signatures = ContractRules.withSignature(contract.signatures, role, { identifier = actor.identifier, name = actor.name, signedAt = now() })
    self.contracts:recordSignatures(contract.id, signatures)
    if side == 'dealer' then
        -- A manager can end a consignment directly; the contract completes with the dealership confirmation.
        local result = self.contracts:completeNow(src, contract.id)
        if not result.success then return { success = false, error = result.error } end
        return { success = true, data = { negotiationId = id, contractId = contract.id, completed = true } }
    end
    local other = isOwner and 'dealer' or 'seller'
    if other == 'dealer' then
        self:notifyDealer(item.dealerId, 'notify.consignment_end_requested', { plate = item.vehicle.plate }, 'inform', actor.identifier)
    else
        local ownerSrc = item.consignment.ownerIdentifier and Framework.getSourceFromIdentifier(item.consignment.ownerIdentifier)
        if ownerSrc then Notify.send(ownerSrc, 'notify.consignment_end_requested', { plate = item.vehicle.plate }, 'inform') end
    end
    return { success = true, data = { negotiationId = id, contractId = contract.id } }
end

-- Actions ---------------------------------------------------------------------------------------------------------

---@param negotiation table
function NegotiationService:release(negotiation)
    if negotiation.type == 'player_sale' or negotiation.type == 'dealer_purchase' or negotiation.type == 'consignment' then
        self.vehicles.unlockFromDeal(negotiation.vehicleId)
    elseif negotiation.type == 'dealer_sale' and negotiation.inventoryId then
        local item = self.inventory.get(negotiation.inventoryId)
        if item and item.status == 'negotiating' then
            self.inventory.transition(item.id, { 'negotiating' }, item.source == 'consignment' and 'consignment' or 'available')
        end
    end
end

---@param negotiation table
---@param status string
---@param actor table
---@param actorSide string
function NegotiationService:close(negotiation, status, actor, actorSide)
    local ok = self.negotiations.transition(negotiation.id, { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }, status, {
        lastActorSide = actorSide, closedAt = now(),
    })
    if not ok then return false end
    if negotiation.contractId then
        if status == 'cancelled' then self.contracts:cancel(negotiation.contractId) else self.contracts:cancel(negotiation.contractId) end
    end
    self:release(negotiation)
    return true
end

---@param negotiation table
---@param side string
---@return string|nil key
local function counterpartKey(negotiation, side)
    if negotiation.type == 'player_sale' then
        return side == 'seller' and 'buyer' or 'seller'
    elseif negotiation.type == 'dealer_purchase' then
        return side == 'seller' and 'dealer' or 'seller'
    elseif negotiation.type == 'dealer_sale' then
        return side == 'buyer' and 'dealer' or 'buyer'
    end
    return nil
end

---@param negotiation table
---@param side string
---@param key string
---@param params table|nil
---@param kind string|nil
---@param exceptIdentifier string|nil
function NegotiationService:notifySide(negotiation, side, key, params, kind, exceptIdentifier)
    if side == 'dealer' then
        self:notifyDealer(negotiation.dealerId, key, params, kind, exceptIdentifier)
        return
    end
    local identifier = self:identifierOf(negotiation, side)
    if not identifier then return end
    local src = Framework.getSourceFromIdentifier(identifier)
    if src then Notify.send(src, key, params, kind) end
end

---@param negotiation table
---@return table
function NegotiationService:brief(negotiation)
    return {
        vehicle = negotiation.vehicleId, plate = nil, price = negotiation.currentPrice,
        negotiationId = negotiation.id, type = negotiation.type,
    }
end

---Counter-offer from either side.
---@param src number
---@param negotiationId number
---@param amount number
---@param note string|nil
---@return table envelope
function NegotiationService:counter(src, negotiationId, amount, note)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    local side, employee, sideErr = self:sideFor(negotiation, src)
    if not side then return { success = false, error = sideErr or 'forbidden' } end
    local transition = NegotiationRules.counter(negotiation, side, amount)
    if not transition.ok then return { success = false, error = transition.error } end
    local actor = self:actor(src)
    local approval = negotiation.approval
    if side == 'dealer' then
        local ok, err, requiresApproval = self:checkDealerPrice(negotiation, amount, employee)
        if not ok then return { success = false, error = err } end
        local canApprove = employee ~= nil and Rules.dealerCan(employee.role, negotiation.type == 'dealer_purchase' and 'approve_purchases' or 'approve_discounts', employee.permissions)
        approval = {
            required = requiresApproval and not canApprove, approved = (not requiresApproval) or canApprove,
            kind = negotiation.type == 'dealer_purchase' and 'purchase' or 'sale', approvedBy = canApprove and employee and employee.name or nil,
        }
        if employee then
            self.negotiations.update(negotiation.id, { employeeId = employee.id, employeeIdentifier = employee.identifier, employeeName = employee.name })
        end
    else
        approval = { required = false, approved = true, kind = 'player' }
    end

    if negotiation.status == 'price_agreed' or negotiation.status == 'pending_signature' then
        if negotiation.contractId then self.contracts:supersede(negotiation.contractId) end
    end
    local updated = self.negotiations.transition(negotiation.id, openStatuses(), 'negotiating', {
        currentPrice = math.floor(amount), lastActorSide = side, contractId = 0, expiresAt = now() + expirySeconds(),
    })
    if not updated then return { success = false, error = 'negotiation_closed' } end
    self.negotiations.update(negotiation.id, { approval = approval, contractId = nil })
    self.negotiations.addOffer(negotiation.id, { side = side, actorIdentifier = actor.identifier, actorName = actor.name, action = 'counter', amount = math.floor(amount), note = note })
    local other = counterpartKey(negotiation, side)
    if other then
        self:notifySide(negotiation, other, 'notify.counter_offer', { price = amount }, 'inform', actor.identifier)
    end
    return { success = true, data = { negotiation = self:decorate(self.negotiations.get(negotiation.id), actor.identifier) } }
end

---Creates the contract once the price is agreed and no approval is pending.
---@param negotiation table
---@param actor table
---@param side string
---@return table|nil contract, string|nil error
function NegotiationService:finalizeAgreement(negotiation, actor, side)
    local approval = negotiation.approval or {}
    if approval.required and not approval.approved then
        return nil, 'needs_approval'
    end
    local updated = self.negotiations.transition(negotiation.id, { 'pending', 'negotiating', 'price_agreed' }, 'price_agreed', {
        currentPrice = negotiation.currentPrice, lastActorSide = side, expiresAt = now() + expirySeconds(),
    })
    if not updated then
        local current = self.negotiations.get(negotiation.id)
        if not current or current.status ~= 'price_agreed' then return nil, 'negotiation_closed' end
    end
    local fresh = self.negotiations.get(negotiation.id)
    if fresh.contractId then
        local existing = self.contracts:get(fresh.contractId)
        if existing and existing.status == 'pending_signature' then return existing, nil end
    end
    local contract, err = self.contracts:createForNegotiation(fresh)
    if not contract then return nil, err or 'contract_write_failed' end
    return contract, nil
end

---Accepts the current offer of the counterpart.
---@param src number
---@param negotiationId number
---@return table envelope
function NegotiationService:accept(src, negotiationId)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    local side, employee, sideErr = self:sideFor(negotiation, src)
    if not side then return { success = false, error = sideErr or 'forbidden' } end
    local transition = NegotiationRules.accept(negotiation, side)
    if not transition.ok then return { success = false, error = transition.error } end
    local actor = self:actor(src)
    local price = transition.currentPrice

    local approval = { required = false, approved = true, kind = 'player' }
    if side == 'dealer' then
        local ok, err, requiresApproval = self:checkDealerPrice(negotiation, price, employee)
        if not ok then return { success = false, error = err } end
        local permission = negotiation.type == 'dealer_purchase' and 'approve_purchases' or 'approve_discounts'
        local canApprove = employee ~= nil and Rules.dealerCan(employee.role, permission, employee.permissions)
        approval = {
            required = requiresApproval and not canApprove,
            approved = (not requiresApproval) or canApprove,
            kind = negotiation.type == 'dealer_purchase' and 'purchase' or 'sale',
            approvedBy = canApprove and employee and employee.name or nil,
        }
        if employee then
            self.negotiations.update(negotiation.id, { employeeId = employee.id, employeeIdentifier = employee.identifier, employeeName = employee.name })
        end
    elseif negotiation.type == 'dealer_sale' or negotiation.type == 'dealer_purchase' then
        -- The player accepts the dealership offer: limits are evaluated with the permissions of the assigned employee.
        local assigned = negotiation.employeeIdentifier and self.employees:find(negotiation.dealerId, negotiation.employeeIdentifier) or nil
        local ok, err, requiresApproval = self:checkDealerPrice(negotiation, price, assigned)
        if not ok then return { success = false, error = err } end
        local permission = negotiation.type == 'dealer_purchase' and 'approve_purchases' or 'approve_discounts'
        local kind = negotiation.type == 'dealer_purchase' and 'purchase' or 'sale'
        local canApprove = assigned ~= nil and Rules.dealerCan(assigned.role, permission, assigned.permissions)
        local previous = negotiation.approval or {}
        if requiresApproval and not canApprove and previous.approved and previous.kind == kind and tonumber(previous.approvedPrice) == price then
            -- A manager already approved this exact price while the offer was being negotiated.
            approval = previous
        else
            approval = {
                required = requiresApproval and not canApprove,
                approved = (not requiresApproval) or canApprove,
                kind = kind,
                approvedBy = canApprove and assigned and assigned.name or nil,
            }
        end
    end

    self.negotiations.update(negotiation.id, { approval = approval })
    self.negotiations.addOffer(negotiation.id, { side = side, actorIdentifier = actor.identifier, actorName = actor.name, action = 'accept', amount = price })

    if approval.required and not approval.approved then
        local updated = self.negotiations.transition(negotiation.id, { 'pending', 'negotiating' }, 'price_agreed', {
            currentPrice = price, lastActorSide = side,
        })
        if not updated then return { success = false, error = 'negotiation_closed' } end
        self:notifyDealer(negotiation.dealerId, 'notify.approval_needed', { price = price }, 'warning')
        return { success = true, data = { status = 'price_agreed', needsApproval = true, negotiation = self:decorate(self.negotiations.get(negotiation.id), actor.identifier) } }
    end

    local fresh = self.negotiations.get(negotiation.id)
    local contract, err = self:finalizeAgreement(fresh, actor, side)
    if not contract then return { success = false, error = err or 'contract_write_failed' } end
    local other = counterpartKey(negotiation, side)
    if other then
        self:notifySide(negotiation, other, 'notify.contract_pending', { number = contract.number, price = price }, 'success', actor.identifier)
    end
    return {
        success = true,
        data = {
            status = 'pending_signature', contractId = contract.id, number = contract.number,
            negotiation = self:decorate(self.negotiations.get(negotiation.id), actor.identifier),
        },
    }
end

---Manager approval for a price that exceeded the employee limits.
---@param src number
---@param negotiationId number
---@return table envelope
function NegotiationService:approve(src, negotiationId)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    if negotiation.type ~= 'dealer_purchase' and negotiation.type ~= 'dealer_sale' then
        return { success = false, error = 'not_required' }
    end
    local employee, identifier = self.employees:fromSource(src, negotiation.dealerId)
    local permission = negotiation.type == 'dealer_purchase' and 'approve_purchases' or 'approve_discounts'
    local ok, err = self.employees:require(employee, permission)
    if not ok then return { success = false, error = err } end
    local approval = negotiation.approval or {}
    if not approval.required or approval.approved then return { success = false, error = 'not_required' } end
    local checkOk, checkErr, requiresApproval = self:checkDealerPrice(negotiation, negotiation.currentPrice, employee)
    if not checkOk then return { success = false, error = checkErr } end
    if requiresApproval then
        local canApprove = Rules.dealerCan(employee.role, permission, employee.permissions)
        if not canApprove then return { success = false, error = 'forbidden' } end
    end
    approval.approved = true
    approval.approvedBy = employee.name
    approval.approvedAt = now()
    approval.approvedPrice = negotiation.currentPrice
    local update = { approval = approval }
    if not negotiation.employeeIdentifier then
        -- The approving manager only becomes the responsible employee when nobody was assigned before.
        update.employeeId = employee.id
        update.employeeIdentifier = identifier
        update.employeeName = employee.name
    end
    self.negotiations.update(negotiation.id, update)
    local fresh = self.negotiations.get(negotiation.id)
    if fresh.status == 'price_agreed' then
        local actor = self:actor(src)
        local contract, contractErr = self:finalizeAgreement(fresh, actor, 'dealer')
        if not contract then return { success = false, error = contractErr or 'contract_write_failed' } end
        local other = counterpartKey(negotiation, 'dealer')
        if other then self:notifySide(negotiation, other, 'notify.contract_pending', { number = contract.number, price = fresh.currentPrice }, 'success') end
        return { success = true, data = { contractId = contract.id, number = contract.number } }
    end
    self.negotiations.addOffer(negotiation.id, { side = 'dealer', actorIdentifier = identifier, actorName = employee.name, action = 'approve', amount = negotiation.currentPrice })
    return { success = true, data = { approved = true, negotiation = self:decorate(self.negotiations.get(negotiation.id), identifier) } }
end

---Rejects the negotiation.
---@param src number
---@param negotiationId number
---@return table envelope
function NegotiationService:reject(src, negotiationId)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    local side, _, sideErr = self:sideFor(negotiation, src)
    if not side then return { success = false, error = sideErr or 'forbidden' } end
    local transition = NegotiationRules.reject(negotiation, side)
    if not transition.ok then return { success = false, error = transition.error } end
    local actor = self:actor(src)
    if not self:close(negotiation, 'rejected', actor, side) then return { success = false, error = 'negotiation_closed' } end
    self.negotiations.addOffer(negotiation.id, { side = side, actorIdentifier = actor.identifier, actorName = actor.name, action = 'reject' })
    local other = counterpartKey(negotiation, side)
    if other then self:notifySide(negotiation, other, 'notify.negotiation_rejected', {}, 'warning', actor.identifier) end
    return { success = true, data = { negotiation = self:decorate(self.negotiations.get(negotiation.id), actor.identifier) } }
end

---Cancels the negotiation (either participant, while it is open).
---@param src number
---@param negotiationId number
---@return table envelope
function NegotiationService:cancel(src, negotiationId)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    local side, _, sideErr = self:sideFor(negotiation, src)
    if not side then return { success = false, error = sideErr or 'forbidden' } end
    local transition = NegotiationRules.cancel(negotiation, side)
    if not transition.ok then return { success = false, error = transition.error } end
    local actor = self:actor(src)
    if not self:close(negotiation, 'cancelled', actor, side) then return { success = false, error = 'negotiation_closed' } end
    self.negotiations.addOffer(negotiation.id, { side = side, actorIdentifier = actor.identifier, actorName = actor.name, action = 'cancel' })
    local other = counterpartKey(negotiation, side)
    if other then self:notifySide(negotiation, other, 'notify.negotiation_cancelled', {}, 'warning', actor.identifier) end
    return { success = true, data = { negotiation = self:decorate(self.negotiations.get(negotiation.id), actor.identifier) } }
end

---Reacts to a pending contract that expired: the negotiation closes and the vehicle is released.
---@param contract table
function NegotiationService:onContractExpired(contract)
    local negotiation = contract.negotiationId and self.negotiations.get(contract.negotiationId) or nil
    if not negotiation then return end
    if Rules.isOpenNegotiation(negotiation.status) then
        self.negotiations.transition(negotiation.id, { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }, 'expired', {
            closedAt = now(),
        })
        self:release(negotiation)
        for _, side in ipairs({ 'seller', 'buyer', 'dealer' }) do
            self:notifySide(negotiation, side, 'notify.negotiation_expired', {}, 'warning')
        end
    end
end

---Expires open negotiations and pending contracts whose time ran out.
---@return number expired
function NegotiationService:expire()
    local nowTs = now()
    local count = 0
    for _, negotiation in ipairs(self.negotiations.listExpired(nowTs, 100)) do
        local ok = self.negotiations.transition(negotiation.id, { 'pending', 'negotiating', 'price_agreed' }, 'expired', {
            closedAt = nowTs, lastActorSide = negotiation.lastActorSide,
        })
        if ok then
            count = count + 1
            if negotiation.contractId then self.contracts:expire(negotiation.contractId) end
            self:release(negotiation)
            self.negotiations.addOffer(negotiation.id, { side = negotiation.lastActorSide or 'dealer', actorIdentifier = 'system', actorName = 'system', action = 'expire' })
            for _, side in ipairs({ 'seller', 'buyer', 'dealer' }) do
                self:notifySide(negotiation, side, 'notify.negotiation_expired', {}, 'warning')
            end
        end
    end
    count = count + self.contracts:expirePending(nowTs)
    return count
end

-- Queries ---------------------------------------------------------------------------------------------------------

---@param negotiation table
---@param viewerIdentifier string|nil
---@return table
function NegotiationService:decorate(negotiation, viewerIdentifier)
    local vehicle = self.vehicles.getById(negotiation.vehicleId)
    local dealer = negotiation.dealerId and self.dealers.get(negotiation.dealerId) or nil
    local view = {
        id = negotiation.id, type = negotiation.type, dealerId = negotiation.dealerId,
        dealerName = dealer and dealer.name or nil, vehicleId = negotiation.vehicleId,
        inventoryId = negotiation.inventoryId,
        sellerIdentifier = negotiation.sellerIdentifier, sellerName = negotiation.sellerName,
        buyerIdentifier = negotiation.buyerIdentifier, buyerName = negotiation.buyerName,
        employeeIdentifier = negotiation.employeeIdentifier, employeeName = negotiation.employeeName,
        status = negotiation.status, initialPrice = negotiation.initialPrice, currentPrice = negotiation.currentPrice,
        lastActorSide = negotiation.lastActorSide, approval = negotiation.approval, expiresAt = negotiation.expiresAt,
        contractId = negotiation.contractId, createdAt = negotiation.createdAt, updatedAt = negotiation.updatedAt,
        closedAt = negotiation.closedAt, meta = negotiation.meta,
        vehicle = vehicle and {
            id = vehicle.id, plate = vehicle.plate, model = vehicle.model,
            modelLabel = vehicle.modelLabel or self.catalog:label(vehicle.model),
            photo = self.catalog:photo(vehicle.model, vehicle.photoUrl), category = vehicle.category,
            color = vehicle.color, mileage = vehicle.mileage, engineHealth = vehicle.engineHealth,
            bodyHealth = vehicle.bodyHealth, mods = VehicleRules.upgrades(vehicle.mods),
        } or nil,
        offers = self.negotiations.offers(negotiation.id),
        effectiveStatus = Rules.effectiveNegotiationStatus(negotiation, now()),
    }
    if viewerIdentifier then
        view.mySide = self:sideForIdentifier(negotiation, viewerIdentifier)
    end
    return view
end

---@param negotiation table
---@param employee table|nil
---@return boolean whether this employee can give the pending management approval
function NegotiationService:canApprove(negotiation, employee)
    local approval = negotiation.approval
    if not employee or not approval or not approval.required or approval.approved then return false end
    local permission = negotiation.type == 'dealer_purchase' and 'approve_purchases' or 'approve_discounts'
    return Rules.dealerCan(employee.role, permission, employee.permissions)
end

---@param negotiation table
---@param identifier string
---@return string|nil side
function NegotiationService:sideForIdentifier(negotiation, identifier)
    if negotiation.type == 'player_sale' then
        if identifier == negotiation.sellerIdentifier then return 'seller' end
        if identifier == negotiation.buyerIdentifier then return 'buyer' end
    elseif negotiation.type == 'dealer_purchase' then
        if identifier == negotiation.sellerIdentifier then return 'seller' end
        local employee = negotiation.dealerId and self.employees:find(negotiation.dealerId, identifier) or nil
        if employee and employee.status == 'active' then return 'dealer' end
    elseif negotiation.type == 'dealer_sale' then
        if identifier == negotiation.buyerIdentifier then return 'buyer' end
        local employee = negotiation.dealerId and self.employees:find(negotiation.dealerId, identifier) or nil
        if employee and employee.status == 'active' then return 'dealer' end
    elseif negotiation.type == 'consignment' or negotiation.type == 'consignment_cancel' then
        if identifier == negotiation.sellerIdentifier then return 'seller' end
        local employee = negotiation.dealerId and self.employees:find(negotiation.dealerId, identifier) or nil
        if employee and employee.status == 'active' then return 'dealer' end
    end
    return nil
end

---Personal deals only: what the player handles for a dealership belongs to the business panel.
---@param identifier string
---@return table[]
function NegotiationService:listForPlayer(identifier)
    local list = {}
    for _, negotiation in ipairs(self.negotiations.listForPlayer(identifier, 80)) do
        local view = self:decorate(negotiation, identifier)
        local side = view.mySide
        local canAct = side ~= nil and NegotiationRules.canAct(negotiation, side)
        view.canAct = canAct
        view.canAccept = canAct and negotiation.currentPrice > 0
        view.canCounter = canAct
        view.canReject = canAct
        view.canCancel = side ~= nil and Rules.isOpenNegotiation(negotiation.status) and negotiation.status ~= 'pending_signature'
        view.awaitingMe = side ~= nil and negotiation.lastActorSide ~= side and Rules.isOpenNegotiation(negotiation.status) and negotiation.status ~= 'pending_signature'
        if side == 'seller' or side == 'buyer' then list[#list + 1] = view end
    end
    return list
end

---@param dealerId number
---@param statuses string[]|nil
---@param viewerIdentifier string|nil
---@return table[]
function NegotiationService:listForDealer(dealerId, statuses, viewerIdentifier)
    local list = {}
    local viewer = viewerIdentifier and self.employees:find(dealerId, viewerIdentifier) or nil
    for _, negotiation in ipairs(self.negotiations.listForDealer(dealerId, statuses, 100)) do
        local view = self:decorate(negotiation, viewerIdentifier)
        local side = view.mySide
        view.canAct = side == 'dealer' and NegotiationRules.canAct(negotiation, 'dealer')
        view.awaitingMe = side == 'dealer' and negotiation.lastActorSide ~= 'dealer' and Rules.isOpenNegotiation(negotiation.status) and negotiation.status ~= 'pending_signature'
        view.canApprove = side == 'dealer' and self:canApprove(negotiation, viewer)
        list[#list + 1] = view
    end
    return list
end

---@param src number
---@param negotiationId number
---@return table envelope
function NegotiationService:get(src, negotiationId)
    local negotiation = self.negotiations.get(negotiationId)
    if not negotiation then return { success = false, error = 'negotiation_missing' } end
    local side, employee, sideErr = self:sideFor(negotiation, src)
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not side and not isAdmin then return { success = false, error = sideErr or 'forbidden' } end
    local identifier = Framework.getIdentifier(src)
    local view = self:decorate(negotiation, identifier)
    view.canAct = side ~= nil and NegotiationRules.canAct(negotiation, side)
    view.canAccept = view.canAct and negotiation.currentPrice > 0
    view.canCounter = view.canAct
    view.canReject = view.canAct
    view.canCancel = side ~= nil and Rules.isOpenNegotiation(negotiation.status) and negotiation.status ~= 'pending_signature'
    view.canApprove = side == 'dealer' and self:canApprove(negotiation, employee)
    return { success = true, data = view }
end
