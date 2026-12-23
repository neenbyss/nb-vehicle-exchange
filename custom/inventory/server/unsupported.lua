-- custom/inventory/server/unsupported.lua -- used when no supported inventory is active. The physical contract
-- item is optional: digital signing keeps working and every item operation answers with a clear error.
if Integrations.inventory == 'ox' then return end

Inventory = { name = Integrations.inventory, available = false, item = 'nb_contract' }

function Inventory.isReady() return false, 'inventory_unsupported' end
function Inventory.give() return false, 'inventory_unsupported' end
function Inventory.slots() return {} end
function Inventory.removeSlot() return false end
