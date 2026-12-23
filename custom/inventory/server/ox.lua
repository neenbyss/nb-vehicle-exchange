-- custom/inventory/server/ox.lua -- ox_inventory adapter for the physical contract item. Vendor calls only; the
-- rules (who may issue, sign or void) live in services/contract_item.lua.
--
-- The item MUST exist in ox_inventory/data/items.lua (see docs/instalacion.md). ox_inventory only reads that file
-- at boot, so it cannot be injected at runtime: registering it from here depends on start order and is what made
-- the item "sometimes work".
if Integrations.inventory ~= 'ox' then return end

Inventory = { name = 'ox', available = true, item = 'nb_contract' }

local RESOURCE = 'ox_inventory'

local function call(fn)
    local ok, a, b = pcall(fn)
    if not ok then
        lib.print.error(('ox_inventory call failed: %s'):format(tostring(a)))
        return nil, 'inventory_error'
    end
    return a, b
end

---True when ox_inventory is running and knows the contract item.
---@return boolean ok, string|nil reason
function Inventory.isReady()
    if GetResourceState(RESOURCE) ~= 'started' then return false, 'inventory_error' end
    local def = call(function() return exports.ox_inventory:Items(Inventory.item) end)
    if not def then return false, 'item_not_registered' end
    return true, nil
end

---Gives one contract item with the given metadata.
---@param src number
---@param metadata table
---@return boolean ok, string|nil error
function Inventory.give(src, metadata)
    local ready, reason = Inventory.isReady()
    if not ready then return false, reason end
    local canCarry = call(function() return exports.ox_inventory:CanCarryItem(src, Inventory.item, 1) end)
    if not canCarry then return false, 'no_space' end
    local added, detail = call(function() return exports.ox_inventory:AddItem(src, Inventory.item, 1, metadata) end)
    if not added then
        lib.print.warn(('ox_inventory rechazo darle el item: src=%s motivo=%s'):format(tostring(src), tostring(detail)))
        return false, 'item_give_failed'
    end
    return true, nil
end

---All contract item slots of a player: { { slot = n, metadata = {...} } }.
---@param src number
---@return table[]
function Inventory.slots(src)
    local found = call(function() return exports.ox_inventory:Search(src, 'slots', Inventory.item) end)
    local list = {}
    for _, slot in pairs(found or {}) do
        if type(slot) == 'table' and slot.slot then
            list[#list + 1] = { slot = slot.slot, metadata = slot.metadata or {} }
        end
    end
    return list
end

---Removes the contract item that sits in a slot.
---@param src number
---@param slot number
---@return boolean
function Inventory.removeSlot(src, slot)
    local removed = call(function() return exports.ox_inventory:RemoveItem(src, Inventory.item, 1, nil, slot) end)
    return removed == true
end

-- ox_inventory fires this on the server after the player used the item: (inventoryId, itemName, slot, metadata).
-- For a player inventory the id is the server id.
AddEventHandler('ox_inventory:usedItem', function(inventoryId, itemName, slot, metadata)
    if itemName ~= Inventory.item then return end
    if Config.Debug then lib.print.info(('[contrato-item] el jugador uso el item: inventario=%s slot=%s'):format(tostring(inventoryId), tostring(slot))) end
    if type(Inventory.onUse) ~= 'function' then return end
    Inventory.onUse(tonumber(inventoryId) or 0, slot, type(metadata) == 'table' and metadata or {})
end)

-- Startup self-check: a missing item is the first thing to rule out when the contract never arrives.
CreateThread(function()
    for _ = 1, 60 do
        if GetResourceState(RESOURCE) == 'started' then break end
        Wait(1000)
    end
    Wait(1000)
    local ready, reason = Inventory.isReady()
    if ready then
        lib.print.info(('item del contrato "%s" encontrado en ox_inventory'):format(Inventory.item))
    else
        lib.print.error(('el item del contrato "%s" NO esta disponible (%s): anadelo a ox_inventory/data/items.lua, reinicia ox_inventory y mira docs/instalacion.md'):format(Inventory.item, tostring(reason)))
    end
end)
