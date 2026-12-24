-- server/services/auto_sale.lua - automatic sale without staff and automatic purchase driven by the valuation.
AutoSaleService = {}
AutoSaleService.__index = AutoSaleService

function AutoSaleService.new(deps)
    return setmetatable({
        dealers = deps.dealers,
        inventory = deps.inventory,
        contracts = deps.contracts,
        transfer = deps.transfer,
        valuation = deps.valuation,
        audit = deps.audit,
        db = deps.db,
        negotiationRepo = deps.negotiationRepo,
        vehicleRepo = deps.vehicleRepo,
        inventoryRepo = deps.inventoryRepo,
        employeeRepo = deps.employeeRepo,
        contractRepo = deps.contractRepo,
    }, AutoSaleService)
end

local function now()
    return os.time()
end

local function hourOf(ts)
    local date = os.date('*t', ts)
    return date.hour or 0
end

local function startOfDay(ts)
    local date = os.date('*t', ts)
    date.hour, date.min, date.sec = 0, 0, 0
    return os.time(date)
end

---Signs and completes a purchase that needs no staff. A rejected one leaves no document behind to finish later.
function AutoSaleService:completeInstant(src, dealer, negotiationId, signatures, logAction, details)
    local negotiation = self.negotiationRepo.get(negotiationId)
    local contract, err = self.contracts:createForNegotiation(negotiation)
    if not contract then
        self.negotiationRepo.transition(negotiationId, { 'pending', 'negotiating' }, 'cancelled', { closedAt = now() })
        return { success = false, error = err or 'contract_write_failed' }
    end
    self.db.contract.update(contract.id, { signatures = signatures })
    local result = self.transfer:complete(src, contract.id)
    if not result.success then
        -- When money or ownership moved, the document and its operation wait for administration.
        if self.transfer:discard(contract.id) then self.contracts:cancel(contract.id) end
        -- The negotiation is released either way so the vehicle is not blocked.
        self.negotiationRepo.transition(negotiationId, { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }, 'cancelled', { closedAt = now() })
        return result
    end
    self.audit:log(src, logAction, { referenceType = 'contract', referenceId = contract.id, after = details(dealer, contract) })
    return result
end

---What an instant purchase of this listing charges, and from which account. The buy operation and the
---vehicle sheet both use it, so the confirmation button shows the amount that will be taken.
---@param item table inventory row
---@param settings table normalized dealership settings
---@return number price, 'bank'|'cash' method
function AutoSaleService:quoteSale(item, settings)
    local autoSale = settings.autoSale or {}
    local method = type(autoSale.paymentMethods) == 'table' and autoSale.paymentMethods[1] or 'bank'
    if method ~= 'cash' then method = 'bank' end

    local price = item.listedPrice
    local discount = Rules.clamp(tonumber(autoSale.discountPercent) or 0, 0, 100)
    local consignment = item.source == 'consignment' and item.consignment or nil
    if discount > 0 then
        local allowed = true
        if consignment then
            allowed = consignment.allowDiscount == true and discount <= (tonumber(consignment.discountMaxPercent) or 0)
        end
        if allowed then
            price = Rules.round(price * (1 - discount / 100))
            if consignment and consignment.minPrice and price < consignment.minPrice then
                price = consignment.minPrice
            end
            if price < item.minPrice then price = item.minPrice end
        end
    end
    return price, method
end

---@param src number
---@param dealerId number
---@param inventoryId number
---@return table envelope
function AutoSaleService:buy(src, dealerId, inventoryId)
    local identifier = Framework.getIdentifier(src)
    local name = Framework.getName(src) or identifier
    if not identifier then return { success = false, error = 'invalid_player' } end
    local dealer = self.db.dealer.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    local settings = DealerRules.settings(dealer.settings)
    if not settings.autoSaleEnabled then return { success = false, error = 'auto_sale_disabled' } end
    if not settings.sellEnabled then return { success = false, error = 'sales_disabled' } end
    if not DealerRules.autoSaleAvailable(settings, hourOf(now())) then return { success = false, error = 'auto_sale_closed' } end
    if settings.schedule and settings.schedule.enabled and not DealerRules.isOpenAt(settings, hourOf(now())) then
        return { success = false, error = 'dealer_closed' }
    end

    local item = self.db.inventory.get(inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    if item.status ~= 'available' and item.status ~= 'consignment' then return { success = false, error = 'inventory_unavailable' } end
    if self.negotiationRepo.getOpenForInventory(item.id) then return { success = false, error = 'vehicle_in_deal' } end
    if not DealerRules.acceptsCategory(settings, item.vehicle.category) then return { success = false, error = 'category_not_accepted' } end
    local autoSale = settings.autoSale or {}
    local allowedCategories = autoSale.categories
    if type(allowedCategories) == 'table' and #allowedCategories > 0 and item.vehicle.category then
        local found = false
        for _, category in ipairs(allowedCategories) do
            if category == item.vehicle.category then found = true end
        end
        if not found then return { success = false, error = 'category_not_accepted' } end
    end

    local maxOwned = tonumber(autoSale.maxOwned) or 0
    if maxOwned > 0 then
        local owned = #(VehicleRepository.listByOwner('player', identifier))
        if owned >= maxOwned then return { success = false, error = 'vehicle_limit' } end
    end

    local price, method = self:quoteSale(item, settings)
    if price < settings.minSalePrice or price > settings.maxSalePrice then return { success = false, error = 'invalid_amount' } end

    local negotiationId = self.negotiationRepo.create({
        type = 'dealer_sale', dealerId = dealerId, vehicleId = item.vehicleId, inventoryId = item.id,
        buyerIdentifier = identifier, buyerName = name,
        status = 'negotiating', initialPrice = price, currentPrice = price, lastActorSide = 'player',
        expiresAt = now() + 3600, approval = { required = false, approved = true, kind = 'auto' },
        meta = { paymentMethod = method, channel = 'auto' },
    })
    if not negotiationId then return { success = false, error = 'unknown' } end
    self.negotiationRepo.addOffer(negotiationId, { side = 'buyer', actorIdentifier = identifier, actorName = name, action = 'accept', amount = price, note = 'auto_sale' })
    return self:completeInstant(src, dealer, negotiationId, {
        buyer = { identifier = identifier, name = name, signedAt = now() },
        dealer = { identifier = 'dealer:' .. tostring(dealerId), name = dealer.name, signedAt = now() },
    }, 'auto_sale', function(currentDealer, contract)
        return { dealerId = currentDealer.id, inventoryId = inventoryId, price = contract.price }
    end)
end

---Automatic purchase: the dealership buys a player vehicle at the configured share of its estimate.
---@param src number
---@param vehicleId number
---@param dealerId number
---@return table envelope
function AutoSaleService:buyFromPlayer(src, vehicleId, dealerId)
    local identifier = Framework.getIdentifier(src)
    local name = Framework.getName(src) or identifier
    if not identifier then return { success = false, error = 'invalid_player' } end
    local dealer = self.db.dealer.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    local settings = DealerRules.settings(dealer.settings)
    if not settings.autoBuyEnabled then return { success = false, error = 'auto_buy_disabled' } end
    if not settings.buyEnabled then return { success = false, error = 'purchases_disabled' } end
    local vehicle = self.vehicleRepo.getById(vehicleId)
    if not vehicle then return { success = false, error = 'vehicle_missing' } end
    if vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= identifier then return { success = false, error = 'vehicle_not_owned' } end
    if self.negotiationRepo.getOpenForVehicle(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end
    if self.inventoryRepo.getActiveByVehicle(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end
    local sellable, sellErr = VehicleRules.canSell(vehicle, { ownerIdentifier = identifier })
    if not sellable then return { success = false, error = sellErr } end

    local autoBuy = settings.autoBuy or {}
    local maxPerDay = tonumber(autoBuy.maxPerDay) or 0
    if maxPerDay > 0 then
        local today = startOfDay(now())
        local contracts = self.contracts:search({ dealerId = dealerId, type = 'dealer_purchase', status = 'completed', from = today, limit = 200 })
        local count = 0
        for _, contract in ipairs(contracts) do
            if contract.sellerIdentifier == identifier then count = count + 1 end
        end
        if count >= maxPerDay then return { success = false, error = 'auto_buy_limit' } end
    end

    local offer = self.valuation:autoBuyOffer(vehicle, dealer)
    if offer.offer <= 0 then return { success = false, error = 'valuation_unavailable' } end
    if offer.offer > (autoBuy.maxPrice or 0) then return { success = false, error = 'above_max_price' } end
    local check = DealerRules.checkPurchase(settings, vehicle, offer.offer, {
        inventoryCount = self.inventoryRepo.countOpen(dealerId),
        balance = Billing.getBalance(dealer),
    })
    if not check.ok then return { success = false, error = check.error } end

    if not VehicleRepository.lockForDeal(vehicle.id) then return { success = false, error = 'vehicle_in_deal' } end
    local negotiationId = self.negotiationRepo.create({
        type = 'dealer_purchase', dealerId = dealerId, vehicleId = vehicle.id,
        sellerIdentifier = identifier, sellerName = name,
        status = 'negotiating', initialPrice = offer.offer, currentPrice = offer.offer, lastActorSide = 'player',
        expiresAt = now() + 3600, approval = { required = false, approved = true, kind = 'auto' },
        meta = { paymentMethod = 'society', channel = 'auto' },
    })
    if not negotiationId then
        VehicleRepository.unlockFromDeal(vehicle.id)
        return { success = false, error = 'unknown' }
    end
    self.negotiationRepo.addOffer(negotiationId, { side = 'seller', actorIdentifier = identifier, actorName = name, action = 'accept', amount = offer.offer, note = 'auto_buy' })
    local result = self:completeInstant(src, dealer, negotiationId, {
        seller = { identifier = identifier, name = name, signedAt = now() },
        dealer = { identifier = 'dealer:' .. tostring(dealerId), name = dealer.name, signedAt = now() },
    }, 'auto_buy', function(currentDealer, contract)
        return { dealerId = currentDealer.id, vehicleId = vehicleId, price = contract.price }
    end)
    if not result.success then VehicleRepository.unlockFromDeal(vehicle.id) end
    return result
end

---Public catalog of a dealership with automatic sale and purchase availability for the player tablet.
---@param src number
---@param dealerId number
---@param filters table|nil
---@param inventoryService table
---@return table envelope
function AutoSaleService:catalog(src, dealerId, filters, inventoryService)
    local result = inventoryService:publicCatalog(dealerId, filters)
    if not result.success then return result end
    local dealer = self.db.dealer.get(dealerId)
    local settings = dealer and DealerRules.settings(dealer.settings) or DealerRules.settings(nil)
    result.data.autoSale = {
        enabled = settings.autoSaleEnabled == true and DealerRules.autoSaleAvailable(settings, hourOf(now())),
        discountPercent = tonumber((settings.autoSale or {}).discountPercent) or 0,
        maxOwned = tonumber((settings.autoSale or {}).maxOwned) or 0,
    }
    result.data.autoBuy = {
        enabled = settings.autoBuyEnabled == true,
        maxPrice = tonumber((settings.autoBuy or {}).maxPrice) or 0,
    }
    return result
end

---Notifies the staff of a dealership that a player is waiting at the attention point.
---@param src number
---@param dealerId number
---@return table envelope
function AutoSaleService:requestAttention(src, dealerId)
    local identifier = Framework.getIdentifier(src)
    if not identifier then return { success = false, error = 'invalid_player' } end
    local dealer = self.db.dealer.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
    if dealer.attention then
        local inRange = SafeEvent.ValidateDistance(src, dealer.attention, Config.Transfer.dealerDistance + 4.0)
        if not inRange then return { success = false, error = 'too_far' } end
    end
    local name = Framework.getName(src) or identifier
    local notified = 0
    for _, employee in ipairs(self.employeeRepo.listByDealer(dealerId)) do
        if employee.status == 'active' then
            local employeeSrc = Framework.getSourceFromIdentifier(employee.identifier)
            if employeeSrc then
                Notify.send(employeeSrc, 'notify.attention_request', { player = name, dealer = dealer.name }, 'inform')
                notified = notified + 1
            end
        end
    end
    local settings = DealerRules.settings(dealer.settings)
    return { success = true, data = {
        notified = notified,
        noStaff = notified == 0,
        autoSale = settings.autoSaleEnabled == true and DealerRules.autoSaleAvailable(settings, hourOf(now())),
    } }
end
