-- server/services/transfer.lua - completes a signed contract exactly once: money, ownership, keys, inventory,
-- finance, contract and history, with compensation when a step fails and idempotent recovery after a restart.
TransferService = {}
TransferService.__index = TransferService

local locks = {}

function TransferService.new(deps)
    return setmetatable({
        contracts = deps.contracts,
        vehicles = deps.vehicles,
        inventory = deps.inventory,
        dealers = deps.dealers,
        negotiations = deps.negotiations,
        finance = deps.finance,
        operations = deps.operations,
        catalog = deps.catalog,
        valuation = deps.valuation,
        audit = deps.audit,
    }, TransferService)
end

local function now()
    return os.time()
end

local function accountFor(method)
    return method == 'cash' and 'cash' or 'bank'
end

---Runs a refund and reports whether it landed, so a failed payment never hides a failed refund.
---@param refund fun(): boolean|nil
---@param contract table
---@return string error 'payment_failed' when the money is back, 'reversal_failed' when it is not
local function paymentFailure(refund, contract)
    if refund() then return 'payment_failed' end
    lib.print.error(('contract %d: payment failed and the refund did not complete, review the operation'):format(contract.id))
    return 'reversal_failed'
end

local function opKey(contractId)
    return ('contract:%d:complete'):format(contractId)
end

---Resolves the online source of a player identifier, or nil.
---@param identifier string|nil
---@return number|nil
function TransferService.srcOf(identifier)
    if not identifier or identifier == '' then return nil end
    return Framework.getSourceFromIdentifier(identifier)
end

---@param plateNorm string
---@return number[] entities world vehicles carrying that plate
local function worldVehicles(plateNorm)
    local found = {}
    for _, entity in ipairs(GetAllVehicles()) do
        if Rules.normalizePlate(GetVehicleNumberPlateText(entity)) == plateNorm then found[#found + 1] = entity end
    end
    return found
end

---@param src number
---@param plateNorm string
---@return boolean
local function isNearVehicle(src, plateNorm)
    local range = tonumber(Config.Transfer.vehicleDistance) or 25.0
    local origin = GetEntityCoords(GetPlayerPed(src))
    for _, entity in ipairs(worldVehicles(plateNorm)) do
        if #(origin - GetEntityCoords(entity)) <= range then return true end
    end
    return false
end

---@param contract table
---@return table|nil dealer, table|nil settings
function TransferService:dealerOf(contract)
    if not contract.dealerId then return nil, nil end
    local dealer = self.dealers.get(contract.dealerId)
    if not dealer then return nil, nil end
    return dealer, DealerRules.settings(dealer.settings)
end

---Pre-checks every condition that must hold before any money moves.
---@param contract table
---@return boolean ok, string|nil error, table ctx
function TransferService:validate(contract)
    local ctx = {}
    if contract.status ~= 'pending_signature' then return false, 'contract_closed', ctx end
    local signed = ContractRules.isComplete(contract)
    if not signed and contract.type == 'consignment_cancel' and type(contract.signatures) == 'table' and contract.signatures.dealer then
        signed = true
    end
    if not signed then return false, 'signatures_incomplete', ctx end
    local vehicle = contract.vehicleId and self.vehicles.getById(contract.vehicleId)
    if not vehicle then return false, 'vehicle_missing', ctx end
    ctx.vehicle = vehicle

    if contract.type == 'player_sale' then
        if vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= contract.sellerIdentifier then
            return false, 'vehicle_not_owned', ctx
        end
        if vehicle.transferStatus == 'consignment' or vehicle.registrationStatus ~= 'active' then
            return false, 'vehicle_restricted', ctx
        end
        -- A sale locks its own vehicle while it is negotiated, so 'locked' is only valid for the deal of this contract.
        if vehicle.transferStatus == 'locked' then
            local open = self.negotiations.getOpenForVehicle(vehicle.id)
            if not open or open.id ~= contract.negotiationId then return false, 'vehicle_in_deal', ctx end
        end
        local buyerSrc, sellerSrc = self.srcOf(contract.buyerIdentifier), self.srcOf(contract.sellerIdentifier)
        if not buyerSrc or not sellerSrc then return false, 'party_offline', ctx end
        if not Rules.isMoney(contract.price) or contract.price <= 0 then return false, 'invalid_amount', ctx end
        if Framework.getMoney(buyerSrc, accountFor(contract.paymentMethod)) < contract.price then
            return false, 'insufficient_funds', ctx
        end
        if Config.Transfer.requireNearVehicle and not isNearVehicle(sellerSrc, vehicle.plateNorm) then
            return false, 'vehicle_not_nearby', ctx
        end
        ctx.buyerSrc, ctx.sellerSrc = buyerSrc, sellerSrc
    elseif contract.type == 'dealer_purchase' then
        if vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= contract.sellerIdentifier then
            return false, 'vehicle_not_owned', ctx
        end
        if vehicle.transferStatus == 'consignment' or vehicle.registrationStatus ~= 'active' then
            return false, 'vehicle_restricted', ctx
        end
        if vehicle.transferStatus == 'locked' then
            local open = self.negotiations.getOpenForVehicle(vehicle.id)
            if not open or open.id ~= contract.negotiationId then return false, 'vehicle_in_deal', ctx end
        end
        if not Rules.isMoney(contract.price) or contract.price <= 0 then return false, 'invalid_amount', ctx end
        local dealer = self:dealerOf(contract)
        if not dealer or dealer.status ~= 'published' then return false, 'dealer_unavailable', ctx end
        local sellerSrc = self.srcOf(contract.sellerIdentifier)
        if not sellerSrc then return false, 'party_offline', ctx end
        if Config.Transfer.requireNearVehicle and not isNearVehicle(sellerSrc, vehicle.plateNorm) then
            return false, 'vehicle_not_nearby', ctx
        end
        local balance = Billing.getBalance(dealer)
        if balance < contract.price then return false, 'insufficient_funds', ctx end
        ctx.dealer, ctx.sellerSrc, ctx.balance = dealer, sellerSrc, balance
    elseif contract.type == 'dealer_sale' then
        local item = contract.inventoryId and self.inventory.get(contract.inventoryId) or nil
        if not item then return false, 'inventory_missing', ctx end
        if item.status == 'sold' then
            -- Already sold by this same contract: a resumed operation continues with the ownership step.
            local soldByThis = item.saleContractId == contract.id
            if not soldByThis then return false, 'inventory_closed', ctx end
        elseif item.status == 'withdrawn' then return false, 'inventory_closed', ctx end
        if item.dealerId ~= contract.dealerId then return false, 'inventory_conflict', ctx end
        local dealer, settings = self:dealerOf(contract)
        if not dealer or dealer.status ~= 'published' then return false, 'dealer_unavailable', ctx end
        local buyerSrc = self.srcOf(contract.buyerIdentifier)
        if not buyerSrc then return false, 'party_offline', ctx end
        if not Rules.isMoney(contract.price) or contract.price <= 0 then return false, 'invalid_amount', ctx end
        if Framework.getMoney(buyerSrc, accountFor(contract.paymentMethod)) < contract.price then
            return false, 'insufficient_funds', ctx
        end
        if item.source == 'consignment' then
            local consignment = item.consignment or {}
            if consignment.expiresAt and tonumber(consignment.expiresAt) > 0 and tonumber(consignment.expiresAt) <= now() then
                return false, 'consignment_expired', ctx
            end
            if not self.srcOf(contract.sellerIdentifier) then return false, 'party_offline', ctx end
        else
            if vehicle.ownerType ~= 'dealer' or tostring(vehicle.ownerRef) ~= tostring(contract.dealerId) then
                return false, 'vehicle_not_owned', ctx
            end
        end
        local behavior = Config.Transfer.noSlotBehavior
        local limit = tonumber(Config.Transfer.slotLimit) or 0
        if behavior == 'require_slot' and limit > 0 then
            local owned = #(Garage.listVehicles(contract.buyerIdentifier) or {})
            if owned >= limit then return false, 'no_slot', ctx end
        end
        ctx.item, ctx.dealer, ctx.settings, ctx.buyerSrc = item, dealer, settings, buyerSrc
    elseif contract.type == 'consignment' then
        if vehicle.ownerType ~= 'player' or vehicle.ownerRef ~= contract.sellerIdentifier then
            return false, 'vehicle_not_owned', ctx
        end
        if vehicle.transferStatus ~= 'available' and vehicle.transferStatus ~= 'locked' and not self.vehicles.eventExists(vehicle.id, contract.id, 'consignment_start') then
            return false, 'vehicle_in_deal', ctx
        end
        local dealer = self:dealerOf(contract)
        if not dealer or dealer.status ~= 'published' then return false, 'dealer_unavailable', ctx end
        ctx.dealer = dealer
    elseif contract.type == 'consignment_cancel' then
        ctx.item = contract.inventoryId and self.inventory.get(contract.inventoryId) or nil
    else
        return false, 'invalid_contract_type', ctx
    end
    return true, nil, ctx
end

---Performs the money movement for the contract. Returns ok, error, moved, balanceAfter.
---@param contract table
---@param ctx table
---@return boolean ok, string|nil error, table moved
function TransferService:moveMoney(contract, ctx)
    local moved = { kind = contract.type }
    local reason = ('%s:%d'):format(cache.resource, contract.id)
    if contract.type == 'player_sale' then
        local account = accountFor(contract.paymentMethod)
        if not Framework.removeMoney(ctx.buyerSrc, account, contract.price, reason) then
            return false, 'insufficient_funds', moved
        end
        if not Framework.addMoney(ctx.sellerSrc, account, contract.price, reason) then
            return false, paymentFailure(function() return Framework.addMoney(ctx.buyerSrc, account, contract.price, 'refund') end, contract), moved
        end
        moved.method = account
        return true, nil, moved
    elseif contract.type == 'dealer_purchase' then
        local ok, balance = Billing.removeMoney(ctx.dealer, contract.price, 'vehicle_purchase')
        if not ok then return false, 'insufficient_funds', moved end
        if not Framework.addMoney(ctx.sellerSrc, 'bank', contract.price, reason) then
            return false, paymentFailure(function() return (Billing.addMoney(ctx.dealer, contract.price, 'reversal')) end, contract), moved
        end
        moved.balanceAfter = balance
        return true, nil, moved
    elseif contract.type == 'dealer_sale' then
        local account = accountFor(contract.paymentMethod)
        if not Framework.removeMoney(ctx.buyerSrc, account, contract.price, reason) then
            return false, 'insufficient_funds', moved
        end
        local distribution = contract.distribution
        if distribution then
            local ownerSrc = self.srcOf(contract.sellerIdentifier)
            if not ownerSrc or not Framework.addMoney(ownerSrc, 'bank', distribution.owner, reason) then
                return false, paymentFailure(function() return Framework.addMoney(ctx.buyerSrc, account, contract.price, 'refund') end, contract), moved
            end
            moved.ownerPaid = true
            local ok, balance = Billing.addMoney(ctx.dealer, distribution.dealer, 'consignment_income')
            if not ok then
                return false, paymentFailure(function()
                    return Framework.removeMoney(ownerSrc, 'bank', distribution.owner, 'reversal')
                        and Framework.addMoney(ctx.buyerSrc, account, contract.price, 'refund')
                end, contract), moved
            end
            moved.balanceAfter = balance
            moved.consignment = distribution
            return true, nil, moved
        end
        local ok, balance = Billing.addMoney(ctx.dealer, contract.price, 'vehicle_sale')
        if not ok then
            return false, paymentFailure(function() return Framework.addMoney(ctx.buyerSrc, account, contract.price, 'refund') end, contract), moved
        end
        if not balance then balance = Billing.getBalance(ctx.dealer) end
        moved.balanceAfter = balance
        return true, nil, moved
    end
    return true, nil, moved
end

---Reverses the money movement after a failed ownership step.
---@param contract table
---@param ctx table
---@param moved table
---@return boolean reversed
function TransferService:reverseMoney(contract, ctx, moved)
    local reason = ('%s:%d:reversal'):format(cache.resource, contract.id)
    if contract.type == 'player_sale' then
        local account = accountFor(contract.paymentMethod)
        local sellerSrc = self.srcOf(contract.sellerIdentifier)
        if not sellerSrc then return false end
        if Framework.getMoney(sellerSrc, account) < contract.price then return false end
        if not Framework.removeMoney(sellerSrc, account, contract.price, reason) then return false end
        return Framework.addMoney(ctx.buyerSrc, account, contract.price, reason)
    elseif contract.type == 'dealer_purchase' then
        local sellerSrc = self.srcOf(contract.sellerIdentifier)
        if not sellerSrc then return false end
        if not Framework.removeMoney(sellerSrc, 'bank', contract.price, reason) then return false end
        local ok = Billing.addMoney(ctx.dealer, contract.price, 'reversal')
        return ok
    elseif contract.type == 'dealer_sale' then
        local account = accountFor(contract.paymentMethod)
        local ok
        if moved.consignment then
            ok = Billing.removeMoney(ctx.dealer, moved.consignment.dealer, 'reversal')
            if ok and moved.ownerPaid then
                local ownerSrc = self.srcOf(contract.sellerIdentifier)
                ok = ownerSrc ~= nil and Framework.removeMoney(ownerSrc, 'bank', moved.consignment.owner, reason)
            end
        else
            ok = Billing.removeMoney(ctx.dealer, contract.price, 'reversal')
        end
        if not ok then return false end
        return Framework.addMoney(ctx.buyerSrc, account, contract.price, reason)
    end
    return true
end

---Moves the garage record from one player to the other, delivering a new one when there is none to move.
---@param contract table
---@param vehicle table
---@param garageName string
---@return boolean ok, string|nil error, string|nil unitId
function TransferService:handOver(contract, vehicle, garageName)
    local sellerUnit = vehicle.vehicleRef or (Garage.findByPlate(contract.sellerIdentifier, vehicle.plateNorm) or {}).unitId
    if sellerUnit and Garage.transfer(sellerUnit, contract.sellerIdentifier, contract.buyerIdentifier) then
        return true, nil, sellerUnit
    end
    local ok, unitId, err = Garage.deliver(contract.buyerIdentifier, {
        model = vehicle.model, modelHash = GetHashKey(vehicle.model), plate = vehicle.plate, mods = vehicle.mods,
        engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth, color = vehicle.color, garage = garageName,
    })
    if not ok then return false, err or 'garage_unavailable' end
    return true, nil, unitId
end

---Copies condition and upgrades from the garage, which is where they change while the player drives.
---@param contract table
---@param vehicle table
---@return table|nil unit
function TransferService:refreshFromGarage(contract, vehicle)
    local unit = Garage.findByPlate(contract.sellerIdentifier, vehicle.plateNorm)
    if not unit or Garage.name == 'registry' then return unit end
    local fields = { mods = unit.props, engineHealth = unit.engineHealth, bodyHealth = unit.bodyHealth }
    self.vehicles.update(vehicle.id, fields)
    for key, value in pairs(fields) do vehicle[key] = value end
    return unit
end

---Transfers ownership in the registry and the garage. Returns ok, error.
---@param contract table
---@param ctx table
---@return boolean ok, string|nil error
function TransferService:moveOwnership(contract, ctx)
    local vehicle = ctx.vehicle
    if contract.type == 'player_sale' then
        local ok, err, unitId = self:handOver(contract, vehicle, Config.Transfer.defaultGarage)
        if not ok then return false, err end
        self.vehicles.update(vehicle.id, {
            ownerType = 'player', ownerRef = contract.buyerIdentifier, ownerName = contract.buyerName,
            acquiredAt = now(), transferStatus = 'available', vehicleRef = unitId, source = 'exchange',
        })
        return true, nil
    elseif contract.type == 'dealer_purchase' then
        local unit = self:refreshFromGarage(contract, vehicle)
        local sellerUnit = vehicle.vehicleRef or (unit and unit.unitId)
        if sellerUnit then
            local ok, err = Garage.takeOwnership(sellerUnit, contract.sellerIdentifier)
            if not ok and err ~= 'garage_unit_missing' then return false, err or 'garage_unavailable' end
        end
        self.vehicles.update(vehicle.id, {
            ownerType = 'dealer', ownerRef = tostring(contract.dealerId), ownerName = contract.dealerName,
            acquiredAt = now(), transferStatus = 'available', vehicleRef = nil, source = 'dealer',
        })
        return true, nil
    elseif contract.type == 'dealer_sale' then
        local behavior = Config.Transfer.noSlotBehavior
        local garageName = (behavior == 'temporary_depot' or behavior == 'commercial_garage')
            and Config.Transfer.depotGarage or Config.Transfer.defaultGarage
        -- A consigned vehicle is still in its owner's garage, while dealership stock has no garage record.
        local ok, err, unitId
        if contract.distribution then
            ok, err, unitId = self:handOver(contract, vehicle, garageName)
        else
            ok, unitId, err = Garage.deliver(contract.buyerIdentifier, {
                model = vehicle.model, modelHash = GetHashKey(vehicle.model), plate = vehicle.plate, mods = vehicle.mods,
                engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth, color = vehicle.color, garage = garageName,
            })
        end
        if not ok then return false, err or 'garage_unavailable' end
        self.vehicles.update(vehicle.id, {
            ownerType = 'player', ownerRef = contract.buyerIdentifier, ownerName = contract.buyerName,
            acquiredAt = now(), transferStatus = 'available', vehicleRef = unitId, source = 'exchange',
        })
        return true, nil
    elseif contract.type == 'consignment' then
        self.vehicles.update(vehicle.id, { transferStatus = 'consignment' })
        return true, nil
    elseif contract.type == 'consignment_cancel' then
        self.vehicles.update(vehicle.id, { transferStatus = 'available' })
        return true, nil
    end
    return true, nil
end

---Closes the other offers and requests on a listing that just left the dealership.
---@param inventoryId number
---@param keepId number|nil
function TransferService:closeCompeting(inventoryId, keepId)
    for _ = 1, 10 do
        local open = self.negotiations.getOpenForInventory(inventoryId, keepId)
        if not open then return end
        if not self.negotiations.transition(open.id, { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }, 'cancelled', { closedAt = now() }) then return end
        if open.contractId then self.contracts.transition(open.contractId, 'pending_signature', 'cancelled') end
    end
end

---@param contract table
---@param ctx table
---@return boolean ok, string|nil error
function TransferService:updateInventory(contract, ctx)
    if contract.type == 'dealer_purchase' then
        local existing = self.inventory.getByContract(contract.id)
        if existing then return true, nil end
        local settings = ctx.settings or DealerRules.settings(ctx.dealer.settings)
        local estimate = self.valuation:estimate(ctx.vehicle, settings)
        local listed = math.max(contract.price, estimate.suggestedSell)
        local minPrice = Rules.round(listed * (1 - (settings.discountMaxPercent or 0) / 100))
        local id = self.inventory.create({
            dealerId = contract.dealerId, vehicleId = contract.vehicleId, status = 'available', source = 'purchase',
            acquisitionPrice = contract.price, listedPrice = listed, minPrice = minPrice,
            acquiredFrom = contract.sellerName, employeeId = contract.employeeId, contractId = contract.id,
        })
        if not id then return false, 'inventory_write_failed' end
        return true, nil
    elseif contract.type == 'dealer_sale' then
        local item = ctx.item
        if item.status ~= 'sold' then
            local updated = self.inventory.transition(item.id, { 'available', 'consignment', 'negotiating' }, 'sold', {
                soldAt = now(), closedAt = now(), saleContractId = contract.id,
            })
            if not updated then
                local current = self.inventory.get(item.id)
                if not current or current.status ~= 'sold' then return false, 'inventory_conflict' end
            end
        end
        self.dealers.clearSlotByVehicle(contract.vehicleId, contract.dealerId)
        self:closeCompeting(item.id, contract.negotiationId)
        return true, nil
    elseif contract.type == 'consignment' then
        local existing = self.inventory.getByContract(contract.id)
        if existing then return true, nil end
        local conditions = contract.conditions or {}
        local listing = self.inventory.create({
            dealerId = contract.dealerId, vehicleId = contract.vehicleId, status = 'consignment', source = 'consignment',
            acquisitionPrice = 0, listedPrice = contract.price, minPrice = conditions.minPrice or 0,
            consignment = {
                ownerIdentifier = contract.sellerIdentifier, ownerName = contract.sellerName,
                commissionPercent = conditions.commissionPercent or 10,
                minPrice = conditions.minPrice or 0, listedPrice = contract.price,
                expiresAt = conditions.expiresAt, allowDiscount = conditions.allowDiscount == true,
                discountMaxPercent = conditions.discountMaxPercent, contractId = contract.id, startedAt = now(),
            },
            acquiredFrom = contract.sellerName, employeeId = contract.employeeId, contractId = contract.id,
        })
        if not listing then return false, 'inventory_write_failed' end
        return true, nil
    elseif contract.type == 'consignment_cancel' then
        local item = ctx.item
        if item and item.status ~= 'withdrawn' and item.status ~= 'sold' then
            self.inventory.transition(item.id, { 'available', 'consignment', 'negotiating', 'reserved' }, 'withdrawn', { closedAt = now() })
        end
        if item then self:closeCompeting(item.id, contract.negotiationId) end
        if contract.vehicleId then self.dealers.clearSlotByVehicle(contract.vehicleId, contract.dealerId) end
        return true, nil
    end
    return true, nil
end

---@param dealer table
---@param movementType string
---@param amount number
---@param balanceAfter number|nil
---@param contract table
---@param extra table|nil
---@return number|nil movementId
function TransferService:movement(dealer, movementType, amount, balanceAfter, contract, extra)
    extra = extra or {}
    return self.finance.addMovement({
        dealerId = dealer.id, type = movementType, amount = amount, balanceAfter = balanceAfter,
        referenceType = 'contract', referenceId = contract.id, contractId = contract.id,
        employeeId = extra.employeeId or contract.employeeId, description = extra.description, meta = extra.meta,
    })
end

---Creates and pays (when automatic and online) a commission for a contract.
---@param dealer table
---@param contract table
---@param commission table result of FinanceRules
---@param kind 'sale'|'purchase'
---@param balanceAfter number|nil
---@return number|nil commissionId
function TransferService:settleCommission(dealer, contract, commission, kind, balanceAfter)
    if not commission or commission.amount <= 0 or not contract.employeeIdentifier then return nil end
    local existing = self.finance.commissionsByContract(contract.id)
    for _, row in ipairs(existing) do
        if row.kind == kind then return row.id end
    end
    local paidNow = false
    local movementId = nil
    if commission.pending ~= true then
        local employeeSrc = self.srcOf(contract.employeeIdentifier)
        if employeeSrc then
            local debited, newBalance = Billing.removeMoney(dealer, commission.amount, ('commission:%d'):format(contract.id))
            if debited then
                if Framework.addMoney(employeeSrc, 'bank', commission.amount, ('commission:%d'):format(contract.id)) then
                    paidNow = true
                    balanceAfter = newBalance or balanceAfter
                else
                    Billing.addMoney(dealer, commission.amount, 'commission_reversal')
                end
            end
        end
        if paidNow then
            movementId = self:movement(dealer, 'commission_generated', -commission.amount, balanceAfter, contract, {
                employeeId = contract.employeeId,
                description = ('commission_%s'):format(kind),
                meta = { kind = kind, ruleType = commission.ruleType, rate = commission.rate, baseAmount = commission.baseAmount, employee = contract.employeeName },
            })
        end
    end
    return self.finance.addCommission({
        dealerId = dealer.id, employeeId = contract.employeeId, employeeIdentifier = contract.employeeIdentifier,
        employeeName = contract.employeeName, contractId = contract.id, movementId = movementId, kind = kind,
        baseAmount = commission.baseAmount or contract.price, rate = commission.rate or 0, ruleType = commission.ruleType or 'none',
        amount = commission.amount, status = paidNow and 'paid' or 'pending', paidBy = paidNow and 'auto' or nil,
    })
end

---@param contract table
---@param ctx table
---@param moved table
---@return boolean ok, string|nil error
function TransferService:moveFinance(contract, ctx, moved)
    if contract.type == 'dealer_purchase' then
        local dealer = ctx.dealer
        local balanceAfter = moved.balanceAfter or Billing.getBalance(dealer)
        if not self:hasMovement(contract.id, 'vehicle_purchase') then
            self:movement(dealer, 'vehicle_purchase', -contract.price, balanceAfter, contract, {
                description = 'vehicle_purchase', meta = { vehicleId = contract.vehicleId, plate = contract.plate },
            })
        end
        local commission = contract.commission or {}
        if commission.amount and commission.amount > 0 then
            self:settleCommission(dealer, contract, commission, 'purchase', balanceAfter)
        end
        return true, nil
    elseif contract.type == 'dealer_sale' then
        local dealer = ctx.dealer
        local distribution = contract.distribution
        if not self:hasMovement(contract.id, 'vehicle_sale') and not distribution then
            local balanceAfter = moved.balanceAfter or Billing.getBalance(dealer)
            self:movement(dealer, 'vehicle_sale', contract.price, balanceAfter, contract, {
                description = 'vehicle_sale', meta = { vehicleId = contract.vehicleId, plate = contract.plate },
            })
        end
        if distribution then
            if not self:hasMovement(contract.id, 'consignment_income') then
                local balanceAfter = moved.balanceAfter or Billing.getBalance(dealer)
                self:movement(dealer, 'consignment_income', contract.price, balanceAfter, contract, {
                    description = 'consignment_income', meta = { vehicleId = contract.vehicleId, plate = contract.plate, owner = contract.sellerName },
                })
                self:movement(dealer, 'consignment_payout', -distribution.owner, balanceAfter, contract, {
                    description = 'consignment_payout', meta = { ownerIdentifier = contract.sellerIdentifier, owner = contract.sellerName },
                })
            end
        end
        local commission = contract.commission or {}
        if commission.amount and commission.amount > 0 then
            local maxAmount = distribution and distribution.dealer or contract.price
            commission.amount = math.min(commission.amount, maxAmount)
            self:settleCommission(dealer, contract, commission, 'sale', moved.balanceAfter)
        end
        return true, nil
    end
    return true, nil
end

---@param contractId number
---@param movementType string
---@return boolean
function TransferService:hasMovement(contractId, movementType)
    local list = self.finance.listMovements({ contractId = contractId, type = movementType, limit = 1 })
    return #list > 0
end

---@param contract table
---@param ctx table
---@param moved table
---@return boolean ok, string|nil error
function TransferService:recordHistory(contract, ctx, moved)
    local vehicle = ctx.vehicle
    local actor = { identifier = contract.employeeIdentifier, name = contract.employeeName }
    local function add(eventType, origin, details)
        if self.vehicles.eventExists(vehicle.id, contract.id, eventType) then return end
        self.vehicles.addEvent(vehicle.id, eventType, origin, actor, {
            dealerId = contract.dealerId, contractId = contract.id, details = details,
        })
    end
    if contract.type == 'player_sale' then
        add('sale', 'player', { price = contract.price, from = contract.sellerIdentifier, to = contract.buyerIdentifier, paymentMethod = contract.paymentMethod })
    elseif contract.type == 'dealer_purchase' then
        add('dealer_intake', 'dealer', { dealerId = contract.dealerId, dealerName = contract.dealerName, price = contract.price, from = contract.sellerIdentifier })
    elseif contract.type == 'dealer_sale' then
        add('dealer_out', 'dealer', { dealerId = contract.dealerId, dealerName = contract.dealerName, price = contract.price, to = contract.buyerIdentifier })
        if contract.distribution then
            add('consignment_end', 'dealer', {
                dealerId = contract.dealerId, price = contract.price, ownerPayout = contract.distribution.owner,
                dealerShare = contract.distribution.dealer, buyer = contract.buyerIdentifier, sold = true,
            })
        end
    elseif contract.type == 'consignment' then
        local conditions = contract.conditions or {}
        add('consignment_start', 'dealer', {
            dealerId = contract.dealerId, listedPrice = contract.price, minPrice = conditions.minPrice,
            commissionPercent = conditions.commissionPercent, expiresAt = conditions.expiresAt,
        })
    elseif contract.type == 'consignment_cancel' then
        add('consignment_end', 'dealer', { dealerId = contract.dealerId, cancelled = true, reason = contract.conditions and contract.conditions.reason })
    end
    return true, nil
end

---@param contract table
---@return table result
function TransferService:result(contract)
    return {
        contractId = contract.id, number = contract.number, type = contract.type,
        status = 'completed', vehicleId = contract.vehicleId, plate = contract.plate, price = contract.price,
    }
end

---The previous owner must not keep a usable copy of the vehicle in the world.
---@param contract table
function TransferService:evict(contract)
    if not Config.Transfer.evictPhysicalVehicle then return end
    local vehicle = self.vehicles.getById(contract.vehicleId)
    if not vehicle then return end
    for _, entity in ipairs(worldVehicles(vehicle.plateNorm)) do DeleteEntity(entity) end
end

---@param contract table
---@param actorSrc number
function TransferService:announce(contract, actorSrc)
    local data = {
        contractId = contract.id, contractNumber = contract.number, contractType = contract.type,
        vehicleId = contract.vehicleId, plate = contract.plate, model = contract.model,
        price = contract.price, dealerId = contract.dealerId,
    }
    if contract.type == 'player_sale' then
        data.from = { type = 'player', identifier = contract.sellerIdentifier, name = contract.sellerName }
        data.to = { type = 'player', identifier = contract.buyerIdentifier, name = contract.buyerName }
    elseif contract.type == 'dealer_purchase' then
        data.from = { type = 'player', identifier = contract.sellerIdentifier, name = contract.sellerName }
        data.to = { type = 'dealer', identifier = tostring(contract.dealerId), name = contract.dealerName }
    elseif contract.type == 'dealer_sale' then
        data.from = contract.distribution and { type = 'player', identifier = contract.sellerIdentifier, name = contract.sellerName }
            or { type = 'dealer', identifier = tostring(contract.dealerId), name = contract.dealerName }
        data.to = { type = 'player', identifier = contract.buyerIdentifier, name = contract.buyerName }
    elseif contract.type == 'consignment' then
        data.from = { type = 'player', identifier = contract.sellerIdentifier, name = contract.sellerName }
        data.to = { type = 'dealer', identifier = tostring(contract.dealerId), name = contract.dealerName }
    end

    local transfers = contract.type == 'player_sale' or contract.type == 'dealer_purchase' or contract.type == 'dealer_sale'
    if transfers then
        -- Dealership stock has no previous owner's copy: the showroom car is a local display.
        if contract.type ~= 'dealer_sale' or contract.distribution then self:evict(contract) end
        local oldSrc = self.srcOf(contract.sellerIdentifier)
        local newSrc = self.srcOf(contract.type == 'dealer_purchase' and nil or contract.buyerIdentifier)
        if Config.Transfer.keys.revokeOld and oldSrc then Hooks.revokeVehicleKeys(oldSrc, contract.plate) end
        if Config.Transfer.keys.handover and newSrc then Hooks.giveVehicleKeys(newSrc, 0, contract.plate) end
        PublicEvent.emit('ownershipTransferred', actorSrc or 0, data)
    elseif contract.type == 'consignment' then
        PublicEvent.emit('consignmentStarted', actorSrc or 0, data)
    elseif contract.type == 'consignment_cancel' then
        PublicEvent.emit('consignmentEnded', actorSrc or 0, data)
    end
    PublicEvent.emit('contractCompleted', actorSrc or 0, data)
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = contract.dealerId })

    for _, identifier in ipairs({ contract.sellerIdentifier, contract.buyerIdentifier, contract.employeeIdentifier }) do
        local src = self.srcOf(identifier)
        if src then Notify.send(src, 'notify.contract_completed', { number = contract.number }, 'success') end
    end
end

---A failure before any value moved leaves nothing to review: only validation and a rejected charge qualify.
---@param operation table
---@return boolean
function TransferService.isRetryable(operation)
    return operation.step == 'validate' or (operation.step == 'money' and operation.error == 'insufficient_funds')
end

-- Outcomes of the payment step where the money may not be where it should, so nothing may move it again.
local MANUAL_REVIEW = { reversal_failed = true, money_unverified = true, recovered_not_charged = true }

---@param operation table
---@return boolean
function TransferService.needsManualReview(operation)
    return operation.step == 'money' and MANUAL_REVIEW[operation.error] == true
end

---Closes the ledger entry of an operation that failed before any value moved, so it is not queued for review.
---@param contractId number
---@return boolean discarded false when the operation has to stay for administration
function TransferService:discard(contractId)
    local key = opKey(contractId)
    local operation = self.operations.get(key)
    if not operation then return true end
    if operation.step ~= 'init' and not self.isRetryable(operation) then return false end
    self.operations.update(key, { status = 'discarded' })
    return true
end

---Completes a contract. Safe to call twice: the operation ledger returns the first result.
---@param src number actor source (signing player or server)
---@param contractId number
---@return table envelope
function TransferService:complete(src, contractId)
    contractId = tonumber(contractId) or 0
    if locks[contractId] then return { success = false, error = 'operation_in_progress' } end
    locks[contractId] = true
    local ok, result = pcall(function() return self:run(src, contractId) end)
    locks[contractId] = nil
    if not ok then
        lib.print.error(('transfer %d failed: %s'):format(contractId, tostring(result)))
        return { success = false, error = 'transfer_failed' }
    end
    return result
end

---Tells whether the ownership step of a contract is already reflected in the vehicle registry.
---@param contract table
---@param ctx table
---@return boolean
function TransferService:ownershipApplied(contract, ctx)
    local vehicle = self.vehicles.getById(contract.vehicleId)
    if not vehicle then return false end
    if contract.type == 'player_sale' or contract.type == 'dealer_sale' then
        return vehicle.ownerType == 'player' and vehicle.ownerRef == contract.buyerIdentifier
    elseif contract.type == 'dealer_purchase' then
        return vehicle.ownerType == 'dealer' and tostring(vehicle.ownerRef) == tostring(contract.dealerId)
    elseif contract.type == 'consignment' then
        return vehicle.transferStatus == 'consignment'
    elseif contract.type == 'consignment_cancel' then
        return vehicle.transferStatus == 'available'
    end
    return false
end

---Rebuilds the context needed to continue an operation whose ownership step already happened.
---@param contract table
---@return table|nil ctx
function TransferService:contextForResume(contract)
    local vehicle = contract.vehicleId and self.vehicles.getById(contract.vehicleId) or nil
    if not vehicle then return nil end
    local ctx = { vehicle = vehicle }
    if contract.type == 'dealer_sale' then
        ctx.item = contract.inventoryId and self.inventory.get(contract.inventoryId) or nil
        if not ctx.item then return nil end
    end
    if contract.dealerId then
        ctx.dealer = self.dealers.get(contract.dealerId)
        if ctx.dealer then ctx.settings = DealerRules.settings(ctx.dealer.settings) end
    end
    ctx.buyerSrc = self.srcOf(contract.buyerIdentifier)
    ctx.sellerSrc = self.srcOf(contract.sellerIdentifier)
    return ctx
end

---@param src number
---@param contractId number
---@return table envelope
function TransferService:run(src, contractId)
    local contract = self.contracts.get(contractId)
    if not contract then return { success = false, error = 'contract_missing' } end
    if contract.status == 'completed' then return { success = true, data = self:result(contract) } end
    local key = opKey(contractId)
    local operation, created = self.operations.claim(key, 'contract_complete', { contractId = contractId })
    if not operation then return { success = false, error = 'operation_failed' } end
    if operation.status == 'committed' then
        local data = operation.result or self:result(contract)
        return { success = true, data = data }
    end
    if operation.status == 'discarded' then return { success = false, error = 'contract_closed' } end
    -- A payment that was cut off leaves no record of whether the charge landed.
    if not created and operation.status == 'started' and operation.step == 'money' and (operation.error or '') == '' then
        self.operations.update(key, { status = 'failed', step = 'money', error = 'money_unverified' })
        self.audit:log(0, 'transfer_failed', {
            reason = 'money_unverified', referenceType = 'contract', referenceId = contractId,
            before = { status = contract.status }, after = { error = 'money_unverified' },
        })
        return { success = false, error = 'money_unverified' }
    end
    if operation.status == 'failed' and not created then
        if not self.isRetryable(operation) then
            return { success = false, error = operation.error or 'operation_failed' }
        end
        -- Nothing moved before this failure, so a new signature attempt may validate again from scratch.
        self.operations.update(key, { status = 'started', step = 'init', error = '' })
        operation.status, operation.step, created = 'started', 'init', true
    end

    local resumeStep = (not created) and operation.step or nil
    local resumable = resumeStep == 'inventory' or resumeStep == 'finance' or resumeStep == 'contract' or resumeStep == 'negotiation' or resumeStep == 'history'
    local ctx
    if resumable or resumeStep == 'ownership' then
        ctx = self:contextForResume(contract)
        if not ctx then
            self.operations.update(key, { status = 'failed', step = resumeStep, error = 'vehicle_missing' })
            return { success = false, error = 'vehicle_missing' }
        end
    end
    if resumeStep == 'ownership' then
        -- The previous run stopped while moving ownership: money already moved and ownership may or may not have happened.
        if self:ownershipApplied(contract, ctx) then
            resumable = true
        else
            local payload = operation.payload or {}
            local moved = payload.moved or {}
            if not payload.reversed then
                if not self:reverseMoney(contract, ctx, moved) then
                    self.operations.update(key, {
                        status = 'failed', step = 'ownership', error = 'reversal_failed',
                        payload = { contractId = contractId, moved = moved, reversed = false },
                    })
                    self.audit:log(0, 'transfer_failed', {
                        reason = 'reversal_failed', referenceType = 'contract', referenceId = contractId,
                        before = { status = contract.status }, after = { reversed = false, error = 'reversal_failed' },
                    })
                    return { success = false, error = 'reversal_failed' }
                end
                self.audit:log(0, 'transfer_failed', {
                    reason = 'recovered_refund', referenceType = 'contract', referenceId = contractId,
                    before = { status = contract.status }, after = { reversed = true, error = 'recovered_refund' },
                })
                self.operations.update(key, { payload = { contractId = contractId, moved = moved, reversed = true } })
            end
            -- The payment is back at its origin and ownership never changed: a retry starts a fresh attempt.
        end
    end
    if not resumable then
        local valid, err, checked = self:validate(contract)
        if not valid then
            self.operations.update(key, { status = 'failed', step = 'validate', error = err })
            return { success = false, error = err }
        end
        ctx = checked
    end

    local moved = (operation.payload and operation.payload.moved) or {}
    if not resumable then
        -- Cleared so that finding this step without an outcome means the payment was interrupted.
        self.operations.update(key, { step = 'money', error = '' })
        local paid, moneyErr, movedNow = self:moveMoney(contract, ctx)
        if not paid then
            self.operations.update(key, { status = 'failed', step = 'money', error = moneyErr })
            return { success = false, error = moneyErr }
        end
        moved = movedNow
        self.operations.update(key, { step = 'ownership', payload = { contractId = contractId, moved = moved } })

        local owned, ownErr = self:moveOwnership(contract, ctx)
        if not owned then
            local reversed = self:reverseMoney(contract, ctx, moved)
            self.operations.update(key, {
                status = 'failed', step = 'ownership', error = ownErr,
                payload = { contractId = contractId, moved = moved, reversed = reversed },
            })
            self.audit:log(0, 'transfer_failed', {
                reason = ownErr, referenceType = 'contract', referenceId = contractId,
                before = { status = contract.status }, after = { reversed = reversed, error = ownErr },
            })
            return { success = false, error = ownErr }
        end
    end

    self.operations.update(key, { step = 'inventory' })
    local invOk, invErr = self:updateInventory(contract, ctx)
    if not invOk then
        self.operations.update(key, { status = 'failed', step = 'inventory', error = invErr })
        return { success = false, error = invErr }
    end

    self.operations.update(key, { step = 'finance' })
    self:moveFinance(contract, ctx, moved)

    self.operations.update(key, { step = 'contract' })
    local updated = self.contracts.transition(contractId, 'pending_signature', 'completed', { completedAt = now() })
    if not updated then
        local current = self.contracts.get(contractId)
        if not current or current.status ~= 'completed' then
            self.operations.update(key, { status = 'failed', step = 'contract', error = 'contract_conflict' })
            return { success = false, error = 'contract_conflict' }
        end
    end

    self.operations.update(key, { step = 'negotiation' })
    if contract.negotiationId then
        self.negotiations.transition(contract.negotiationId, { 'pending', 'negotiating', 'price_agreed', 'pending_signature' }, 'completed', {
            closedAt = now(), contractId = contractId,
        })
    end

    self.operations.update(key, { step = 'history' })
    self:recordHistory(contract, ctx, moved)

    local finalContract = self.contracts.get(contractId) or contract
    local resultData = self:result(finalContract)
    self.operations.update(key, { status = 'committed', step = 'done', result = resultData })
    self:announce(finalContract, src)
    return { success = true, data = resultData }
end

---Recovers operations left in progress by a restart. Refunds when ownership never moved, resumes later steps and
-- leaves an interrupted payment for administration.
---@return number recovered, number failed
function TransferService:recover()
    local recovered, failed = 0, 0
    for _, operation in ipairs(self.operations.listByStatus({ 'started' }, 100)) do
        local contractId = operation.payload and tonumber(operation.payload.contractId) or nil
        local contract = contractId and self.contracts.get(contractId) or nil
        if not contract then
            self.operations.update(operation.key, { status = 'failed', step = operation.step, error = 'contract_missing' })
            failed = failed + 1
        elseif contract.status == 'completed' then
            self.operations.update(operation.key, { status = 'committed', step = 'done', result = self:result(contract) })
            recovered = recovered + 1
        else
            local result = self:complete(0, contractId)
            if result.success then recovered = recovered + 1 else failed = failed + 1 end
        end
    end
    return recovered, failed
end
