-- server/domain/contract_rules.lua - pure contract document rules: numbering, snapshots and signatures.
ContractRules = {}

ContractRules.REQUIRED_SIGNATURES = {
    player_sale = { 'seller', 'buyer' },
    dealer_purchase = { 'seller', 'dealer' },
    dealer_sale = { 'buyer', 'dealer' },
    consignment = { 'owner', 'dealer' },
    consignment_cancel = { 'owner', 'dealer' },
}

---Document number shown to players: VE-<year>-<6 digits>.
---@param id number
---@param year number
---@return string
function ContractRules.number(id, year)
    return ('VE-%d-%06d'):format(tonumber(year) or 0, tonumber(id) or 0)
end

---@param contractType string
---@return string[] roles
function ContractRules.requiredSignatures(contractType)
    return ContractRules.REQUIRED_SIGNATURES[contractType] or {}
end

---Returns which signature role a participant holds in a contract.
---@param contractType string
---@param side string 'seller'|'buyer'|'dealer'|'owner'
---@return string|nil role
function ContractRules.roleForSide(contractType, side)
    if contractType == 'player_sale' then
        if side == 'seller' then return 'seller' end
        if side == 'buyer' then return 'buyer' end
    elseif contractType == 'dealer_purchase' then
        if side == 'seller' then return 'seller' end
        if side == 'dealer' then return 'dealer' end
    elseif contractType == 'dealer_sale' then
        if side == 'buyer' then return 'buyer' end
        if side == 'dealer' then return 'dealer' end
    elseif contractType == 'consignment' or contractType == 'consignment_cancel' then
        if side == 'seller' or side == 'owner' then return 'owner' end
        if side == 'dealer' then return 'dealer' end
    end
    return nil
end

---@param contract table
---@return table signatures map role -> { identifier, name, signedAt }
function ContractRules.signatures(contract)
    if type(contract.signatures) == 'table' then return contract.signatures end
    return {}
end

---@param contract table
---@return boolean
function ContractRules.isComplete(contract)
    local signatures = ContractRules.signatures(contract)
    for _, role in ipairs(ContractRules.requiredSignatures(contract.type)) do
        if not signatures[role] then return false end
    end
    return #ContractRules.requiredSignatures(contract.type) > 0
end

---Adds a signature; re-signing the same role replaces the previous confirmation time.
---@param signatures table|nil
---@param role string
---@param signer { identifier: string, name: string, signedAt: number }
---@return table copy
function ContractRules.withSignature(signatures, role, signer)
    local copy = {}
    for key, value in pairs(signatures or {}) do copy[key] = value end
    copy[role] = { identifier = signer.identifier, name = signer.name, signedAt = signer.signedAt }
    return copy
end

---Returns a new signature map without the roles that must sign again after a change of conditions.
---@param signatures table|nil
---@param keepRoles string[]|nil roles that remain valid (for example only the side that requested the change)
---@return table
function ContractRules.resetSignatures(signatures, keepRoles)
    local keep = {}
    for _, role in ipairs(keepRoles or {}) do keep[role] = true end
    local copy = {}
    for role, value in pairs(signatures or {}) do
        if keep[role] then copy[role] = value end
    end
    return copy
end

---Builds the immutable document snapshot stored with the contract.
---@param input table
---@return table content
function ContractRules.buildSnapshot(input)
    local content = {
        number = input.number,
        type = input.type,
        version = input.version or 1,
        issuedAt = input.issuedAt,
        dealer = input.dealer and {
            id = input.dealer.id,
            name = input.dealer.name,
            society = input.dealer.society,
            logo = input.dealer.logo,
        } or nil,
        employee = input.employee and {
            id = input.employee.id,
            identifier = input.employee.identifier,
            name = input.employee.name,
            role = input.employee.role,
        } or nil,
        seller = input.seller and {
            identifier = input.seller.identifier,
            name = input.seller.name,
        } or nil,
        buyer = input.buyer and {
            identifier = input.buyer.identifier,
            name = input.buyer.name,
        } or nil,
        vehicle = {
            id = input.vehicle and input.vehicle.id or nil,
            plate = input.vehicle and input.vehicle.plate or nil,
            model = input.vehicle and input.vehicle.model or nil,
            modelLabel = input.vehicle and input.vehicle.modelLabel or nil,
            category = input.vehicle and input.vehicle.category or nil,
            color = input.vehicle and input.vehicle.color or nil,
            mileage = input.vehicle and input.vehicle.mileage or nil,
            engineHealth = input.vehicle and input.vehicle.engineHealth or nil,
            bodyHealth = input.vehicle and input.vehicle.bodyHealth or nil,
            vehicleRef = input.vehicle and input.vehicle.vehicleRef or nil,
        },
        price = input.price,
        paymentMethod = input.paymentMethod,
        channel = input.channel or 'negotiated',
        commission = input.commission,
        conditions = input.conditions or {},
        distribution = input.distribution,
        notes = input.notes,
    }
    return content
end

---Validates that a contract is still the current version and open for signatures.
---@param contract table
---@return boolean ok, string|nil error
function ContractRules.canSign(contract)
    if contract.status ~= 'pending_signature' then return false, 'contract_closed' end
    if contract.expiresAt and tonumber(contract.expiresAt) > 0 and os.time() > tonumber(contract.expiresAt) then
        return false, 'contract_expired'
    end
    return true, nil
end

---Summary of who signed, for notifications and the document view.
---@param contract table
---@return { role: string, identifier: string, name: string, signedAt: number }[]
function ContractRules.signatureList(contract)
    local signatures = ContractRules.signatures(contract)
    local list = {}
    for _, role in ipairs(ContractRules.requiredSignatures(contract.type)) do
        local entry = signatures[role]
        if entry then
            list[#list + 1] = { role = role, identifier = entry.identifier, name = entry.name, signedAt = entry.signedAt }
        end
    end
    return list
end
