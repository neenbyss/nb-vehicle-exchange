-- server/domain/dealer_rules.lua - pure dealership rules: settings merge, purchase/sale limits, schedule and approvals.
DealerRules = {}

local function deepCopy(value)
    if type(value) ~= 'table' then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = deepCopy(item) end
    return copy
end

local function mergeDefaults(defaults, raw)
    local result = deepCopy(defaults or {})
    if type(raw) ~= 'table' then return result end
    for key, value in pairs(raw) do
        if type(value) == 'table' and type(result[key]) == 'table' and #value == 0 then
            result[key] = mergeDefaults(result[key], value)
        else
            result[key] = deepCopy(value)
        end
    end
    return result
end

local function intInRange(value, min, max, fallback)
    local n = tonumber(value)
    if not n then return fallback end
    n = math.floor(n)
    if n < min then return min end
    if n > max then return max end
    return n
end

---Merges stored settings over the configured defaults and clamps numeric limits.
---@param raw table|nil
---@return table settings
function DealerRules.settings(raw)
    local defaults = (Config.Business and Config.Business.defaultSettings) or {}
    local settings = mergeDefaults(defaults, raw)
    settings.minPurchasePrice = intInRange(settings.minPurchasePrice, 0, 1e12, 0)
    settings.maxPurchasePrice = intInRange(settings.maxPurchasePrice, 0, 1e12, 1e12)
    settings.minSalePrice = intInRange(settings.minSalePrice, 0, 1e12, 0)
    settings.maxSalePrice = intInRange(settings.maxSalePrice, 0, 1e12, 1e12)
    settings.maxInventory = intInRange(settings.maxInventory, 1, 500, 30)
    settings.maxEmployeePurchase = intInRange(settings.maxEmployeePurchase, 0, 1e12, 0)
    settings.maxEmployeeDiscountPercent = intInRange(settings.maxEmployeeDiscountPercent, 0, 100, 0)
    settings.approvalThreshold = intInRange(settings.approvalThreshold, 0, 1e12, 0)
    settings.discountMaxPercent = intInRange(settings.discountMaxPercent, 0, 100, 0)
    settings.minCondition = intInRange(settings.minCondition, 0, 100, 0)
    if settings.maxPurchasePrice < settings.minPurchasePrice then
        settings.maxPurchasePrice = settings.minPurchasePrice
    end
    if settings.maxSalePrice < settings.minSalePrice then
        settings.maxSalePrice = settings.minSalePrice
    end
    return settings
end

---@param settings table
---@param category string|nil
---@return boolean
function DealerRules.acceptsCategory(settings, category)
    local list = settings and settings.categories
    if type(list) ~= 'table' or #list == 0 then return true end
    if not category or category == '' then return true end
    for _, value in ipairs(list) do
        if value == category then return true end
    end
    return false
end

---@param settings table
---@param hour number 0-23
---@return boolean
function DealerRules.isOpenAt(settings, hour)
    local schedule = settings and settings.schedule
    if not schedule or schedule.enabled ~= true then return true end
    local openHour = tonumber(schedule.openHour) or 0
    local closeHour = tonumber(schedule.closeHour) or 24
    hour = tonumber(hour) or 0
    if openHour == closeHour then return true end
    if openHour < closeHour then return hour >= openHour and hour < closeHour end
    return hour >= openHour or hour < closeHour
end

---@param settings table
---@param hour number
---@return boolean
function DealerRules.autoSaleAvailable(settings, hour)
    local autoSale = settings and settings.autoSale
    if not (settings and settings.autoSaleEnabled) then return false end
    if not autoSale then return true end
    local fromHour = tonumber(autoSale.fromHour) or 0
    local toHour = tonumber(autoSale.toHour) or 24
    hour = tonumber(hour) or 0
    if fromHour == toHour then return true end
    if fromHour < toHour then return hour >= fromHour and hour < toHour end
    return hour >= fromHour or hour < toHour
end

---@class PurchaseCheck
---@field ok boolean
---@field error? string
---@field requiresApproval boolean

---Checks whether a dealership may buy a vehicle at a price.
---@param settings table
---@param vehicle table { category?, engineHealth?, bodyHealth?, registrationStatus? }
---@param price number
---@param ctx { employeeRole?: string, employeeSpentToday?: number, inventoryCount: number, balance?: number }
---@return PurchaseCheck
function DealerRules.checkPurchase(settings, vehicle, price, ctx)
    ctx = ctx or {}
    if not settings.buyEnabled then return { ok = false, error = 'purchases_disabled', requiresApproval = false } end
    if not Rules.isMoney(price) or price <= 0 then return { ok = false, error = 'invalid_amount', requiresApproval = false } end
    if price < settings.minPurchasePrice then return { ok = false, error = 'below_min_price', requiresApproval = false } end
    if price > settings.maxPurchasePrice then return { ok = false, error = 'above_max_price', requiresApproval = false } end
    if not DealerRules.acceptsCategory(settings, vehicle and vehicle.category) then
        return { ok = false, error = 'category_not_accepted', requiresApproval = false }
    end
    if (ctx.inventoryCount or 0) >= settings.maxInventory then
        return { ok = false, error = 'inventory_full', requiresApproval = false }
    end
    local engine = tonumber(vehicle and vehicle.engineHealth)
    local body = tonumber(vehicle and vehicle.bodyHealth)
    local condition = nil
    if engine and body then condition = math.min(engine, body)
    elseif engine then condition = engine
    elseif body then condition = body end
    if condition and condition < (settings.minCondition or 0) then
        return { ok = false, error = 'vehicle_damaged', requiresApproval = false }
    end
    if condition and condition < 25 and settings.allowDamagedVehicles ~= true then
        return { ok = false, error = 'vehicle_damaged', requiresApproval = false }
    end
    if vehicle and vehicle.registrationStatus and vehicle.registrationStatus ~= 'active' and not settings.allowPendingDocuments then
        return { ok = false, error = 'documents_pending', requiresApproval = false }
    end
    local requiresApproval = false
    if settings.requireManagerApproval then requiresApproval = true end
    if settings.approvalThreshold and settings.approvalThreshold > 0 and price > settings.approvalThreshold then
        requiresApproval = true
    end
    local spent = tonumber(ctx.employeeSpentToday) or 0
    if settings.maxEmployeePurchase and settings.maxEmployeePurchase > 0 and spent + price > settings.maxEmployeePurchase then
        requiresApproval = true
    end
    if settings.requireSocietyFunds and ctx.balance ~= nil and price > ctx.balance then
        return { ok = false, error = 'insufficient_funds', requiresApproval = false }
    end
    return { ok = true, requiresApproval = requiresApproval }
end

---@class SaleCheck
---@field ok boolean
---@field error? string
---@field requiresApproval boolean
---@field discountPercent number

---Checks whether a dealership may sell an inventory vehicle at a price.
---@param settings table
---@param item table { listedPrice: number, minPrice: number }
---@param price number
---@param ctx { canDiscount?: boolean, canApprove?: boolean }
---@return SaleCheck
function DealerRules.checkSale(settings, item, price, ctx)
    ctx = ctx or {}
    if not settings.sellEnabled then return { ok = false, error = 'sales_disabled', requiresApproval = false, discountPercent = 0 } end
    if not Rules.isMoney(price) or price <= 0 then return { ok = false, error = 'invalid_amount', requiresApproval = false, discountPercent = 0 } end
    if price < settings.minSalePrice then return { ok = false, error = 'below_min_price', requiresApproval = false, discountPercent = 0 } end
    if price > settings.maxSalePrice then return { ok = false, error = 'above_max_price', requiresApproval = false, discountPercent = 0 } end
    local listed = tonumber(item and item.listedPrice) or 0
    local minPrice = tonumber(item and item.minPrice) or 0
    if minPrice > 0 and price < minPrice then
        return { ok = false, error = 'below_min_price', requiresApproval = true, discountPercent = 0 }
    end
    local discountPercent = 0
    if listed > 0 and price < listed then
        discountPercent = (listed - price) / listed * 100
    end
    local requiresApproval = false
    if discountPercent > settings.maxEmployeeDiscountPercent then
        if not ctx.canApprove then
            return { ok = false, error = 'needs_approval', requiresApproval = true, discountPercent = discountPercent }
        end
        requiresApproval = true
    end
    if discountPercent > settings.discountMaxPercent then
        return { ok = false, error = 'discount_too_high', requiresApproval = true, discountPercent = discountPercent }
    end
    if price < listed and not ctx.canDiscount and discountPercent > 0 then
        return { ok = false, error = 'forbidden', requiresApproval = false, discountPercent = discountPercent }
    end
    return { ok = true, requiresApproval = requiresApproval, discountPercent = math.floor(discountPercent * 100 + 0.5) / 100 }
end

---@param slots table[] existing slots
---@param maxSlots number
---@return boolean
function DealerRules.canAddSlot(slots, maxSlots)
    return #(slots or {}) < (maxSlots or 40)
end

---Validates the dealer draft payload received from the creator.
---@param payload table
---@return boolean ok, string|nil error
function DealerRules.validateProfile(payload)
    if type(payload) ~= 'table' then return false, 'invalid_payload' end
    local name = type(payload.name) == 'string' and payload.name:match('^%s*(.-)%s*$') or ''
    if #name < 2 or #name > (Config.Business.limits.maxNameLength or 80) then return false, 'invalid_name' end
    local description = payload.description
    if description ~= nil and (type(description) ~= 'string' or #description > (Config.Business.limits.maxDescriptionLength or 600)) then
        return false, 'invalid_description'
    end
    if not DealerRules.validAccent(payload.accent) then return false, 'invalid_color' end
    if not DealerRules.validLogo(payload.logo) then return false, 'invalid_logo' end
    return true, nil
end

---Normalizes a brand color to lowercase `#rrggbb`. Empty or missing means "no accent".
---@param value any
---@return string|nil hex nil when the value is not a valid color
function DealerRules.normalizeAccent(value)
    if value == nil then return '' end
    if type(value) ~= 'string' then return nil end
    local trimmed = value:match('^%s*(.-)%s*$')
    if trimmed == '' then return '' end
    local digits = trimmed:match('^#(%x%x%x%x%x%x)$')
    if digits then return '#' .. digits:lower() end
    local short = trimmed:match('^#(%x%x%x)$')
    if short then
        return '#' .. short:gsub('.', function(c) return (c .. c):lower() end)
    end
    return nil
end

---@param value any
---@return boolean
function DealerRules.validAccent(value)
    return DealerRules.normalizeAccent(value) ~= nil
end

---Normalizes a logo address: https or nui only, no whitespace, quotes or markup. Empty means "no logo".
---@param value any
---@return string|nil url nil when the value is not an accepted address
function DealerRules.normalizeLogo(value)
    if value == nil then return '' end
    if type(value) ~= 'string' then return nil end
    local trimmed = value:match('^%s*(.-)%s*$')
    if trimmed == '' then return '' end
    if #trimmed > 255 then return nil end
    if trimmed:find('[%s%c"\'<>`\\]') then return nil end
    local lowered = trimmed:lower()
    if lowered:sub(1, 8) ~= 'https://' and lowered:sub(1, 6) ~= 'nui://' then return nil end
    return trimmed
end

---@param value any
---@return boolean
function DealerRules.validLogo(value)
    return DealerRules.normalizeLogo(value) ~= nil
end

---Allowed payment methods for a dealership transaction.
---@param method string
---@return boolean
function DealerRules.validPaymentMethod(method)
    return method == 'bank' or method == 'cash' or method == 'society'
end

---Positions that set prices or handle money see what the dealership paid; the rest do not need it.
---@param permissions table<string, boolean>
---@return boolean
function DealerRules.seesCost(permissions)
    return permissions.view_finance == true or permissions.buy_vehicles == true or permissions.edit_prices == true
end

---Removes from the dealership view what the viewer's position does not manage.
---@param view table DealerService:staffView result
---@param permissions table<string, boolean>
---@return table
function DealerRules.redactStaffView(view, permissions)
    if not permissions.view_finance then view.balance = nil end
    if not (permissions.view_finance or permissions.edit_settings or permissions.configure_commissions) and view.settings then
        view.settings.commission = nil
    end
    if not permissions.edit_settings then view.draft = nil end
    return view
end

---@param value any
---@return number
function DealerRules.hourOf(value)
    local date = os.date('*t', tonumber(value) or os.time())
    return date.hour or 0
end
