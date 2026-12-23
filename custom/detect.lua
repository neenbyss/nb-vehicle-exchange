-- custom/detect.lua - shared. Resolves which adapter files activate. Every adapter file returns early
-- unless its id matches Integrations.<kind>, so exactly one provider per kind is live.
Integrations = {}

local function isRunning(resource)
    if type(resource) ~= 'string' or resource == '' then return false end
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

local function resolve(kind, candidates, fallback)
    local choice = Config.Integrations and Config.Integrations[kind] or 'auto'
    if choice ~= 'auto' then return choice end

    for _, candidate in ipairs(candidates) do
        if isRunning(candidate[1]) then return candidate[2] end
    end
    return fallback
end

-- qbx_core ships a qb-core compatibility layer, so it must be checked before qb-core.
Integrations.framework = resolve('framework', {
    { 'qbx_core', 'qbx' },
    { 'qb-core', 'qb' },
    { 'es_extended', 'esx' },
}, 'standalone')

Integrations.inventory = resolve('inventory', {
    { 'ox_inventory', 'ox' },
    { 'qs-inventory', 'qs' },
    { 'qb-inventory', 'qb' },
}, 'standalone')

Integrations.target = resolve('target', {
    { 'ox_target', 'ox_target' },
    { 'qb-target', 'qb-target' },
}, 'none')

Integrations.garage = resolve('garage', {
    { 'qbx_core', 'qbx_qb' },
    { 'qb-core', 'qbx_qb' },
    { 'es_extended', 'esx' },
}, 'registry')

Integrations.billing = resolve('billing', {
    { 'qb-management', 'qb-management' },
    { 'esx_addonaccount', 'esx_addonaccount' },
}, 'ledger')

Integrations.police = resolve('police', {
    { 'nb-police-creator', 'nb-police-creator' },
}, 'none')

Integrations.catalog = resolve('catalog', {
    { 'nb-carmanager', 'nb-carmanager' },
}, 'none')

Integrations.externalGarage = (Config.Integrations and Config.Integrations.garageResource) or ''

if IsDuplicityVersion() then
    CreateThread(function()
        lib.print.info(('framework=%s target=%s garage=%s billing=%s police=%s catalog=%s'):format(
            Integrations.framework, Integrations.target, Integrations.garage, Integrations.billing,
            Integrations.police, Integrations.catalog))
    end)
end
