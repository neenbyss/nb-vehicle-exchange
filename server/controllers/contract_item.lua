-- server/controllers/contract_item.lua - physical contract item operations. Thin: validate, delegate.
local ID = { type = 'integer', required = true, min = 1 }

---The seller issues (or reissues) the physical copy of a pending contract.
RpcRouter.operation('contractItemGenerate', {
    schema = { contractId = ID },
    rateLimit = { maxRequests = 5, windowMs = 10000 },
    handler = function(src, payload)
        return App.contractItem:generate(src, payload.contractId)
    end,
})

---The buyer signs the contract with the item.
RpcRouter.operation('contractItemUse', {
    schema = { contractId = ID },
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src, payload)
        return App.contractItem:use(src, payload.contractId)
    end,
})

---Voids the physical copy so the digital panel works again.
RpcRouter.operation('contractItemCancel', {
    schema = { contractId = ID },
    rateLimit = { maxRequests = 3, windowMs = 5000 },
    handler = function(src, payload)
        return App.contractItem:cancel(src, payload.contractId)
    end,
})
