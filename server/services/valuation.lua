-- server/services/valuation.lua - wraps the pure estimate with dealership settings and suggestions.
ValuationService = {}
ValuationService.__index = ValuationService

function ValuationService.new()
    return setmetatable({}, ValuationService)
end

---@param vehicle table registry row or decorated inventory vehicle
---@param dealerSettings table|nil
---@return table estimate
function ValuationService:estimate(vehicle, dealerSettings)
    local settings = dealerSettings and DealerRules.settings(dealerSettings) or nil
    local valuation = settings and settings.valuation or nil
    local input = {
        model = vehicle.model,
        class = vehicle.class,
        engineHealth = vehicle.engineHealth,
        bodyHealth = vehicle.bodyHealth,
        mileage = vehicle.mileage,
        mods = vehicle.mods,
    }
    local estimate = ValuationRules.estimate(input, valuation)
    local buyFactor = (Config.Valuation.dealer and Config.Valuation.dealer.buyFactor) or 0.85
    local sellMargin = (Config.Valuation.dealer and Config.Valuation.dealer.sellMargin) or 0.15
    estimate.suggestedBuy = Rules.round(estimate.value * buyFactor)
    estimate.suggestedSell = Rules.round(estimate.value * (1 + sellMargin))
    return estimate
end

---Valuation summary for a dealership purchase, capped by its automatic purchase limits.
---@param vehicle table
---@param dealer table
---@return table { estimate, offer, maxPrice }
function ValuationService:autoBuyOffer(vehicle, dealer)
    local settings = DealerRules.settings(dealer.settings)
    local estimate = self:estimate(vehicle, settings)
    local autoBuy = settings.autoBuy or {}
    local factor = Rules.clamp(tonumber(autoBuy.valuationFactor) or 80, 0, 100) / 100
    local maxPrice = math.max(0, math.min(tonumber(autoBuy.maxPrice) or 0, settings.maxPurchasePrice))
    local offer = math.min(Rules.round(estimate.value * factor), maxPrice)
    return { estimate = estimate, offer = offer, maxPrice = maxPrice }
end
