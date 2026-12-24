-- server/composition.lua - builds every service with its dependencies. Repositories and adapters are the ports.
App = {}

---@param deps table repositories and adapters
---@return table app
function App.compose(deps)
    local app = {}
    app.db = deps

    app.catalog = CatalogService.new({ source = deps.catalogSource })
    app.valuation = ValuationService.new()
    app.audit = AuditService.new({ audit = deps.audit })
    app.vehicle = VehicleService.new({
        vehicles = deps.vehicle, catalog = app.catalog, valuation = app.valuation,
        negotiations = deps.negotiation, inventory = deps.inventory, audit = app.audit,
    })
    app.employee = EmployeeService.new({
        employees = deps.employee, dealers = deps.dealer, contracts = deps.contract, finance = deps.finance, audit = app.audit,
    })
    app.finance = FinanceService.new({
        finance = deps.finance, dealers = deps.dealer, employees = app.employee, audit = app.audit,
    })
    app.transfer = TransferService.new({
        contracts = deps.contract, vehicles = deps.vehicle, inventory = deps.inventory, dealers = deps.dealer,
        negotiations = deps.negotiation, finance = deps.finance, operations = deps.operation,
        catalog = app.catalog, valuation = app.valuation, audit = app.audit,
    })
    app.contract = ContractService.new({
        contracts = deps.contract, vehicles = deps.vehicle, inventory = deps.inventory, dealers = deps.dealer,
        employees = app.employee, negotiations = deps.negotiation, catalog = app.catalog,
        transfer = app.transfer, audit = app.audit,
    })
    app.contractItem = ContractItemService.new({ contracts = deps.contract, contract = app.contract })
    app.dealer = DealerService.new({
        dealers = deps.dealer, employees = app.employee, inventory = deps.inventory, contracts = app.contract,
        vehicles = app.vehicle, audit = app.audit, catalog = app.catalog, valuation = app.valuation,
    })
    app.inventory = InventoryService.new({
        inventory = deps.inventory, vehicles = deps.vehicle, dealers = deps.dealer, employees = app.employee,
        negotiations = deps.negotiation, contracts = app.contract, catalog = app.catalog,
        valuation = app.valuation, audit = app.audit,
    })
    app.negotiation = NegotiationService.new({
        negotiations = deps.negotiation, vehicles = deps.vehicle, inventory = deps.inventory, dealers = deps.dealer,
        employees = app.employee, contracts = app.contract, catalog = app.catalog, audit = app.audit,
    })
    app.stats = StatsService.new({
        contracts = deps.contract, finance = deps.finance, inventory = deps.inventory, negotiations = deps.negotiation,
        employees = app.employee, dealers = deps.dealer,
    })
    app.autoSale = AutoSaleService.new({
        dealers = app.dealer, inventory = app.inventory, contracts = app.contract, transfer = app.transfer,
        valuation = app.valuation, audit = app.audit, db = deps, negotiationRepo = deps.negotiation,
        vehicleRepo = deps.vehicle, inventoryRepo = deps.inventory, employeeRepo = deps.employee,
    })
    app.admin = AdminService.new({
        vehicles = app.vehicle, dealers = app.dealer, inventory = app.inventory, contracts = app.contract,
        finance = app.finance, employees = app.employee, negotiations = app.negotiation, audit = app.audit,
        operations = deps.operation, transfer = app.transfer, vehicleRepo = deps.vehicle, contractRepo = deps.contract,
        inventoryRepo = deps.inventory, catalog = app.catalog,
    })

    app.contract.onContractExpired = function(contract)
        app.negotiation:onContractExpired(contract)
    end

    return app
end
