local function register(key, opts, handler)
    local name = Config.Commands[key]
    if not name or name == '' then return end
    lib.addCommand(name, {
        help = L(('commands.%s.help'):format(key)),
        params = opts.params,
        restricted = opts.restricted,
    }, handler)
end

local function openView(src, view)
    if src == 0 then return end
    TriggerClientEvent('nb-vehicle-exchange:client:openPanel', src, view)
end

register('panel', {}, function(src)
    openView(src, 'player')
end)

register('dealer', {}, function(src)
    openView(src, 'dealer')
end)

register('admin', { restricted = Config.Permissions.commandPrincipal }, function(src)
    if not SafeEvent.Can(src, 'admin') then
        return Notify.send(src, 'errors.forbidden', nil, 'error')
    end
    openView(src, 'admin')
end)

register('creator', { restricted = Config.Permissions.commandPrincipal }, function(src)
    if not SafeEvent.Can(src, 'admin') then
        return Notify.send(src, 'errors.forbidden', nil, 'error')
    end
    openView(src, 'creator')
end)

register('status', { restricted = Config.Permissions.commandPrincipal }, function()
    local ok, reason = Migrations.await()
    local dealers = #App.db.dealer.listAll()
    local operations = #App.db.operation.listByStatus({ 'failed', 'started' }, 50)
    lib.print.info(L('commands.status.output', {
        framework = Integrations.framework,
        garage = Integrations.garage,
        billing = Integrations.billing,
        police = Integrations.police,
        catalog = Integrations.catalog,
        migrations = ok and tostring(reason) or 'failed',
        dealers = dealers,
        operations = operations,
    }))
end)
