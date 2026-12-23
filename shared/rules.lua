-- shared/rules.lua - pure helpers and shared vocabularies used by the client, the server and the tests.
Rules = {}

Rules.NEGOTIATION_STATUSES = { 'pending', 'negotiating', 'price_agreed', 'pending_signature', 'completed', 'rejected', 'cancelled', 'expired' }
Rules.OPEN_NEGOTIATION_STATUSES = { pending = true, negotiating = true, price_agreed = true, pending_signature = true }
Rules.CONTRACT_TYPES = { 'player_sale', 'dealer_purchase', 'dealer_sale', 'consignment', 'consignment_cancel' }
Rules.CONTRACT_STATUSES = { 'pending_signature', 'completed', 'cancelled', 'superseded', 'expired' }
Rules.INVENTORY_STATUSES = { 'available', 'reserved', 'negotiating', 'sold', 'withdrawn', 'pending_receipt', 'consignment' }
Rules.INVENTORY_CLOSED = { sold = true, withdrawn = true }
Rules.EMPLOYEE_STATUSES = { 'active', 'suspended', 'fired' }
Rules.DEALER_STATUSES = { 'draft', 'published', 'disabled' }
Rules.VEHICLE_EVENT_TYPES = {
    'registered', 'imported', 'purchase', 'sale', 'transfer', 'dealer_intake', 'dealer_out',
    'consignment_start', 'consignment_end', 'plate_change', 'admin_correction', 'integration',
}
Rules.MOVEMENT_TYPES = {
    'vehicle_purchase', 'vehicle_sale', 'commission_generated', 'commission_paid', 'consignment_income',
    'consignment_payout', 'adjustment', 'reversal', 'withdrawal', 'deposit',
}

local VEHICLE_CLASS_CATEGORY = {
    [0] = 'compact', [1] = 'sedan', [2] = 'suv', [3] = 'coupe', [4] = 'muscle', [5] = 'sports_classic',
    [6] = 'sports', [7] = 'super', [8] = 'motorcycle', [9] = 'offroad', [10] = 'industrial', [11] = 'utility',
    [12] = 'van', [13] = 'bicycle', [14] = 'boat', [15] = 'helicopter', [16] = 'plane', [17] = 'service',
    [18] = 'emergency', [19] = 'military', [20] = 'commercial', [21] = 'train',
}

---Normalizes a plate for comparison and storage keys: uppercase alphanumerics only, 8 characters max.
---@param plate any
---@return string
function Rules.normalizePlate(plate)
    if type(plate) ~= 'string' then return '' end
    local clean = plate:upper():gsub('[^A-Z0-9]', '')
    return clean:sub(1, 8)
end

---Display form of a plate: uppercase, trimmed, single spaces, 12 characters max.
---@param plate any
---@return string
function Rules.displayPlate(plate)
    if type(plate) ~= 'string' then return '' end
    local clean = plate:upper():gsub('%s+', ' '):match('^%s*(.-)%s*$') or ''
    return clean:sub(1, 12)
end

---@param plate any
---@return boolean
function Rules.validPlate(plate)
    if type(plate) ~= 'string' then return false end
    local norm = plate:upper():gsub('[^A-Z0-9]', '')
    return #norm >= 2 and #norm <= 8
end

---@param amount any
---@return boolean
function Rules.isMoney(amount)
    return type(amount) == 'number' and amount == amount and amount >= 0 and amount <= 1e12 and math.floor(amount) == amount
end

---@param value any
---@return number
function Rules.round(value)
    local n = tonumber(value) or 0
    if n >= 0 then return math.floor(n + 0.5) end
    return math.ceil(n - 0.5)
end

---@param value number
---@param min number
---@param max number
---@return number
function Rules.clamp(value, min, max)
    if value < min then return min end
    if value > max then return max end
    return value
end

---@param class any
---@return string
function Rules.categoryFromClass(class)
    return VEHICLE_CLASS_CATEGORY[tonumber(class) or -1] or 'other'
end

---Permission check for a dealership role. The owner always has every permission; an employee override
---(true/false) wins over the role defaults from Config.Business.rolePermissions.
---@param role string
---@param permission string
---@param overrides table|nil map permission -> boolean
---@return boolean
function Rules.dealerCan(role, permission, overrides)
    if role == 'owner' then return true end
    if type(overrides) == 'table' and overrides[permission] ~= nil then
        return overrides[permission] == true
    end
    local defaults = (Config.Business and Config.Business.rolePermissions or {})[role]
    if not defaults then return false end
    for _, perm in ipairs(defaults) do
        if perm == '*' or perm == permission then return true end
    end
    return false
end

---Returns the condition bucket used by the interface.
---@param health number|nil
---@return string
function Rules.conditionBucket(health)
    local value = tonumber(health)
    if not value then return 'unknown' end
    if value >= 85 then return 'excellent' end
    if value >= 65 then return 'good' end
    if value >= 40 then return 'fair' end
    return 'poor'
end

---True when the negotiation is still open for action (not finished).
---@param status string
---@return boolean
function Rules.isOpenNegotiation(status)
    return Rules.OPEN_NEGOTIATION_STATUSES[status] == true
end

---Alias kept for callers that read the full name.
function Rules.isOpenNegotiationStatus(status)
    return Rules.isOpenNegotiation(status)
end

---Negotiation status shown in the interface for a given offer state.
---@param negotiation table
---@param now number epoch seconds
---@return string
function Rules.effectiveNegotiationStatus(negotiation, now)
    local status = negotiation.status
    if Rules.isOpenNegotiationStatus(status) and status ~= 'pending_signature' and negotiation.expiresAt then
        local expires = tonumber(negotiation.expiresAt)
        if expires and expires > 0 and expires <= now then return 'expired' end
    end
    return status
end
