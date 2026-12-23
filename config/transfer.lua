-- config/transfer.lua - transfer rules, distances, payment methods, garages and retention.
Config.Transfer = {
    paymentMethods = { 'bank', 'cash' },  -- [EDIT] methods allowed between players; dealerships always use the business account
    defaultPaymentMethod = 'bank',        -- [EDIT]
    slotLimit = 0,                        -- [EDIT] max vehicles per player used by 'require_slot'; 0 disables the check
    playerDistance = 3.0,                 -- [EDIT] metres to start an offer with a nearby player
    dealerDistance = 4.0,                 -- [EDIT] metres to attend a player at a dealership
    showroomDistance = 12.0,              -- [EDIT] metres to read a showroom vehicle
    vehicleDistance = 25.0,               -- [EDIT] metres to require the physical vehicle during a transfer
    requireNearVehicle = false,           -- [EDIT] true: seller must be near the physical vehicle to complete a sale
    evictPhysicalVehicle = true,          -- [EDIT] true: the seller's physical vehicle is removed after the sale
    noSlotBehavior = 'temporary_depot',   -- [EDIT] 'require_slot' | 'temporary_depot' | 'commercial_garage'
    defaultGarage = 'pillboxgarage',      -- [EDIT] garage assigned to a delivered vehicle when the buyer has a free slot
    depotGarage = 'impound',              -- [EDIT] garage name used for 'temporary_depot' and 'commercial_garage'
    keys = {
        handover = true,                  -- [EDIT] call the keys hook when ownership changes
        revokeOld = true,                 -- [EDIT] call the revoke hook for the previous owner
    },
    history = {
        keepForever = true,               -- [EDIT] vehicle history is never trimmed
        retentionDays = 0,                -- [ADV] 0 keeps forever; otherwise old audit rows beyond this are trimmed on boot
        publicTransfers = true,           -- [EDIT] public lookup shows how many ownership changes a vehicle had
        publicOwnerNames = false,         -- [EDIT] public lookup shows the current owner name
    },
    imports = {
        autoRegisterOnOpen = true,        -- [EDIT] register a player's garage vehicles when they open the panel
        onBoot = false,                   -- [EDIT] scan every online player's garage on resource start
    },
}
