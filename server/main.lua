-- server/main.lua - production wiring and boot.
App = App.compose({
    vehicle = VehicleRepository,
    dealer = DealerRepository,
    employee = EmployeeRepository,
    inventory = InventoryRepository,
    negotiation = NegotiationRepository,
    contract = ContractRepository,
    finance = FinanceRepository,
    audit = AuditRepository,
    operation = OperationRepository,
    catalogSource = CatalogSourceRepository,
})

local function log(level, message, ...)
    local text = select('#', ...) > 0 and message:format(...) or message
    if level == 'error' then lib.print.error(text)
    elseif level == 'warn' then lib.print.warn(text)
    else lib.print.info(text) end
end

local function broadcastExhibition()
    TriggerClientEvent(('nb-vehicle-exchange:client:exhibitionChanged'), -1)
end

local function trimRetention()
    local days = tonumber(Config.Transfer.history.retentionDays) or 0
    if days > 0 then
        AuditRepository.trimOlderThan(os.time() - days * 86400)
    end
end

CreateThread(function()
    ConfigValidator.assertValid(Config, ConfigSchema, true)
    local ok, reason = Migrations.await()
    if not ok then
        log('error', 'database schema is not ready: %s', tostring(reason))
        return
    end
    trimRetention()
    local recovered, failed = App.transfer:recover()
    if recovered > 0 or failed > 0 then
        log('warn', 'transfer recovery: %d resumed, %d closed', recovered, failed)
    end
    log('info', 'ready | framework=%s garage=%s billing=%s police=%s catalog=%s', Integrations.framework, Integrations.garage, Integrations.billing, Integrations.police, Integrations.catalog)
end)

CreateThread(function()
    Wait(5000)
    while true do
        Wait(60000)
        local ok, err = pcall(function()
            App.negotiation:expire()
            App.inventory:expireConsignments(os.time())
        end)
        if not ok then log('error', 'maintenance loop: %s', tostring(err)) end
    end
end)

AddEventHandler(('nb-vehicle-exchange:server:playerLoaded'), function(src)
    if not Config.Transfer.imports.onBoot then return end
    local identifier = Framework.getIdentifier(src)
    if not identifier then return end
    local ok, err = pcall(function()
        App.vehicle:importFromGarage(identifier, Framework.getName(src))
    end)
    if not ok then log('warn', 'garage import for player %s failed: %s', tostring(src), tostring(err)) end
end)

AddEventHandler(('nb-vehicle-exchange:server:dealerPublished'), function()
    broadcastExhibition()
end)

AddEventHandler(('nb-vehicle-exchange:server:dealerDisabled'), function()
    broadcastExhibition()
end)

AddEventHandler(('nb-vehicle-exchange:server:dealerInventoryChanged'), function()
    broadcastExhibition()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= cache.resource then return end
    log('info', 'stopping')
end)
