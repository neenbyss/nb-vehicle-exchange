-- server/services/contract.lua - creates the document snapshot for a negotiated deal, collects signatures and
-- delegates the actual transfer to TransferService.
ContractService = {}
ContractService.__index = ContractService

function ContractService.new(deps)
    return setmetatable({
        contracts = deps.contracts,
        vehicles = deps.vehicles,
        inventory = deps.inventory,
        dealers = deps.dealers,
        employees = deps.employees,
        negotiations = deps.negotiations,
        catalog = deps.catalog,
        transfer = deps.transfer,
        audit = deps.audit,
    }, ContractService)
end

local function now()
    return os.time()
end

---Internal fetch used when an agreement needs the stored row.
---@param contractId number
---@return table|nil
function ContractService:get(contractId)
    return self.contracts.get(contractId)
end

---@param contract table
---@param allowed boolean
---@return table copy
function ContractService:view(contract, allowed)
    local copy = {}
    for key, value in pairs(contract) do copy[key] = value end
    copy.requiredSignatures = ContractRules.requiredSignatures(contract.type)
    copy.signatureList = ContractRules.signatureList(contract)
    if not allowed then
        copy.commission = nil
        copy.commissionAmount = nil
        copy.commissionPending = nil
        copy.costBasis = nil
        copy.dealerRevenue = nil
    end
    return copy
end

---@param src number
---@param dealerId number|nil
---@param identifier string|nil
---@return boolean isAdmin, table|nil employee, table|nil settings
function ContractService:staffAccess(src, dealerId, identifier)
    local isAdmin = src and src > 0 and SafeEvent.Can(src, 'admin') or false
    if not dealerId or not identifier then return isAdmin, nil, nil end
    local employee = self.employees:getByDealerIdentifier(dealerId, identifier)
    local dealer = self.dealers.get(dealerId)
    local settings = dealer and DealerRules.settings(dealer.settings) or nil
    return isAdmin, employee, settings
end

---Creates the contract for an accepted negotiation and moves the negotiation to pending_signature.
---@param negotiation table
---@return table|nil contract, string|nil error
function ContractService:createForNegotiation(negotiation)
    local vehicle = self.vehicles.getById(negotiation.vehicleId)
    if not vehicle then return nil, 'vehicle_missing' end
    local dealer = negotiation.dealerId and self.dealers.get(negotiation.dealerId) or nil
    local settings = dealer and DealerRules.settings(dealer.settings) or nil
    local employee = negotiation.employeeId and self.employees:get(negotiation.employeeId) or nil
    local meta = negotiation.meta or {}
    local price = negotiation.currentPrice

    local paymentMethod = meta.paymentMethod or 'bank'
    if negotiation.type == 'dealer_purchase' then paymentMethod = 'society' end
    if negotiation.type == 'consignment' or negotiation.type == 'consignment_cancel' then paymentMethod = 'none' end
    if negotiation.type == 'player_sale' and paymentMethod ~= 'cash' then paymentMethod = 'bank' end
    if negotiation.type == 'dealer_sale' and paymentMethod ~= 'cash' then paymentMethod = 'bank' end

    local conditions = meta.conditions or {}
    local sellerIdentifier, sellerName = negotiation.sellerIdentifier, negotiation.sellerName
    local commission = nil
    local costBasis = nil
    local dealerRevenue = nil
    local ownerPayout = nil
    local distribution = nil

    if negotiation.type == 'dealer_sale' then
        local item = negotiation.inventoryId and self.inventory.get(negotiation.inventoryId) or nil
        if not item then return nil, 'inventory_missing' end
        costBasis = item.acquisitionPrice
        if item.source == 'consignment' then
            local consignment = item.consignment or {}
            sellerIdentifier, sellerName = consignment.ownerIdentifier, consignment.ownerName
            distribution = FinanceRules.consignmentSplit(price, consignment.commissionPercent or 0)
            ownerPayout, dealerRevenue = distribution.owner, distribution.dealer
            commission = FinanceRules.saleCommission(settings.commission, {
                price = distribution.dealer, acquisitionCost = 0,
                employeeIdentifier = negotiation.employeeIdentifier,
            })
        else
            dealerRevenue = price
            commission = FinanceRules.saleCommission(settings.commission, {
                price = price, acquisitionCost = item.acquisitionPrice,
                employeeIdentifier = negotiation.employeeIdentifier,
            })
        end
    elseif negotiation.type == 'dealer_purchase' then
        costBasis = price
        commission = FinanceRules.purchaseCommission(settings.commission, {
            price = price, employeeIdentifier = negotiation.employeeIdentifier,
        })
    end

    local year = tonumber(os.date('%Y', now())) or 1970
    local snapshot = ContractRules.buildSnapshot({
        number = '',
        type = negotiation.type,
        version = 1,
        issuedAt = now(),
        dealer = dealer and { id = dealer.id, name = dealer.name, society = dealer.society, logo = dealer.logo } or nil,
        employee = employee and { id = employee.id, identifier = employee.identifier, name = employee.name, role = employee.role } or nil,
        seller = sellerIdentifier and { identifier = sellerIdentifier, name = sellerName } or nil,
        buyer = (negotiation.buyerIdentifier or dealer) and {
            identifier = negotiation.buyerIdentifier or (dealer and ('dealer:' .. dealer.id)) or nil,
            name = negotiation.buyerName or (dealer and dealer.name) or nil,
        } or nil,
        vehicle = {
            id = vehicle.id, plate = vehicle.plate, model = vehicle.model,
            modelLabel = vehicle.modelLabel or self.catalog:label(vehicle.model), category = vehicle.category,
            color = vehicle.color, mileage = vehicle.mileage, engineHealth = vehicle.engineHealth,
            bodyHealth = vehicle.bodyHealth, vehicleRef = vehicle.vehicleRef,
        },
        price = price,
        paymentMethod = paymentMethod,
        channel = meta.channel or 'negotiated',
        commission = commission and { amount = commission.amount, ruleType = commission.ruleType, rate = commission.rate, pending = commission.pending, baseAmount = commission.baseAmount } or nil,
        conditions = conditions,
        distribution = distribution,
        notes = conditions.notes,
    })

    local expiresAt = now() + (Config.Business.negotiation.expiryMinutes or 1440) * 60
    local id = self.contracts.create({
        number = '', type = negotiation.type, status = 'pending_signature', version = 1,
        dealerId = negotiation.dealerId, dealerName = dealer and dealer.name or nil,
        vehicleId = vehicle.id, inventoryId = negotiation.inventoryId, negotiationId = negotiation.id,
        plate = vehicle.plate, model = vehicle.model, modelLabel = snapshot.vehicle.modelLabel, vehicleRef = vehicle.vehicleRef,
        sellerIdentifier = sellerIdentifier, sellerName = sellerName,
        buyerIdentifier = negotiation.buyerIdentifier or (dealer and ('dealer:' .. dealer.id)) or nil,
        buyerName = negotiation.buyerName or (dealer and dealer.name) or nil,
        employeeId = negotiation.employeeId, employeeIdentifier = negotiation.employeeIdentifier, employeeName = negotiation.employeeName,
        price = price, paymentMethod = paymentMethod, channel = meta.channel or 'negotiated',
        costBasis = costBasis, dealerRevenue = dealerRevenue, ownerPayout = ownerPayout,
        commissionAmount = commission and commission.amount or 0, commissionPending = commission and commission.pending or false,
        commission = commission, conditions = conditions, content = snapshot, signatures = {}, expiresAt = expiresAt,
    })
    if not id then return nil, 'contract_write_failed' end
    local number = ContractRules.number(id, year)
    snapshot.number = number
    self.contracts.setNumber(id, number)
    self.contracts.update(id, { content = snapshot })
    self.negotiations.update(negotiation.id, { contractId = id, status = 'pending_signature', expiresAt = expiresAt })
    return self.contracts.get(id), nil
end

---@param contract table
---@param src number
---@return string|nil role, string|nil error
function ContractService:roleFor(src, contract)
    local identifier = Framework.getIdentifier(src)
    if not identifier then return nil, 'invalid_player' end
    local function isPlayer(role, expected)
        if expected and identifier == expected then return role end
        return nil
    end
    if contract.type == 'player_sale' then
        local role = isPlayer('seller', contract.sellerIdentifier) or isPlayer('buyer', contract.buyerIdentifier)
        if role then return role, nil end
        return nil, 'forbidden'
    elseif contract.type == 'dealer_purchase' then
        if identifier == contract.sellerIdentifier then return 'seller', nil end
    elseif contract.type == 'dealer_sale' then
        if identifier == contract.buyerIdentifier then return 'buyer', nil end
    elseif contract.type == 'consignment' or contract.type == 'consignment_cancel' then
        if identifier == contract.sellerIdentifier then return 'owner', nil end
    end
    -- Only active staff of the dealership may confirm the business side; administrators do not sign in their name.
    if contract.dealerId then
        local employee = self.employees:getByDealerIdentifier(contract.dealerId, identifier)
        if employee then
            if employee.status ~= 'active' then return nil, 'employee_suspended' end
            local permission = 'manage_consignment'
            if contract.type == 'dealer_purchase' then permission = 'buy_vehicles' end
            if contract.type == 'dealer_sale' then permission = 'sell_vehicles' end
            if Rules.dealerCan(employee.role, permission, employee.permissions) then return 'dealer', nil end
            return nil, 'forbidden'
        end
    end
    return nil, 'forbidden'
end

---Signs the contract as the calling player (or the dealership employee). Completes the transfer when both signed.
-- While a physical copy is active the buyer must sign with the item: opts.physical is set only by ContractItemService.
---@param src number
---@param contractId number
local DEAD_DEAL = { cancelled = true, rejected = true, expired = true }

---A failed instant purchase cancels its deal but keeps the document pending for administration, so the
---parties must not be able to complete it later at the old price.
---@param contract table
---@return boolean
function ContractService:dealClosed(contract)
    local negotiation = contract.negotiationId and self.negotiations.get(contract.negotiationId) or nil
    return negotiation ~= nil and DEAD_DEAL[negotiation.status] == true
end

---@param opts? { physical?: boolean }
---@return table envelope
function ContractService:sign(src, contractId, opts)
    local contract = self.contracts.get(contractId)
    if not contract then return { success = false, error = 'contract_missing' } end

    local can, err = ContractRules.canSign(contract)
    if not can then return { success = false, error = err } end
    if self:dealClosed(contract) then return { success = false, error = 'contract_closed' } end
    local role, roleErr = self:roleFor(src, contract)
    if not role then return { success = false, error = roleErr or 'forbidden' } end
    if role == 'buyer' and (tonumber(contract.physicalContractId) or 0) > 0 and not (opts and opts.physical) then
        return { success = false, error = 'physical_contract_active' }
    end
    local identifier = Framework.getIdentifier(src)
    local name = Framework.getName(src) or identifier
    local signatures = ContractRules.withSignature(contract.signatures, role, { identifier = identifier, name = name, signedAt = now() })
    self.contracts.update(contract.id, { signatures = signatures })
    contract.signatures = signatures
    if ContractRules.isComplete(contract) then
        local result = self.transfer:complete(src, contract.id)
        if not result.success then
            -- The signature stays recorded; the contract remains pending until the transfer can complete.
            return { success = false, error = result.error }
        end
        local fresh = self.contracts.get(contract.id) or contract
        local isAdmin = SafeEvent.Can(src, 'admin')
        local _, employee = self:staffAccess(src, contract.dealerId, identifier)
        local includeCommission = isAdmin or (employee ~= nil and Rules.dealerCan(employee.role, 'view_finance', employee.permissions))
        return { success = true, data = { completed = true, contract = self:view(fresh, includeCommission), result = result.data } }
    end
    return { success = true, data = { completed = false, contract = self:view(contract, false) } }
end

---Completes a contract right away (used when a manager ends a consignment without the owner's signature).
---@param src number
---@param contractId number
---@return table envelope
function ContractService:completeNow(src, contractId)
    return self.transfer:complete(src, contractId)
end

---@param contractId number
---@param signatures table
function ContractService:recordSignatures(contractId, signatures)
    self.contracts.update(contractId, { signatures = signatures })
end

---Marks a pending contract as superseded when the price or conditions change.
---@param contractId number
---@return boolean
function ContractService:supersede(contractId)
    local contract = self.contracts.get(contractId)
    if not contract or contract.status ~= 'pending_signature' then return false end
    return self.contracts.transition(contractId, 'pending_signature', 'superseded')
end

---@param contractId number
---@return boolean
function ContractService:expire(contractId)
    local contract = self.contracts.get(contractId)
    if not contract or contract.status ~= 'pending_signature' then return false end
    return self.contracts.transition(contractId, 'pending_signature', 'expired')
end

---Cancels a pending contract (for example when the negotiation is cancelled).
---@param contractId number
---@return boolean
function ContractService:cancel(contractId)
    local contract = self.contracts.get(contractId)
    if not contract or contract.status ~= 'pending_signature' then return false end
    return self.contracts.transition(contractId, 'pending_signature', 'cancelled')
end

---@param contract table
---@param identifier string
---@return string|nil role
function ContractService:roleForIdentifier(contract, identifier)
    if contract.type == 'player_sale' then
        if identifier == contract.sellerIdentifier then return 'seller' end
        if identifier == contract.buyerIdentifier then return 'buyer' end
    elseif contract.type == 'dealer_purchase' then
        if identifier == contract.sellerIdentifier then return 'seller' end
    elseif contract.type == 'dealer_sale' then
        if identifier == contract.buyerIdentifier then return 'buyer' end
    elseif contract.type == 'consignment' or contract.type == 'consignment_cancel' then
        if identifier == contract.sellerIdentifier then return 'owner' end
    end
    return nil
end

---Contract detail for any authorized viewer.
---@param src number
---@param contractId number
---@return table envelope
function ContractService:getForViewer(src, contractId)
    local contract = self.contracts.get(contractId)
    if not contract then return { success = false, error = 'contract_missing' } end
    local identifier = Framework.getIdentifier(src)
    local isAdmin = SafeEvent.Can(src, 'admin')
    -- The owner of a consigned vehicle can read the sale made on their behalf without being a signing party.
    local participant = self:roleForIdentifier(contract, identifier) ~= nil
        or (identifier ~= nil and identifier == contract.sellerIdentifier)
    local employee = contract.dealerId and identifier and self.employees:getByDealerIdentifier(contract.dealerId, identifier) or nil
    local isStaff = employee ~= nil and (employee.status == 'active' or employee.status == 'suspended')
    if not isAdmin and not participant and not isStaff then return { success = false, error = 'forbidden' } end
    local includeCommission = isAdmin or (employee ~= nil and Rules.dealerCan(employee.role, 'view_finance', employee.permissions))
    local view = self:view(contract, includeCommission)
    -- Same rule that sign() enforces, so staff are offered the dealership signature they are allowed to give.
    view.myRole = self:roleFor(src, contract)
    local dealerAlreadySigned = view.myRole == 'dealer' and ContractRules.signatures(contract).dealer ~= nil
    view.canSign = contract.status == 'pending_signature' and view.myRole ~= nil and not dealerAlreadySigned
        and not self:dealClosed(contract)
    view.corrections = isAdmin and self.contracts.corrections(contract.id) or nil
    return { success = true, data = view }
end

---@param identifier string
---@return table[]
function ContractService:listMine(identifier)
    local list = {}
    for _, contract in ipairs(self.contracts.listForPlayer(identifier, 80)) do
        list[#list + 1] = self:view(contract, false)
    end
    return list
end

---@param dealerId number
---@param filters table
---@param includeCommission boolean
---@return table[]
function ContractService:listDealer(dealerId, filters, includeCommission)
    local list = {}
    for _, contract in ipairs(self.contracts.listForDealer(dealerId, filters)) do
        list[#list + 1] = self:view(contract, includeCommission)
    end
    return list
end

---@param filters table
---@return table[] contracts, number total
function ContractService:search(filters)
    local list, total = self.contracts.search(filters)
    local out = {}
    for i, contract in ipairs(list) do out[i] = self:view(contract, true) end
    return out, total
end

---Administrative correction. Keeps the previous state and the change in a separate log.
---@param src number
---@param contractId number
---@param changes table { notes?, paymentMethod? }
---@param reason string
---@return table envelope
function ContractService:correct(src, contractId, changes, reason)
    local contract = self.contracts.get(contractId)
    if not contract then return { success = false, error = 'contract_missing' } end
    if type(reason) ~= 'string' or #reason < 3 then return { success = false, error = 'reason_required' } end
    local before, after, update = {}, {}, {}
    if changes.notes ~= nil then
        if type(changes.notes) ~= 'string' or #changes.notes > 300 then return { success = false, error = 'invalid_payload' } end
        before.notes = contract.conditions and contract.conditions.notes or nil
        after.notes = changes.notes
        local conditions = {}
        for key, value in pairs(contract.conditions or {}) do conditions[key] = value end
        conditions.notes = changes.notes
        update.conditions = conditions
        local content = {}
        for key, value in pairs(contract.content or {}) do content[key] = value end
        content.notes = changes.notes
        content.conditions = conditions
        update.content = content
    end
    if changes.paymentMethod ~= nil then
        if not DealerRules.validPaymentMethod(changes.paymentMethod) and changes.paymentMethod ~= 'none' then
            return { success = false, error = 'invalid_payment_method' }
        end
        before.paymentMethod = contract.paymentMethod
        after.paymentMethod = changes.paymentMethod
        update.paymentMethod = changes.paymentMethod
        local content = update.content or {}
        if next(content) == nil then
            for key, value in pairs(contract.content or {}) do content[key] = value end
        end
        content.paymentMethod = changes.paymentMethod
        update.content = content
    end
    if next(update) == nil then return { success = false, error = 'invalid_payload' } end
    self.contracts.update(contractId, update)
    self.contracts.addCorrection({
        contractId = contractId, adminIdentifier = Framework.getIdentifier(src) or 'console',
        adminName = Framework.getName(src) or 'console', reason = reason, before = before, after = after,
    })
    self.audit:log(src, 'contract_correction', {
        reason = reason, before = before, after = after, referenceType = 'contract', referenceId = contractId,
    })
    if contract.vehicleId then
        self.vehicles.addEvent(contract.vehicleId, 'admin_correction', 'admin', {
            identifier = Framework.getIdentifier(src), name = Framework.getName(src),
        }, { contractId = contractId, before = before, after = after, reason = reason })
    end
    return { success = true, data = { contractId = contractId, before = before, after = after } }
end

---Expires pending contracts whose time ran out.
---@param nowTs number
---@return number expired
function ContractService:expirePending(nowTs)
    local count = 0
    for _, contract in ipairs(self.contracts.listExpiredPending(nowTs)) do
        if self:expire(contract.id) then
            count = count + 1
            if self.onContractExpired then self.onContractExpired(contract) end
        end
    end
    return count
end
