fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'nb-vehicle-exchange'
author 'Kamerr x Neenbyss'
version '1.0.0'
description 'Neenbyss Vehicle Exchange - used vehicle marketplace, dealerships, digital contracts and vehicle history'

dependencies {
    'ox_lib',
    'oxmysql',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config/config.lua',
    'config/business.lua',
    'config/valuation.lua',
    'config/transfer.lua',
    'shared/locale.lua',
    'shared/validate.lua',
    'shared/config_schema.lua',
    'shared/rpc.lua',
    'custom/detect.lua',
    'shared/rules.lua',
}

client_scripts {
    'custom/framework/client/*.lua',
    'custom/target/client/*.lua',
    'custom/notify/client.lua',
    'custom/hooks/client.lua',
    'client/lifecycle.lua',
    'client/modules/exhibition.lua',
    'client/modules/interaction.lua',
    'client/modules/creator.lua',
    'client/modules/nui.lua',
    'client/commands.lua',
    'client/exports.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config/server.lua',
    'custom/framework/server/*.lua',
    'custom/notify/server.lua',
    'custom/hooks/server.lua',
    'custom/garage/server/*.lua',
    'custom/billing/server/*.lua',
    'custom/inventory/server/*.lua',
    'server/db/helpers.lua',
    'server/db/migrations.lua',
    'server/db/vehicle.lua',
    'server/db/dealer.lua',
    'server/db/employee.lua',
    'server/db/inventory.lua',
    'server/db/negotiation.lua',
    'server/db/contract.lua',
    'server/db/finance.lua',
    'server/db/audit.lua',
    'server/db/operation.lua',
    'server/db/catalog_source.lua',
    'server/domain/finance_rules.lua',
    'server/domain/valuation_rules.lua',
    'server/domain/negotiation_rules.lua',
    'server/domain/contract_rules.lua',
    'server/domain/dealer_rules.lua',
    'server/domain/vehicle_rules.lua',
    'server/security/safe_event.lua',
    'server/services/audit.lua',
    'server/services/catalog.lua',
    'server/services/valuation.lua',
    'server/services/vehicle.lua',
    'server/services/employee.lua',
    'server/services/finance.lua',
    'server/services/transfer.lua',
    'server/services/contract.lua',
    'server/services/contract_item.lua',
    'server/services/dealer.lua',
    'server/services/inventory.lua',
    'server/services/negotiation.lua',
    'server/services/stats.lua',
    'server/services/auto_sale.lua',
    'server/services/admin.lua',
    'server/controllers/router.lua',
    'server/controllers/player.lua',
    'server/controllers/dealer.lua',
    'server/controllers/admin.lua',
    'server/controllers/creator.lua',
    'server/controllers/contract_item.lua',
    'server/events.lua',
    'server/commands.lua',
    'server/exports.lua',
    'server/composition.lua',
    'server/main.lua',
}

ui_page 'ui/dist/index.html'

files {
    'locales/*.json',
    'ui/dist/**',
}

escrow_ignore {
    'config/**',
    'custom/**',
    'locales/**',
}
