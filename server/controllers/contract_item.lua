-- server/controllers/contract_item.lua — physical contract item operations: generate, use, cancel.

-- Field validators.
local ID = { type = 'integer', required = true, min = 1 }

---Generate a physical contract item from an accepted negotiation.
-- The seller creates the item so they can hand it to the buyer.
RpcRouter.operation('contractItemGenerate', {
    permission = false,
    rateLimit = { maxRequests = 5, windowMs = 10000 },
    handler = function(src, payload)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end

        if not payload or payload.negotiationId == nil then return { success = false, error = 'invalid_payload' } end
        local negotiationId = tonumber(payload.negotiationId) or 0
        if negotiationId <= 0 then return { success = false, error = 'invalid_payload' } end

        local negotiation = NegotiationRepository.get(negotiationId)
        if not negotiation then return { success = false, error = 'negotiation_missing' } end

        -- The seller must be the one generating.
        if negotiation.sellerIdentifier ~= identifier then
            return { success = false, error = 'not_seller' }
        end

        -- Do not allow generating if a contract already exists for this negotiation.
        if negotiation.contractId then
            return { success = false, error = 'contract_exists' }
        end

        return Inventory.generateContractItem(src, negotiationId)
    end,
})

---Player uses a physical contract item to sign the contract.
-- When both signatures are present the transfer completes automatically.
RpcRouter.operation('contractItemUse', {
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src, payload)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end

        -- Find the contract item in the player's inventory.
        local items = exports.ox_inventory:GetInventoryItem(src, InventoryContract) or {}
        if not items or #items == 0 then return { success = false, error = 'no_item' } end

        local slot = items[1]
        if type(slot) ~= 'table' or not slot.metadata then return { success = false, error = 'no_item' } end

        local meta = slot.metadata or {}
        local contractId = tonumber(meta.contractId) or 0
        if contractId <= 0 then return { success = false, error = 'invalid_item' } end

        local contract = ContractRepository.get(contractId)
        if not contract then return { success = false, error = 'contract_missing' } end

        -- The buyer must match the identifier in the contract.
        if contract.buyerIdentifier ~= identifier then return { success = false, error = 'forbidden' } end

        -- Check the contract is still pending.
        if contract.status ~= 'pending_signature' then return { success = false, error = 'contract_closed' } end

        -- Sign the contract (same flow as digital signing).
        local result = ContractService:sign(src, contractId)

        -- Remove the physical contract item after successful signing.
        -- The item is consumed even if the transfer is pending.
        if result.success then
            exports.ox_inventory:RemoveItem(src, InventoryContract, 1, meta)
        end

        return result
    end,
})

---Cancels a physical contract item. Either party can call this.
-- Destroys the item and expires the contract.
RpcRouter.operation('contractItemCancel', {
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src)
        local identifier = Framework.getIdentifier(src)
        if not identifier then return { success = false, error = 'invalid_player' } end

        -- Find the contract item in the player's inventory.
        local items = exports.ox_inventory:GetInventoryItem(src, InventoryContract) or {}
        if not items or #items == 0 then return { success = false, error = 'no_item' } end

        local slot = items[1]
        if type(slot) ~= 'table' or not slot.metadata then return { success = false, error = 'no_item' } end

        local meta = slot.metadata or {}
        local contractId = tonumber(meta.contractId) or 0
        if contractId <= 0 then return { success = false, error = 'invalid_item' } end

        local contract = ContractRepository.get(contractId)
        if not contract then
            -- Item is stale; remove it.
            exports.ox_inventory:RemoveItem(src, InventoryContract, 1, meta)
            return { success = false, error = 'contract_missing' }
        end

        -- Only participants can cancel: seller, buyer, or admin.
        local isAdmin = SafeEvent.Can(src, 'admin')
        if not isAdmin and contract.sellerIdentifier ~= identifier and contract.buyerIdentifier ~= identifier then
            return { success = false, error = 'forbidden' }
        end

        -- Remove the item.
        exports.ox_inventory:RemoveItem(src, InventoryContract, 1, meta)

        -- Expire the contract if still pending.
        if contract.status == 'pending_signature' then
            ContractService:expire(contractId)
        end

        return { success = true }
    end,
})