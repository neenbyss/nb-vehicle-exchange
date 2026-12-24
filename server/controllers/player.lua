-- server/controllers/player.lua - player tablet operations.
PlayerController = {}

local ID = { type = 'integer', required = true, min = 1 }
local OPT_ID = { type = 'integer', min = 1 }
local MONEY = { type = 'integer', required = true, min = 1, max = 1000000000000 }
local NOTE = { type = 'string', maxLength = 160, pattern = '^[^%c]*$' }
local PLATE = { type = 'string', required = true, maxLength = 12, pattern = '^[%w%s%-]*$' }
local METHOD = { type = 'string', enum = { 'bank', 'cash' } }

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
                    list[#list + 1] = {
                        src = other, identifier = Framework.getIdentifier(other), name = Framework.getName(other),
                        distance = math.floor(distance * 10 + 0.5) / 10,
                    }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    return list
end

local function publicConfig()
    return {
        currency = Config.Business.currency,
        paymentMethods = Config.Transfer.paymentMethods,
        defaultPaymentMethod = Config.Transfer.defaultPaymentMethod,
        playerDistance = Config.Transfer.playerDistance,
        dealerDistance = Config.Transfer.dealerDistance,
        showroomDistance = Config.Transfer.showroomDistance,
        expiryMinutes = Config.Business.negotiation.expiryMinutes,
    }
end

local function memberships(identifier)
    local list = {}
    for _, employee in ipairs(App.employee:memberships(identifier)) do
        local dealer = App.db.dealer.get(employee.dealerId)
        if dealer then
            list[#list + 1] = {
                dealerId = dealer.id, dealerName = dealer.name, status = dealer.status,
                role = employee.role, employeeStatus = employee.status,
            }
        end
    end
    return list
end

RpcRouter.operation('getExhibition', {
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function()
        return { success = true, data = {
            dealers = App.dealer:exhibitionData(),
            currency = Config.Business.currency,
            showroomDistance = Config.Transfer.showroomDistance,
        } }
    end,
})

RpcRouter.operation('playerSnapshot', {
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function(src)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end
        local name = Framework.getName(src) or identifier
        local vehicles = App.vehicle:listMine(identifier, name)
        local negotiations = App.negotiation:listForPlayer(identifier)
        local contracts = App.contract:listMine(identifier)
        local isAdmin = SafeEvent.Can(src, 'admin')
        -- Membership data is minimal: the player panel never shows permissions, logos, or owner flags.
        local memberships = memberships(identifier)
        return { success = true, data = {
            profile = { identifier = identifier, name = name },
            wallet = { bank = Framework.getMoney(src, 'bank'), cash = Framework.getMoney(src, 'cash') },
            vehicles = vehicles,
            negotiations = negotiations,
            contracts = contracts,
            dealers = App.dealer:publicList(),
            memberships = memberships,
            nearby = nearbyPlayers(src, (Config.Transfer.playerDistance or 3) + 3),
            config = publicConfig(),
            permissions = { admin = isAdmin, creator = isAdmin },
        } }
    end,
})

RpcRouter.operation('getVehicle', {
    schema = { vehicleId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end
        local detail = App.vehicle:detailForOwner(identifier, payload.vehicleId, function(dealerId)
            return SafeEvent.Can(src, 'admin') or App.employee:find(dealerId, identifier) ~= nil
        end)
        if not detail then return { success = false, error = 'vehicle_missing' } end
        local negotiation = App.db.negotiation.getOpenForVehicle(payload.vehicleId)
        detail.negotiation = negotiation and App.negotiation:decorate(negotiation, identifier) or nil
        local listing = App.db.inventory.getActiveByVehicle(payload.vehicleId)
        if listing then
            detail.listing = {
                id = listing.id, dealerId = listing.dealerId, status = listing.status, source = listing.source,
                listedPrice = listing.listedPrice, minPrice = listing.minPrice, consignment = listing.consignment,
                dealerName = (App.db.dealer.get(listing.dealerId) or {}).name,
            }
        end
        local sellable, sellErr = VehicleRules.canSell(App.db.vehicle.getById(payload.vehicleId), {
            ownerIdentifier = identifier, openNegotiation = negotiation ~= nil, activeListing = listing ~= nil,
        })
        detail.canSell = sellable
        detail.sellBlockedReason = sellErr
        return { success = true, data = detail }
    end,
})

RpcRouter.operation('getHistory', {
    schema = { vehicleId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end
        local role = 'public'
        local vehicle = App.db.vehicle.getById(payload.vehicleId)
        if not vehicle then return { success = false, error = 'vehicle_missing' } end
        if SafeEvent.Can(src, 'admin') then
            role = 'admin'
        elseif vehicle.ownerType == 'player' and vehicle.ownerRef == identifier then
            role = 'owner'
        else
            local employee = App.employee:memberships(identifier)
            for _, membership in ipairs(employee) do
                if vehicle.ownerType == 'dealer' and tostring(vehicle.ownerRef) == tostring(membership.dealerId) then role = 'dealer' end
            end
            local listing = App.db.inventory.getActiveByVehicle(vehicle.id)
            if role == 'public' and listing then
                local member = App.employee:find(listing.dealerId, identifier)
                if member then role = 'dealer' end
            end
        end
        local history = App.vehicle:historyFor(role, payload.vehicleId)
        if not history then return { success = false, error = 'vehicle_missing' } end
        history.role = role
        return { success = true, data = history }
    end,
})

RpcRouter.operation('publicVehicleLookup', {
    schema = { plate = PLATE },
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function(_, payload)
        local history = App.vehicle:publicLookup(payload.plate)
        if not history then return { success = false, error = 'vehicle_missing' } end
        return { success = true, data = history }
    end,
})

RpcRouter.operation('myPosition', {
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function(src)
        local ped = GetPlayerPed(src)
        if not ped or ped <= 0 then return { success = false, error = 'invalid_player' } end
        local coords = GetEntityCoords(ped)
        return { success = true, data = {
            x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0, heading = GetEntityHeading(ped) + 0.0,
        } }
    end,
})

RpcRouter.operation('nearbyPlayers', {
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function(src)
        return { success = true, data = { players = nearbyPlayers(src, (Config.Transfer.playerDistance or 3) + 3) } }
    end,
})

RpcRouter.operation('syncVehicles', {
    rateLimit = { maxRequests = 4, windowMs = 3000 },
    handler = function(src)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end
        local imported = App.vehicle:importFromGarage(identifier, Framework.getName(src))
        return { success = true, data = { imported = imported } }
    end,
})

RpcRouter.operation('createPlayerOffer', {
    schema = {
        vehicleId = ID, buyerIdentifier = { type = 'string', required = true, minLength = 3, maxLength = 64 },
        price = MONEY, note = NOTE, paymentMethod = METHOD,
    },
    rateLimit = { maxRequests = 6, windowMs = 3000 },
    handler = function(src, payload)
        local sellerIdentifier = Framework.getIdentifier(src)
        if not sellerIdentifier then return { success = false, error = 'invalid_player' } end
        -- Prevent spoofing: the buyer must be a real online player (the sender cannot set an arbitrary identifier).
        if payload.buyerIdentifier == sellerIdentifier then
            return { success = false, error = 'invalid_buyer' }
        end
        local buyerSrc = Framework.getSourceFromIdentifier(payload.buyerIdentifier)
        if not buyerSrc then return { success = false, error = 'buyer_offline' } end
        local ok, dist = SafeEvent.ValidateDistance(src, GetEntityCoords(GetPlayerPed(buyerSrc)), (Config.Transfer.playerDistance or 3) + 3.0)
        if not ok then return { success = false, error = 'too_far' } end
        return App.negotiation:createPlayerSale(src, {
            vehicleId = payload.vehicleId, buyerIdentifier = payload.buyerIdentifier, price = payload.price,
            note = payload.note, paymentMethod = payload.paymentMethod,
        })
    end,
})

RpcRouter.operation('counterOffer', {
    schema = { negotiationId = ID, amount = MONEY, note = NOTE },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.negotiation:counter(src, payload.negotiationId, payload.amount, payload.note)
    end,
})

RpcRouter.operation('acceptOffer', {
    schema = { negotiationId = ID },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.negotiation:accept(src, payload.negotiationId)
    end,
})

RpcRouter.operation('rejectOffer', {
    schema = { negotiationId = ID },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.negotiation:reject(src, payload.negotiationId)
    end,
})

RpcRouter.operation('cancelNegotiation', {
    schema = { negotiationId = ID },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.negotiation:cancel(src, payload.negotiationId)
    end,
})

RpcRouter.operation('approveNegotiation', {
    schema = { negotiationId = ID },
    rateLimit = { maxRequests = 10, windowMs = 2000 },
    handler = function(src, payload)
        return App.negotiation:approve(src, payload.negotiationId)
    end,
})

RpcRouter.operation('getNegotiation', {
    schema = { negotiationId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.negotiation:get(src, payload.negotiationId)
    end,
})

RpcRouter.operation('signContract', {
    schema = { contractId = ID },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        return App.contract:sign(src, payload.contractId)
    end,
})

RpcRouter.operation('getContract', {
    schema = { contractId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.contract:getForViewer(src, payload.contractId)
    end,
})

RpcRouter.operation('listDealerCatalog', {
    schema = {
        dealerId = ID,
        search = { type = 'string', maxLength = 64 }, category = { type = 'string', maxLength = 32 },
        minPrice = OPT_ID, maxPrice = OPT_ID, sort = { type = 'string', enum = { 'newest', 'price_asc', 'price_desc', 'oldest', 'age' } },
        limit = { type = 'integer', min = 1, max = 100 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.autoSale:catalog(src, payload.dealerId, payload, App.inventory)
    end,
})

RpcRouter.operation('getDealerCatalogItem', {
    schema = { inventoryId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local item = App.db.inventory.get(payload.inventoryId)
        if not item then return { success = false, error = 'inventory_missing' } end
        local dealer = App.db.dealer.get(item.dealerId)
        if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
        local vehicle = App.catalog:decorateVehicle(item.vehicle)
        local settings = DealerRules.settings(dealer.settings)
        local autoPrice, autoMethod = App.autoSale:quoteSale(item, settings)
        return { success = true, data = {
            autoSalePrice = autoPrice, autoSaleMethod = autoMethod,
            ownedByViewer = item.consignment ~= nil and item.consignment.ownerIdentifier == Framework.getIdentifier(src),
            id = item.id, dealerId = item.dealerId, status = item.status, source = item.source,
            listedPrice = item.listedPrice, ageDays = math.floor(math.max(0, os.time() - item.createdAt) / 86400),
            dealer = { id = dealer.id, name = dealer.name, description = dealer.description, logo = dealer.logo, accent = dealer.accent, location = dealer.location, attention = dealer.attention },
            vehicle = {
                id = vehicle.id, plate = vehicle.plate, model = vehicle.model, modelLabel = vehicle.modelLabel,
                photo = vehicle.photo, category = vehicle.category, color = vehicle.color, mileage = vehicle.mileage,
                engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth, mods = vehicle.mods,
                engineCondition = VehicleRules.conditionBucket(vehicle.engineHealth),
                bodyCondition = VehicleRules.conditionBucket(vehicle.bodyHealth),
            },
            valuation = ValuationRules.publicView(App.valuation:estimate(item.vehicle, settings)),
            autoSale = settings.autoSaleEnabled == true and DealerRules.autoSaleAvailable(settings, DealerRules.hourOf(os.time())),
            display = settings.display,
            open = DealerRules.isOpenAt(settings, DealerRules.hourOf(os.time())),
        } }
    end,
})

RpcRouter.operation('requestAttention', {
    schema = { dealerId = ID },
    rateLimit = { maxRequests = 4, windowMs = 5000 },
    handler = function(src, payload)
        return App.autoSale:requestAttention(src, payload.dealerId)
    end,
})

RpcRouter.operation('autoSaleBuy', {
    schema = { dealerId = ID, inventoryId = ID },
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src, payload)
        return App.autoSale:buy(src, payload.dealerId, payload.inventoryId)
    end,
})

RpcRouter.operation('autoBuyQuote', {
    schema = { vehicleId = ID, dealerId = ID },
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function(src, payload)
        local identifier = Framework.getIdentifier(src)
        local vehicle = App.db.vehicle.getById(payload.vehicleId)
        if not vehicle or vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= identifier then
            return { success = false, error = 'vehicle_not_owned' }
        end
        local dealer = App.db.dealer.get(payload.dealerId)
        if not dealer or dealer.status ~= 'published' then return { success = false, error = 'dealer_unavailable' } end
        local settings = DealerRules.settings(dealer.settings)
        if not settings.autoBuyEnabled then return { success = false, error = 'auto_buy_disabled' } end
        local offer = App.valuation:autoBuyOffer(vehicle, dealer)
        return { success = true, data = {
            dealerId = dealer.id, dealerName = dealer.name, estimate = ValuationRules.publicView(offer.estimate), offer = offer.offer,
            accepted = offer.offer > 0,
        } }
    end,
})

RpcRouter.operation('autoBuyVehicle', {
    schema = { vehicleId = ID, dealerId = ID },
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src, payload)
        return App.autoSale:buyFromPlayer(src, payload.vehicleId, payload.dealerId)
    end,
})

RpcRouter.operation('getValuation', {
    schema = { vehicleId = ID, dealerId = OPT_ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        local vehicle = App.db.vehicle.getById(payload.vehicleId)
        if not vehicle then return { success = false, error = 'vehicle_missing' } end
        local identifier = Framework.getIdentifier(src)
        if vehicle.ownerType == 'player' and vehicle.ownerRef ~= identifier and not SafeEvent.Can(src, 'admin') then
            return { success = false, error = 'forbidden' }
        end
        local dealer = payload.dealerId and App.db.dealer.get(payload.dealerId) or nil
        return { success = true, data = ValuationRules.publicView(App.valuation:estimate(vehicle, dealer and dealer.settings or nil)) }
    end,
})

RpcRouter.operation('createConsignment', {
    schema = {
        dealerId = ID, vehicleId = ID, listedPrice = MONEY, minPrice = MONEY,
        commissionPercent = { type = 'number', required = true, min = 0, max = 100 },
        durationDays = { type = 'integer', required = true, min = 1, max = 365 },
        allowDiscount = { type = 'boolean' }, discountMaxPercent = { type = 'number', min = 0, max = 100 },
        withdrawalConditions = { type = 'string', maxLength = 240 }, notes = { type = 'string', maxLength = 300 },
    },
    rateLimit = { maxRequests = 4, windowMs = 5000 },
    handler = function(src, payload)
        return App.negotiation:createConsignment(src, payload)
    end,
})

RpcRouter.operation('requestConsignmentEnd', {
    schema = { inventoryId = ID, reason = { type = 'string', maxLength = 240 } },
    rateLimit = { maxRequests = 4, windowMs = 5000 },
    handler = function(src, payload)
        return App.negotiation:requestConsignmentEnd(src, payload)
    end,
})

-- Fire-and-forget intent from the world (showroom button). The server resolves the player and checks distance.
SafeEvent.register('nb-vehicle-exchange:server:requestAttention', {
    dealerId = { type = 'integer', required = true, min = 1 },
}, function(src, payload)
    local result = App.autoSale:requestAttention(src, payload.dealerId)
    if not result.success then
        Notify.send(src, 'errors.' .. result.error, nil, 'error')
        return
    end
    if result.data.noStaff then
        Notify.send(src, result.data.autoSale and 'notify.attention_auto' or 'notify.attention_none', nil, 'warning')
    else
        Notify.send(src, 'notify.attention_sent', { count = result.data.notified }, 'success')
    end
end, { rateLimit = { maxRequests = 3, windowMs = 5000 } })
