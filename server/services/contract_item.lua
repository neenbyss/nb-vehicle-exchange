-- server/services/contract_item.lua - physical copy of a pending contract.
--
-- The seller issues the item, it lands in the buyer's inventory, and the buyer signs by using it. The truth lives in the
-- database: contracts.physical_contract_id holds the serial of the only valid copy (0/nil = none). Voiding or
-- reissuing just changes that number, so a lost, duplicated or stale item can never sign anything.
ContractItemService = {}
ContractItemService.__index = ContractItemService

-- Every step is logged: failures always (warn), the rest only with Config.Debug.
local function trace(step, fields)
    if not Config.Debug then return end
    lib.print.info(('[contrato-item] %s %s'):format(step, json.encode(fields or {})))
end

function ContractItemService.new(deps)
    local self = setmetatable({
        contracts = deps.contracts,
        contract = deps.contract,
    }, ContractItemService)
    -- The adapter calls back here when the player uses the item.
    Inventory.onUse = function(src, slot, metadata) self:onUsed(src, slot, metadata) end
    trace('ready', { inventory = Inventory.name, available = Inventory.available })
    return self
end

local function failure(step, fields, code)
    fields = fields or {}
    fields.error = code
    lib.print.warn(('[contrato-item] fallo en %s: %s'):format(step, json.encode(fields)))
    return { success = false, error = code }
end

local function serialOf(contract)
    local serial = tonumber(contract and contract.physicalContractId) or 0
    return serial > 0 and serial or nil
end

local function newSerial()
    return math.random(100000, 2147483647)
end

---Finds the slot holding the valid copy of this contract in the player's inventory.
local function findValid(src, contract)
    local serial = serialOf(contract)
    if not serial then return nil end
    for _, entry in ipairs(Inventory.slots(src)) do
        local meta = entry.metadata
        if tonumber(meta.contractId) == contract.id and tonumber(meta.serial) == serial then
            return entry
        end
    end
    return nil
end

---Removes every copy of this contract (valid or stale) from the player's inventory.
local function purge(src, contractId)
    local removed = 0
    for _, entry in ipairs(Inventory.slots(src)) do
        if tonumber(entry.metadata.contractId) == contractId and Inventory.removeSlot(src, entry.slot) then
            removed = removed + 1
        end
    end
    return removed
end

---Issues (or reissues) the physical copy and hands it to the buyer.
---@param src number
---@param contractId number
---@return table envelope
function ContractItemService:generate(src, contractId)
    trace('generate', { src = src, contractId = contractId })
    if not Inventory.available then return failure('generate', { src = src, contractId = contractId }, 'inventory_unsupported') end

    local identifier = Framework.getIdentifier(src)
    if not identifier then return failure('generate', { src = src }, 'invalid_player') end

    local contract = self.contracts.get(contractId)
    if not contract then return failure('generate', { src = src, contractId = contractId }, 'contract_missing') end
    if contract.type ~= 'player_sale' then return failure('generate', { contractId = contractId, type = contract.type }, 'physical_not_allowed') end
    if contract.sellerIdentifier ~= identifier then return failure('generate', { src = src, contractId = contractId }, 'not_seller') end
    if contract.status ~= 'pending_signature' then return failure('generate', { contractId = contractId, status = contract.status }, 'contract_closed') end
    if not contract.buyerIdentifier then return failure('generate', { contractId = contractId }, 'invalid_buyer') end

    -- The copy goes straight to the buyer, who must be online. A reissue voids the previous copy first, in both
    -- inventories, so nobody holds two and the seller keeps none.
    local buyerSrc = tonumber(Framework.getSourceFromIdentifier(contract.buyerIdentifier))
    if not buyerSrc or buyerSrc <= 0 then return failure('generate', { contractId = contractId, buyer = contract.buyerIdentifier }, 'buyer_offline') end
    local stale = purge(src, contract.id) + purge(buyerSrc, contract.id)
    local serial = newSerial()
    local ok, err = Inventory.give(buyerSrc, {
        contractId = contract.id,
        serial = serial,
        description = ('%s | %s | %s'):format(contract.number or '', contract.plate or '', contract.modelLabel or contract.model or ''),
        number = contract.number,
        plate = contract.plate,
        model = contract.modelLabel or contract.model,
        price = contract.price,
        seller = contract.sellerName,
        buyer = contract.buyerName,
    })
    if not ok then return failure('generate', { src = src, buyerSrc = buyerSrc, contractId = contractId, stale = stale }, err or 'item_give_failed') end

    if ContractRepository.update(contract.id, { physical_contract_id = serial }) == nil then
        purge(buyerSrc, contract.id)
        return failure('generate', { contractId = contractId }, 'contract_write_failed')
    end
    lib.print.info(('[contrato-item] contrato %d entregado: serie=%d vendedor=%s comprador=%s (src %d) reemitido=%s'):format(contract.id, serial, identifier, contract.buyerIdentifier, buyerSrc, tostring(stale > 0)))
    return { success = true, data = { contractId = contract.id } }
end

---The buyer signs with the item.
---@param src number
---@param contractId number
---@return table envelope
function ContractItemService:use(src, contractId)
    trace('use', { src = src, contractId = contractId })
    local contract = self.contracts.get(contractId)
    if not contract then return failure('use', { src = src, contractId = contractId }, 'contract_missing') end
    if contract.status ~= 'pending_signature' then return failure('use', { contractId = contractId, status = contract.status }, 'contract_closed') end
    if Framework.getIdentifier(src) ~= contract.buyerIdentifier then return failure('use', { src = src, contractId = contractId }, 'forbidden') end

    local entry = findValid(src, contract)
    if not entry then return failure('use', { src = src, contractId = contractId, serial = serialOf(contract) }, 'no_item') end

    local result = self.contract:sign(src, contract.id, { physical = true })
    if result.success then
        Inventory.removeSlot(src, entry.slot)
        ContractRepository.update(contract.id, { physical_contract_id = 0 })
        lib.print.info(('[contrato-item] contrato %d firmado con el item por src=%d'):format(contract.id, src))
    else
        failure('use', { src = src, contractId = contractId }, result.error or 'unknown')
    end
    return result
end

---Voids the physical copy; the digital panel works again. Seller, buyer or admin.
---@param src number
---@param contractId number
---@return table envelope
function ContractItemService:cancel(src, contractId)
    trace('cancel', { src = src, contractId = contractId })
    local identifier = Framework.getIdentifier(src)
    if not identifier then return failure('cancel', { src = src }, 'invalid_player') end
    local contract = self.contracts.get(contractId)
    if not contract then return failure('cancel', { src = src, contractId = contractId }, 'contract_missing') end
    if contract.sellerIdentifier ~= identifier and contract.buyerIdentifier ~= identifier and not SafeEvent.Can(src, 'admin') then
        return failure('cancel', { src = src, contractId = contractId }, 'forbidden')
    end
    ContractRepository.update(contract.id, { physical_contract_id = 0 })
    local removed = Inventory.available and purge(src, contract.id) or 0
    lib.print.info(('[contrato-item] copia fisica del contrato %d anulada por src=%d (retiradas=%d)'):format(contract.id, src, removed))
    return { success = true }
end

---The player used the item in the inventory: open the sign panel if the copy is the valid one.
---@param src number
---@param slot number
---@param metadata table
function ContractItemService:onUsed(src, slot, metadata)
    trace('onUsed', { src = src, slot = slot, metadata = metadata })
    local contractId = tonumber(metadata.contractId) or 0
    local contract = contractId > 0 and self.contracts.get(contractId) or nil
    if not contract or contract.status ~= 'pending_signature' then
        Notify.send(src, 'errors.contract_closed', {}, 'error')
        return failure('onUsed', { src = src, contractId = contractId }, 'contract_closed')
    end
    if Framework.getIdentifier(src) ~= contract.buyerIdentifier then
        Notify.send(src, 'errors.forbidden', {}, 'error')
        return failure('onUsed', { src = src, contractId = contractId }, 'forbidden')
    end
    if serialOf(contract) ~= tonumber(metadata.serial) then
        Notify.send(src, 'errors.item_void', {}, 'error')
        return failure('onUsed', { src = src, contractId = contractId, serial = metadata.serial }, 'item_void')
    end
    TriggerClientEvent('nb-vehicle-exchange:client:openSignPanel', src, { contractId = contract.id })
end
