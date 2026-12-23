-- server/domain/finance_rules.lua - pure commission and consignment arithmetic. No database, no natives.
FinanceRules = {}

local function round(value)
    local n = tonumber(value) or 0
    if n >= 0 then return math.floor(n + 0.5) end
    return math.ceil(n - 0.5)
end

local function clampNonNegative(value)
    return math.max(0, round(value))
end

---@param rule table|nil
---@return string type, number value
local function normalizeRule(rule)
    if type(rule) ~= 'table' then return 'none', 0 end
    local kind = rule.type or 'none'
    local value = tonumber(rule.value) or 0
    if kind ~= 'none' and kind ~= 'fixed' and kind ~= 'sale_percent' and kind ~= 'margin_percent' then
        kind = 'none'
    end
    if value < 0 then value = 0 end
    return kind, value
end

---Resolves the commission rule that applies to an employee for a sale.
---@param commission table dealer commission settings
---@param employeeIdentifier string|nil
---@return table rule { type, value, pending }
function FinanceRules.resolveSaleRule(commission, employeeIdentifier)
    commission = type(commission) == 'table' and commission or {}
    local overrides = type(commission.employeeOverrides) == 'table' and commission.employeeOverrides or {}
    local override = employeeIdentifier and overrides[employeeIdentifier]
    local source = type(override) == 'table' and override or commission
    local kind, value = normalizeRule(source)
    return { type = kind, value = value, pending = commission.pending == true }
end

---Resolves the rule for a purchase made by an employee.
---@param commission table
---@param employeeIdentifier string|nil
---@return table rule { type, value, pending }
function FinanceRules.resolvePurchaseRule(commission, employeeIdentifier)
    commission = type(commission) == 'table' and commission or {}
    local purchase = commission.purchase
    local kind, value = normalizeRule(purchase)
    return { type = kind, value = value, pending = commission.pending == true }
end

---Computes the commission amount for a sale.
---@param commission table dealer commission settings
---@param ctx { price: number, acquisitionCost?: number, employeeIdentifier?: string }
---@return table result { amount, ruleType, rate, baseAmount, pending, breakdown }
function FinanceRules.saleCommission(commission, ctx)
    local price = clampNonNegative(ctx.price or 0)
    local acquisition = clampNonNegative(ctx.acquisitionCost or 0)
    local rule = FinanceRules.resolveSaleRule(commission, ctx.employeeIdentifier)
    local margin = price - acquisition
    local amount = 0
    local baseAmount = price

    if rule.type == 'fixed' then
        amount = rule.value
    elseif rule.type == 'sale_percent' then
        amount = price * rule.value / 100
    elseif rule.type == 'margin_percent' then
        baseAmount = math.max(0, margin)
        if margin > 0 then
            amount = margin * rule.value / 100
        else
            local fallback = type(commission.negativeMargin) == 'table' and commission.negativeMargin or { type = 'none', value = 0 }
            if fallback.type == 'fixed' then
                amount = tonumber(fallback.value) or 0
            elseif fallback.type == 'percent_of_price' then
                amount = price * (tonumber(fallback.value) or 0) / 100
            else
                amount = 0
            end
        end
    end

    amount = clampNonNegative(amount)
    if amount > price then amount = price end

    return {
        amount = amount,
        ruleType = rule.type,
        rate = rule.value,
        baseAmount = baseAmount,
        pending = rule.pending,
        margin = margin,
        breakdown = {
            price = price,
            acquisitionCost = acquisition,
            margin = margin,
            negativeMargin = margin <= 0 and rule.type == 'margin_percent' or false,
        },
    }
end

---Computes the commission amount for a purchase (dealership buying a vehicle).
---@param commission table
---@param ctx { price: number, employeeIdentifier?: string }
---@return table result { amount, ruleType, rate, baseAmount, pending }
function FinanceRules.purchaseCommission(commission, ctx)
    local price = clampNonNegative(ctx.price or 0)
    local rule = FinanceRules.resolvePurchaseRule(commission, ctx.employeeIdentifier)
    local amount = 0
    if rule.type == 'fixed' then
        amount = rule.value
    elseif rule.type == 'sale_percent' then
        amount = price * rule.value / 100
    end
    amount = clampNonNegative(amount)
    if amount > price then amount = price end
    return { amount = amount, ruleType = rule.type, rate = rule.value, baseAmount = price, pending = rule.pending }
end

---Splits a consignment sale: dealership commission and payout to the owner.
---@param price number
---@param commissionPercent number 0..100
---@return table split { dealer, owner, total }
function FinanceRules.consignmentSplit(price, commissionPercent)
    local total = clampNonNegative(price)
    local pct = tonumber(commissionPercent) or 0
    if pct < 0 then pct = 0 end
    if pct > 100 then pct = 100 end
    local dealer = round(total * pct / 100)
    if dealer > total then dealer = total end
    return { dealer = dealer, owner = total - dealer, total = total }
end

---Validates a commission rule table before saving it.
---@param rule any
---@return boolean ok, string|nil error
function FinanceRules.validateRule(rule)
    if type(rule) ~= 'table' then return false, 'invalid_rule' end
    local kind = rule.type
    if kind ~= 'none' and kind ~= 'fixed' and kind ~= 'sale_percent' and kind ~= 'margin_percent' then
        return false, 'invalid_rule'
    end
    local value = tonumber(rule.value) or 0
    if value < 0 then return false, 'invalid_rule' end
    if kind == 'sale_percent' or kind == 'margin_percent' then
        if value > 100 then return false, 'invalid_rule' end
    end
    if kind == 'fixed' and value > 1e10 then return false, 'invalid_rule' end
    if rule.pending ~= nil and type(rule.pending) ~= 'boolean' then return false, 'invalid_rule' end
    return true, nil
end

---Validates the whole commission configuration of a dealership.
---@param commission any
---@return boolean ok, string|nil error
function FinanceRules.validateCommission(commission)
    if type(commission) ~= 'table' then return false, 'invalid_rule' end
    local ok, err = FinanceRules.validateRule(commission)
    if not ok then return false, err end
    if commission.purchase ~= nil then
        ok, err = FinanceRules.validateRule(commission.purchase)
        if not ok then return false, err end
    end
    if commission.employeeOverrides ~= nil then
        if type(commission.employeeOverrides) ~= 'table' then return false, 'invalid_rule' end
        for _, rule in pairs(commission.employeeOverrides) do
            ok, err = FinanceRules.validateRule(rule)
            if not ok then return false, err end
        end
    end
    if commission.negativeMargin ~= nil then
        local fallback = commission.negativeMargin
        if type(fallback) ~= 'table' then return false, 'invalid_rule' end
        if fallback.type ~= 'none' and fallback.type ~= 'fixed' and fallback.type ~= 'percent_of_price' then
            return false, 'invalid_rule'
        end
        local value = tonumber(fallback.value) or 0
        if value < 0 then return false, 'invalid_rule' end
        if fallback.type == 'percent_of_price' and value > 100 then return false, 'invalid_rule' end
    end
    return true, nil
end
