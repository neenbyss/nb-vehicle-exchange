-- server/controllers/admin.lua - global administration: search, corrections, audit and operation recovery.
AdminController = {}

local ID = { type = 'integer', required = true, min = 1 }
local REASON = { type = 'string', required = true, minLength = 3, maxLength = 240, pattern = '^[^%c]*$' }
local SEARCH = { type = 'string', maxLength = 64 }

RpcRouter.operation('adminSnapshot', {
    permission = 'admin',
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function()
        local vehicles, vehicleTotal = App.admin:vehicles({ limit = 40 })
        local contracts, contractTotal = App.contract:search({ limit = 30 })
        local audit, auditTotal = App.admin:auditList({ limit = 40 })
        return { success = true, data = {
            overview = App.admin:overview(),
            dealers = App.dealer:adminList(),
            vehicles = vehicles, vehicleTotal = vehicleTotal,
            contracts = contracts, contractTotal = contractTotal,
            audit = audit, auditTotal = auditTotal,
            operations = App.admin:operationsList(),
            config = { currency = Config.Business.currency, contractTypes = Rules.CONTRACT_TYPES, contractStatuses = Rules.CONTRACT_STATUSES, movementTypes = Rules.MOVEMENT_TYPES },
        } }
    end,
})

RpcRouter.operation('adminPlayers', {
    permission = 'admin',
    rateLimit = { maxRequests = 10, windowMs = 1000 },
    handler = function()
        return { success = true, data = { players = App.admin:onlinePlayers() } }
    end,
})

RpcRouter.operation('adminSearch', {
    permission = 'admin',
    schema = { query = SEARCH },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(_, payload)
        return { success = true, data = App.admin:globalSearch(payload.query or '') }
    end,
})

RpcRouter.operation('adminVehicles', {
    permission = 'admin',
    schema = { search = SEARCH, limit = { type = 'integer', min = 1, max = 100 }, offset = { type = 'integer', min = 0, max = 100000 } },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(_, payload)
        local list, total = App.admin:vehicles({ search = payload.search, limit = payload.limit or 40, offset = payload.offset or 0 })
        return { success = true, data = { vehicles = list, total = total } }
    end,
})

RpcRouter.operation('adminVehicleDetail', {
    permission = 'admin',
    schema = { vehicleId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(_, payload)
        local detail = App.admin:vehicleDetail(payload.vehicleId)
        if not detail then return { success = false, error = 'vehicle_missing' } end
        return { success = true, data = detail }
    end,
})

RpcRouter.operation('adminPlateChange', {
    permission = 'admin',
    schema = { vehicleId = ID, plate = { type = 'string', required = true, maxLength = 12, pattern = '^[%w%s%-]+$' }, reason = REASON },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        return App.vehicle:changePlate(src, payload.vehicleId, payload.plate, payload.reason)
    end,
})

RpcRouter.operation('adminVehicleCorrect', {
    permission = 'admin',
    schema = {
        vehicleId = ID, reason = REASON,
        color = { type = 'string', maxLength = 32, pattern = '^[^%c]*$' },
        mileage = { type = 'integer', min = 0, max = 10000000 },
        engineHealth = { type = 'number', min = 0, max = 100 },
        bodyHealth = { type = 'number', min = 0, max = 100 },
        modelLabel = { type = 'string', maxLength = 100, pattern = '^[^%c]*$' },
        category = { type = 'string', maxLength = 32 },
        registrationStatus = { type = 'string', enum = { 'active', 'pending', 'suspended' } },
    },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        return App.vehicle:correct(src, payload.vehicleId, payload, payload.reason)
    end,
})

RpcRouter.operation('adminVehicleImport', {
    permission = 'admin',
    schema = {
        plate = { type = 'string', required = true, maxLength = 12, pattern = '^[%w%s%-]+$' },
        ownerIdentifier = { type = 'string', required = true, minLength = 3, maxLength = 64 },
        ownerName = { type = 'string', required = true, minLength = 1, maxLength = 100, pattern = '^[^%c]*$' },
    },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.vehicle:importVehicle(src, payload.plate, payload.ownerIdentifier, payload.ownerName)
    end,
})

RpcRouter.operation('adminVehiclePhoto', {
    permission = 'admin',
    schema = { vehicleId = ID, url = { type = 'string', required = true, maxLength = 512, pattern = '^[^%c]*$' } },
    rateLimit = { maxRequests = 8, windowMs = 2000 },
    handler = function(src, payload)
        return App.vehicle:setPhoto(src, payload.vehicleId, payload.url)
    end,
})

RpcRouter.operation('adminContracts', {
    permission = 'admin',
    schema = {
        number = { type = 'string', maxLength = 32 }, plate = { type = 'string', maxLength = 12 },
        player = { type = 'string', maxLength = 100 }, dealerId = { type = 'integer', min = 1 },
        employee = { type = 'string', maxLength = 100 }, type = { type = 'string', maxLength = 32 },
        status = { type = 'string', maxLength = 24 }, from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 },
        limit = { type = 'integer', min = 1, max = 100 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(_, payload)
        local list, total = App.contract:search(payload)
        return { success = true, data = { contracts = list, total = total } }
    end,
})

RpcRouter.operation('adminContractDetail', {
    permission = 'admin',
    schema = { contractId = ID },
    rateLimit = { maxRequests = 20, windowMs = 1000 },
    handler = function(src, payload)
        return App.contract:getForViewer(src, payload.contractId)
    end,
})

RpcRouter.operation('adminContractCorrect', {
    permission = 'admin',
    schema = {
        contractId = ID, reason = REASON,
        notes = { type = 'string', maxLength = 300, pattern = '^[^%c]*$' },
        paymentMethod = { type = 'string', enum = { 'bank', 'cash', 'society', 'none' } },
    },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.contract:correct(src, payload.contractId, { notes = payload.notes, paymentMethod = payload.paymentMethod }, payload.reason)
    end,
})

RpcRouter.operation('adminAudit', {
    permission = 'admin',
    schema = {
        admin = { type = 'string', maxLength = 100 }, action = { type = 'string', maxLength = 48 },
        referenceType = { type = 'string', maxLength = 32 }, referenceId = { type = 'string', maxLength = 64 },
        from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 },
        limit = { type = 'integer', min = 1, max = 200 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(_, payload)
        local list, total = App.admin:auditList(payload)
        return { success = true, data = { entries = list, total = total } }
    end,
})

RpcRouter.operation('adminOperations', {
    permission = 'admin',
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function()
        return { success = true, data = { operations = App.admin:operationsList() } }
    end,
})

RpcRouter.operation('adminRetryOperation', {
    permission = 'admin',
    schema = { key = { type = 'string', required = true, minLength = 3, maxLength = 96 } },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.admin:retryOperation(src, payload.key)
    end,
})

RpcRouter.operation('adminAdjustFunds', {
    permission = 'admin',
    schema = {
        dealerId = ID,
        amount = { type = 'integer', required = true, min = -1000000000000, max = 1000000000000 },
        reason = REASON,
    },
    rateLimit = { maxRequests = 4, windowMs = 2000 },
    handler = function(src, payload)
        if payload.amount == 0 then return { success = false, error = 'invalid_amount' } end
        return App.finance:adjust(src, payload.dealerId, payload.amount, payload.reason)
    end,
})

RpcRouter.operation('adminReverseMovement', {
    permission = 'admin',
    schema = { movementId = ID, reason = REASON },
    rateLimit = { maxRequests = 4, windowMs = 2000 },
    handler = function(src, payload)
        return App.finance:reverseMovement(src, payload.movementId, payload.reason)
    end,
})

RpcRouter.operation('adminMovements', {
    permission = 'admin',
    schema = {
        dealerId = { type = 'integer', min = 1 }, type = { type = 'string', maxLength = 32 },
        from = { type = 'integer', min = 0 }, to = { type = 'integer', min = 0 },
        limit = { type = 'integer', min = 1, max = 100 }, offset = { type = 'integer', min = 0, max = 100000 },
    },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(_, payload)
        local list, total = App.db.finance.listMovements(payload)
        return { success = true, data = { movements = list, total = total } }
    end,
})
