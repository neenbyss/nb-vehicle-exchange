-- server/controllers/creator.lua - in-game dealership creator: drafts, preview, publication and management.
CreatorController = {}

local ID = { type = 'integer', required = true, min = 1 }
local PROFILE = { type = 'table', required = true }

local function modelCatalog()
    local list = {}
    local seen = {}
    for model, entry in pairs(Config.Valuation.models or {}) do
        list[#list + 1] = { model = model, label = type(entry) == 'table' and entry.label or model, category = type(entry) == 'table' and entry.category or nil, price = (Config.Valuation.referencePrices or {})[model] }
        seen[model] = true
    end
    for model, price in pairs(Config.Valuation.referencePrices or {}) do
        if not seen[model] then
            list[#list + 1] = { model = model, label = model:upper(), price = price }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

RpcRouter.operation('creatorState', {
    permission = 'admin',
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function()
        local dealers = {}
        for _, dealer in ipairs(App.dealer:adminList()) do
            local raw, draft = App.dealer:creatorDetail(dealer.id)
            local slots = App.db.dealer.listSlots(dealer.id)
            dealers[#dealers + 1] = {
                summary = dealer, draft = draft, raw = {
                    name = raw.name, description = raw.description, logo = raw.logo, accent = raw.accent,
                    location = raw.location, attention = raw.attention, society = raw.society,
                    societyAccount = raw.societyAccount, ownerIdentifier = raw.ownerIdentifier, ownerName = raw.ownerName,
                    managerIdentifier = raw.managerIdentifier, status = raw.status, settings = App.dealer:normalizeSettings(raw.settings),
                    publishedAt = raw.publishedAt, hasDraft = type(raw.draft) == 'table' and next(raw.draft) ~= nil,
                },
                slots = slots,
            }
        end
        return { success = true, data = {
            dealers = dealers,
            models = modelCatalog(),
            photos = App.catalog:photoIndex(),
            config = {
                roles = Config.Business.roles, permissionLabels = Config.Business.permissionLabels,
                defaultCommission = Config.Business.defaultCommission, defaultSettings = App.dealer:defaultSettings(),
                limits = Config.Business.limits, currency = Config.Business.currency,
                -- The business ledger needs no account name, so the creator only asks for one with an external account resource.
                usesSocietyAccount = Integrations.billing ~= 'ledger',
                categories = { 'compact', 'sedan', 'suv', 'coupe', 'muscle', 'sports_classic', 'sports', 'super', 'motorcycle', 'offroad', 'van', 'utility', 'industrial', 'service', 'emergency', 'commercial', 'other' },
            },
        } }
    end,
})

RpcRouter.operation('creatorCreate', {
    permission = 'admin',
    schema = { name = { type = 'string', required = true, minLength = 2, maxLength = 80, pattern = '^[^%c]*$' }, description = { type = 'string', maxLength = 600, pattern = '^[^%c]*$' } },
    rateLimit = { maxRequests = 4, windowMs = 3000 },
    handler = function(src, payload)
        return App.dealer:createDraft(src, payload)
    end,
})

RpcRouter.operation('creatorSaveDraft', {
    permission = 'admin',
    schema = { dealerId = ID, profile = PROFILE },
    rateLimit = { maxRequests = 15, windowMs = 1000 },
    handler = function(src, payload)
        return App.dealer:saveDraft(src, payload.dealerId, payload.profile)
    end,
})

RpcRouter.operation('creatorPublish', {
    permission = 'admin',
    schema = { dealerId = ID, profile = { type = 'table' } },
    rateLimit = { maxRequests = 6, windowMs = 3000 },
    handler = function(src, payload)
        return App.dealer:publish(src, payload.dealerId, payload.profile)
    end,
})

RpcRouter.operation('creatorDisable', {
    permission = 'admin',
    schema = { dealerId = ID },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.dealer:disable(src, payload.dealerId)
    end,
})

RpcRouter.operation('creatorEnable', {
    permission = 'admin',
    schema = { dealerId = ID },
    rateLimit = { maxRequests = 6, windowMs = 2000 },
    handler = function(src, payload)
        return App.dealer:enable(src, payload.dealerId)
    end,
})

RpcRouter.operation('creatorDuplicate', {
    permission = 'admin',
    schema = { dealerId = ID },
    rateLimit = { maxRequests = 4, windowMs = 3000 },
    handler = function(src, payload)
        return App.dealer:duplicate(src, payload.dealerId)
    end,
})
