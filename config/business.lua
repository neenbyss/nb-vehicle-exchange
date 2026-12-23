-- config/business.lua - defaults and limits for dealerships. Each dealership can override most of these in game.
Config.Business = {
    currency = '$',                       -- [EDIT] symbol shown before amounts
    defaultCommission = {                 -- [EDIT] used when a dealership is created
        type = 'sale_percent',            -- 'none' | 'fixed' | 'sale_percent' | 'margin_percent'
        value = 5,                        -- percent or fixed amount
        pending = false,                  -- true: commission is recorded and paid later by the manager
        purchase = { type = 'none', value = 0 },
        employeeOverrides = {},           -- [identifier] = { type, value }
        negativeMargin = 'none',          -- 'none' | 'fixed' | 'percent' when margin is zero or negative
    },
    defaultSettings = {
        buyEnabled = true,
        sellEnabled = true,
        consignmentEnabled = true,
        autoSaleEnabled = false,
        autoBuyEnabled = false,
        categories = {},                  -- empty: every vehicle category
        minPurchasePrice = 500,
        maxPurchasePrice = 5000000,
        minSalePrice = 500,
        maxSalePrice = 5000000,
        maxInventory = 30,
        maxEmployeePurchase = 500000,
        maxEmployeeDiscountPercent = 10,
        requireManagerApproval = false,
        approvalThreshold = 0,            -- above this price a purchase needs manager approval; 0 disables it
        requireSocietyFunds = true,
        allowDamagedVehicles = true,
        minCondition = 0,                 -- minimum engine/body health (0-100) accepted on purchase
        allowPendingDocuments = false,
        discountMaxPercent = 15,
        commission = { type = 'sale_percent', value = 5, pending = false, purchase = { type = 'none', value = 0 } },
        autoSale = { fromHour = 0, toHour = 24, categories = {}, paymentMethods = { 'bank' }, maxOwned = 0, discountPercent = 0 },
        autoBuy = { maxPrice = 150000, valuationFactor = 80, maxPerDay = 3, paymentMethod = 'bank' },
        schedule = { enabled = false, openHour = 9, closeHour = 20 },
        display = { showModel = true, showPrice = true, showMileage = true, showCondition = true, showAvailability = true, showRequest = true },
        valuation = { factor = 100, modCapPercent = 25 },
    },
    roles = { 'owner', 'manager', 'buyer', 'seller', 'receptionist' },
    rolePermissions = {
        owner = { '*', 'view_inventory', 'buy_vehicles', 'sell_vehicles', 'edit_prices', 'apply_discount', 'approve_discounts', 'approve_purchases', 'hire_employees', 'fire_employees', 'view_finance', 'withdraw_funds', 'configure_commissions', 'view_stats', 'edit_slots', 'manage_consignment', 'view_contracts', 'open_requests', 'edit_settings', 'pay_commissions' },
        manager = { 'view_inventory', 'buy_vehicles', 'sell_vehicles', 'edit_prices', 'apply_discount', 'approve_discounts', 'approve_purchases', 'hire_employees', 'fire_employees', 'view_finance', 'withdraw_funds', 'configure_commissions', 'view_stats', 'edit_slots', 'manage_consignment', 'view_contracts', 'open_requests', 'edit_settings', 'pay_commissions' },
        buyer = { 'view_inventory', 'buy_vehicles', 'open_requests', 'view_contracts' },
        seller = { 'view_inventory', 'sell_vehicles', 'apply_discount', 'open_requests', 'view_contracts' },
        receptionist = { 'view_inventory', 'open_requests', 'view_contracts' },
    },
    permissionLabels = {
        view_inventory = 'dealer.perm.view_inventory',
        buy_vehicles = 'dealer.perm.buy_vehicles',
        sell_vehicles = 'dealer.perm.sell_vehicles',
        edit_prices = 'dealer.perm.edit_prices',
        apply_discount = 'dealer.perm.apply_discount',
        approve_discounts = 'dealer.perm.approve_discounts',
        approve_purchases = 'dealer.perm.approve_purchases',
        hire_employees = 'dealer.perm.hire_employees',
        fire_employees = 'dealer.perm.fire_employees',
        view_finance = 'dealer.perm.view_finance',
        withdraw_funds = 'dealer.perm.withdraw_funds',
        configure_commissions = 'dealer.perm.configure_commissions',
        view_stats = 'dealer.perm.view_stats',
        edit_slots = 'dealer.perm.edit_slots',
        manage_consignment = 'dealer.perm.manage_consignment',
        view_contracts = 'dealer.perm.view_contracts',
        open_requests = 'dealer.perm.open_requests',
        edit_settings = 'dealer.perm.edit_settings',
        pay_commissions = 'dealer.perm.pay_commissions',
    },
    negotiation = {
        expiryMinutes = 1440,             -- offers expire after 24 h
        minExpiryMinutes = 15,
        maxExpiryMinutes = 10080,
        maxActivePerVehicle = 1,          -- one live deal per vehicle
    },
    inventory = {
        withdrawnRetentionDays = 30,      -- sold/withdrawn records kept for history
    },
    limits = {
        maxDealers = 50,
        maxSlotsPerDealer = 40,
        maxEmployeesPerDealer = 60,
        maxOpenNegotiationsPerPlayer = 30,
        maxNoteLength = 160,
        maxNameLength = 80,
        maxDescriptionLength = 600,
        maxPhotosPerVehicle = 1,
    },
}
