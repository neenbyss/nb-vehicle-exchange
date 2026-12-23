-- server/domain/valuation_rules.lua - pure commercial estimate. Missing data lowers confidence and is reported.
ValuationRules = {}

local function round(value)
    local n = tonumber(value) or 0
    if n >= 0 then return math.floor(n + 0.5) end
    return math.ceil(n - 0.5)
end

local function clamp(value, min, max)
    if value < min then return min end
    if value > max then return max end
    return value
end

local function countMods(mods)
    if type(mods) ~= 'table' then return nil end
    local counted = {}
    local names = (Config.Valuation.mods and Config.Valuation.mods.counted) or {}
    for _, name in ipairs(names) do counted[name] = true end
    local total = 0
    for key, value in pairs(mods) do
        if counted[key] then
            if type(value) == 'number' and value > 0 then total = total + 1
            elseif type(value) == 'boolean' and value then total = total + 1
            elseif type(value) == 'table' then total = total + 1 end
        end
    end
    return total
end

---@class ValuationInput
---@field model string
---@field class? number GTA vehicle class 0-21
---@field engineHealth? number 0-100
---@field bodyHealth? number 0-100
---@field mileage? number kilometres
---@field mods? table installed modifications

---Estimates the commercial value of a vehicle.
---@param input ValuationInput
---@param dealerValuation? table { factor?: number 0-200, modCapPercent?: number 0-100 }
---@return table estimate { value, base, breakdown, limitations, confidence, isEstimate }
function ValuationRules.estimate(input, dealerValuation)
    local config = Config.Valuation
    input = type(input) == 'table' and input or {}
    local dealer = type(dealerValuation) == 'table' and dealerValuation or {}
    local limitations = {}

    local base = (config.referencePrices or {})[input.model or '']
    if not base then base = config.basePrice end

    local categoryFactor = 1.0
    if tonumber(input.class) then
        local multipliers = config.categoryMultipliers or {}
        categoryFactor = multipliers[tonumber(input.class)] or multipliers.other or 1.0
    else
        limitations[#limitations + 1] = 'missing_category'
    end

    local engine = tonumber(input.engineHealth)
    local body = tonumber(input.bodyHealth)
    local weights = config.condition or { engineWeight = 0.3, bodyWeight = 0.2 }
    local engineWeight = weights.engineWeight or 0.3
    local bodyWeight = weights.bodyWeight or 0.2
    local NEUTRAL_HEALTH = 75
    local engineValue = engine and clamp(engine, 0, 100) or NEUTRAL_HEALTH
    local bodyValue = body and clamp(body, 0, 100) or NEUTRAL_HEALTH
    if not engine then limitations[#limitations + 1] = 'missing_engine_health' end
    if not body then limitations[#limitations + 1] = 'missing_body_health' end
    local totalWeight = engineWeight + bodyWeight
    local conditionFactor = 1.0
    if totalWeight > 0 then
        conditionFactor = ((engineValue / 100) * engineWeight + (bodyValue / 100) * bodyWeight) / totalWeight
    end

    local mileage = tonumber(input.mileage)
    local mileageConfig = config.mileage or {}
    local penalty = 0
    if mileage and mileage >= 0 then
        local over = math.max(0, mileage - (mileageConfig.freeKm or 0))
        penalty = clamp(over * (mileageConfig.penaltyPerKm or 0), 0, mileageConfig.maxPenalty or 0.35)
    else
        limitations[#limitations + 1] = 'missing_mileage'
    end

    local modsCount = countMods(VehicleRules.upgrades(input.mods))
    local modsConfig = config.mods or {}
    local modCap = (modsConfig.maxBonus or 0.25)
    local counted = modsConfig.counted or {}
    if modsCount and #counted > 0 then
        -- One modification per counted slot can add value: extra keys never inflate the estimate.
        modsCount = math.min(modsCount, #counted)
    end
    if tonumber(dealer.modCapPercent) then
        modCap = math.min(modCap, clamp(tonumber(dealer.modCapPercent), 0, 100) / 100)
    end
    local modsBonus = 0
    if modsCount then
        modsBonus = math.min(modsCount * (modsConfig.perMod or 0.015), modCap)
    else
        limitations[#limitations + 1] = 'missing_mods'
    end

    local dealerFactor = clamp(tonumber(dealer.factor) or 100, 0, 200) / 100
    local rawValue = base * categoryFactor * conditionFactor * (1 - penalty) * (1 + modsBonus)
    local value = math.max(0, round(rawValue * dealerFactor))

    local confidence = 1.0 - (#limitations * 0.15)
    if confidence < 0.3 then confidence = 0.3 end

    return {
        value = value,
        base = base,
        isEstimate = true,
        confidence = confidence,
        limitations = limitations,
        breakdown = {
            base = base,
            categoryMultiplier = categoryFactor,
            conditionFactor = conditionFactor,
            engineHealth = engine,
            bodyHealth = body,
            mileage = mileage,
            mileagePenalty = penalty,
            modsCount = modsCount,
            modsBonusPercent = round(modsBonus * 1000) / 10,
            modsCapPercent = round(modCap * 1000) / 10,
            dealerFactor = dealerFactor,
        },
    }
end

---What a player is shown: the appraisal, without the pricing formula or the dealership's own suggestions.
---@param estimate table
---@return table
function ValuationRules.publicView(estimate)
    return {
        value = estimate.value,
        isEstimate = estimate.isEstimate,
        confidence = estimate.confidence,
        limitations = estimate.limitations,
    }
end
