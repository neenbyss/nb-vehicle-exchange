-- custom/inventory/server/ox.lua -- ox_inventory adapter for contract items.
-- Registers the 'nb_contract' item definition so ox_inventory recognizes it.
-- When a player uses the item ox_inventory fires 'ox_inventory:usedItem' which we catch.
Inventory = Inventory or {}

if Integrations.inventory ~= 'ox' then return end

---Contract item name used in ox_inventory.
-- @type string
InventoryContract = 'nb_contract'

---Register the contract item definition so ox_inventory knows about it.
-- ox_inventory fires 'ox_inventory:itemList' with the ItemList table on boot.
-- We inject our item into the same table so AddItem accepts it.
AddEventHandler('ox_inventory:itemList', function(items)
    if items['nb_contract'] then return end  -- already registered
    items['nb_contract'] = {
        label = 'Contrato de compraventa',
        stack = false,
        close = true,
        unique = true,
        describe = true,
        weight = 0,
    }
end)

---Generates a physical contract item for a pending negotiation's seller.
-- Gives the item to src; marks the contract with a unique ID so the digital
-- panel can detect that a physical copy exists.
-- @param src number player server id
-- @param negotiationId number
-- @return { success: boolean, contractId?: number, error?: string }
function Inventory.generateContractItem(src, negotiationId)
    src = tonumber(src) or 0
    negotiationId = tonumber(negotiationId) or 0

    -- Validate the negotiation exists and is accepted.
    local negotiation = NegotiationRepository.get(negotiationId)
    if not negotiation or negotiation.status ~= 'accepted' then
        return { success = false, error = 'negotiation_not_accepted' }
    end

    -- Create the contract record first.
    local contract, err = App.contract:createForNegotiation(negotiation)
    if not contract then return { success = false, error = err or 'contract_create_failed' } end

    -- Build a unique id that also serves as the DB key.
    local itemId = ('ve_contract_%d_%d'):format(os.time(), math.random(100000, 999999))

    -- Mark the contract so the digital panel knows a physical copy exists.
    ContractRepository.update(contract.id, {
        physical_contract_id = 0,  -- placeholder: the itemId is the real key
    })

    -- Store the mapping server-side so we can look it up by itemId.
    _G['nb_contract_' .. itemId] = {
        contractId = contract.id,
        itemId = itemId,
        buyerIdentifier = contract.buyerIdentifier or '',
        createdAt = os.time(),
    }

    -- Give the item to the seller using AddItem.
    local ok = exports.ox_inventory:AddItem(src, InventoryContract, 1, {
        contractId = contract.id,
        negotiationId = negotiation.id,
        type = contract.type,
        buyerIdentifier = contract.buyerIdentifier or '',
        buyerName = contract.buyerName or '',
        price = contract.price or 0,
        plate = contract.plate or '',
        model = contract.modelLabel or '',
        contractItemId = itemId,
    })
    if not ok then
        return { success = false, error = 'item_give_failed' }
    end

    return { success = true, contractId = contract.id, contractItemId = itemId }
end

---Checks whether a physical contract item still exists in any player's
-- inventory by its contractItemId metadata.
-- @param itemId string
-- @return boolean
function Inventory.contractItemExists(itemId)
    itemId = itemId or ''
    if itemId == '' or not _G['nb_contract_' .. itemId] then
        return false
    end

    -- Iterate all players and check their inventory.
    for _, src in ipairs(GetPlayers()) do
        src = tonumber(src) or 0
        local items = exports.ox_inventory:GetInventoryItem(src, InventoryContract)
        if items then
            for _, slot in ipairs(items) do
                if type(slot) == 'table' and slot.metadata and slot.metadata.contractItemId == itemId then
                    return true
                end
            end
        end
    end

    -- Not found in any inventory -- mark as consumed.
    _G['nb_contract_' .. itemId] = { consumed = true }
    return false
end

---Removes a physical contract item from a player's inventory after the
-- transfer completes.
-- @param src number player server id
-- @param itemId string the unique contract item id
-- @return boolean
function Inventory.removeContractItem(src, itemId)
    src = tonumber(src) or 0
    itemId = itemId or ''
    return exports.ox_inventory:RemoveItem(src, InventoryContract, 1, { contractItemId = itemId }) == true
end

---Handles the "Use" action on a physical contract item.
-- ox_inventory fires this event when the player right-clicks the item
-- and selects "Use" from the context menu.
-- Signature: (inventoryId, itemName, slot, metadata)
-- source is preserved from the RegisterNetEvent handler scope.
AddEventHandler('ox_inventory:usedItem', function(invId, itemName, slot, metadata)
    if itemName ~= InventoryContract then return end

    local contractId = tonumber(metadata and metadata.contractId) or 0
    if contractId <= 0 then return end

    local contract = ContractRepository.get(contractId)
    if not contract then return end

    -- source is the player's server id (from usedItemInternal handler scope).
    local identifier = Framework.getIdentifier(source)
    if contract.buyerIdentifier ~= identifier then return end

    -- Check the contract is still pending.
    if contract.status ~= 'pending_signature' then return end

    -- Check if the item still exists (anti-dupe).
    if not Inventory.contractItemExists(metadata.contractItemId) then return end

    -- Valid: tell the client to open the sign panel.
    TriggerClientEvent(('nb-vehicle-exchange:client:openSignPanel'):format(cache.resource), source, {
        contractId = contractId,
        item = { name = itemName, slot = slot, metadata = metadata },
    })
end)