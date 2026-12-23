-- config/config.lua
-- Tags: [EDIT] safe to change | [ADV] advanced, read docs first | [CORE] structural, do not change | [AUTO] 'auto' detects the installed resource
Config = {}

Config.Locale = 'auto'                  -- [EDIT] 'auto' uses setr nb:locale, else ox_lib's language; a file name in locales/ forces it
Config.Debug = false                    -- [EDIT] print verbose server diagnostics

Config.Integrations = {
    framework = 'auto',                 -- [AUTO] 'qbx' | 'qb' | 'esx' | 'standalone'
    target = 'auto',                    -- [AUTO] 'ox_target' | 'qb-target' | 'none'
    garage = 'auto',                    -- [AUTO] 'qbx_qb' | 'esx' | 'registry' (own registry, no external garage)
    billing = 'auto',                   -- [AUTO] 'qb-management' | 'esx_addonaccount' | 'ledger' (own business ledger)
    police = 'auto',                    -- [AUTO] 'nb-police-creator' | 'none'
    catalog = 'auto',                   -- [AUTO] 'nb-carmanager' (vehicle photos) | 'none'
    garageResource = '',                -- [EDIT] optional resource name of an external garage; empty uses the detected one
    policePermission = 'vehicle_records', -- [EDIT] permission checked in nb-police-creator for vehicle records
}

Config.Database = {
    autoMigrate = true,                 -- [EDIT] false skips automatic schema setup; import sql/install.sql by hand
}

Config.Permissions = {
    admin = 'nb_vehicle_exchange.admin', -- [CORE] ACE the server owner grants (add_ace group.admin nb_vehicle_exchange.admin allow)
    commandPrincipal = 'group.admin',    -- [EDIT] principal allowed to run administrator commands
}

Config.Commands = {
    panel = 'vehicle-exchange',          -- [EDIT] player panel; '' disables it; a list adds aliases
    dealer = 'vehicle-exchange-dealer',  -- [EDIT] business panel for employees
    admin = 'vehicle-exchange-admin',    -- [EDIT] global administration panel
    creator = 'vehicle-exchange-creator', -- [EDIT] in-game dealership creator
    status = 'vehicle-exchange-status',  -- [EDIT] console diagnostics
}

Config.Capabilities = {                  -- [CORE] chosen when the resource was created
    ui = true,
    admin = true,
    sql = true,
    inventory = true,                  -- [CORE] physical contract items
    interactions = true,
}

Config.Brand = {
    name = 'Neenbyss Vehicle Exchange',  -- [EDIT] proper name shown in the panel header
    accentName = 'Kamerr x Neenbyss',    -- [EDIT]
    icon = 'CarFront',                   -- [EDIT] CarFront | Layers | Shield | Gavel
    logo = '',                           -- [EDIT] https:// URL or a file inside ui/dist
    colors = {                           -- [EDIT] hex colors of the Neenbyss identity
        primary = '#8b6cff',
        primaryHover = '#7a58f0',
        onPrimary = '#ffffff',
        bgMain = '#0f1116',
        bgCard = '#161922',
        bgCardHover = '#1d2130',
        bgInput = '#0c0e13',
        border = '#2a3040',
        textPrimary = '#eef1f7',
        textSecondary = '#a9b1c3',
        textMuted = '#7f889c',
        priceText = '#3fe96f',
        success = '#3fe96f',
        warning = '#f5c26b',
        danger = '#ff7a8a',
    },
}

Config.Help = {
    enabled = true,                      -- [EDIT] help title and text live in locales (ui.help_title, ui.help_description)
    url = '',                            -- [EDIT] optional https:// link
}
