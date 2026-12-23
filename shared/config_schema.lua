-- shared/config_schema.lua - the schema ConfigValidator checks at start. Every new config key gets an entry here.
ConfigSchema = {
    Locale = { type = 'string', nonEmpty = true },
    Debug = { type = 'boolean' },
    Integrations = { type = 'table', required = true, schema = {
        framework = { type = 'string', nonEmpty = true },
        target = { type = 'string', nonEmpty = true },
        garage = { type = 'string', nonEmpty = true },
        billing = { type = 'string', nonEmpty = true },
        police = { type = 'string', nonEmpty = true },
        catalog = { type = 'string', nonEmpty = true },
    } },
    Database = { type = 'table', required = true, schema = {
        autoMigrate = { type = 'boolean' },
    } },
    Permissions = { type = 'table', required = true, schema = {
        admin = { type = 'string', nonEmpty = true },
        commandPrincipal = { type = 'string', nonEmpty = true },
    } },
    Commands = { type = 'table', required = true },
    Capabilities = { type = 'table', required = true },
    Brand = { type = 'table', required = true, schema = {
        name = { type = 'string', nonEmpty = true },
        colors = { type = 'table', required = true },
    } },
    Help = { type = 'table', required = true },
    Business = { type = 'table', required = true, schema = {
        currency = { type = 'string', nonEmpty = true },
        defaultCommission = { type = 'table', required = true },
        defaultSettings = { type = 'table', required = true },
        rolePermissions = { type = 'table', required = true },
        negotiation = { type = 'table', required = true },
        limits = { type = 'table', required = true },
    } },
    Valuation = { type = 'table', required = true, schema = {
        basePrice = { type = 'number', min = 1 },
        categoryMultipliers = { type = 'table', required = true },
        condition = { type = 'table', required = true },
        mileage = { type = 'table', required = true },
        mods = { type = 'table', required = true },
        dealer = { type = 'table', required = true },
    } },
    Transfer = { type = 'table', required = true, schema = {
        paymentMethods = { type = 'table', required = true },
        playerDistance = { type = 'number', min = 1, max = 30 },
        dealerDistance = { type = 'number', min = 1, max = 30 },
        showroomDistance = { type = 'number', min = 3, max = 60 },
        noSlotBehavior = { type = 'string', allowed = { 'require_slot', 'temporary_depot', 'commercial_garage' } },
        keys = { type = 'table', required = true },
        history = { type = 'table', required = true },
        imports = { type = 'table', required = true },
    } },
}
