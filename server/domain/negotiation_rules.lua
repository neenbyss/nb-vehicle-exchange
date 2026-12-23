-- server/domain/negotiation_rules.lua - pure state transitions of a negotiation. No database, no natives.
NegotiationRules = {}

---Sides that take part in each negotiation type.
---player_sale: seller = vehicle owner, buyer = interested player.
---dealer_purchase: seller = vehicle owner, dealer = dealership employee.
---dealer_sale: buyer = client, dealer = dealership employee.
NegotiationRules.PARTICIPANTS = {
    player_sale = { seller = true, buyer = true },
    dealer_purchase = { seller = true, dealer = true },
    dealer_sale = { buyer = true, dealer = true },
    consignment = { seller = true, dealer = true },
    consignment_cancel = { seller = true, dealer = true },
}

---@param negotiationType string
---@param side string
---@return boolean
function NegotiationRules.isParticipant(negotiationType, side)
    local sides = NegotiationRules.PARTICIPANTS[negotiationType]
    return sides ~= nil and sides[side] == true
end

---@param negotiation table
---@param side string
---@return boolean
function NegotiationRules.isOpen(negotiation)
    return Rules.isOpenNegotiation(negotiation.status)
end

---The side that may act now: the counterpart of the last author. When nobody offered yet, any participant.
---@param negotiation table
---@param side string
---@return boolean
function NegotiationRules.canAct(negotiation, side)
    if not NegotiationRules.isOpen(negotiation) then return false end
    if negotiation.status == 'pending_signature' then return false end
    if not NegotiationRules.isParticipant(negotiation.type, side) then return false end
    if negotiation.lastActorSide and negotiation.lastActorSide == side then return false end
    return true
end

---Validates a new amount proposed by a side.
---@param negotiation table
---@param side string
---@param amount any
---@return boolean ok, string|nil error
function NegotiationRules.validateOffer(negotiation, side, amount)
    if not NegotiationRules.isOpen(negotiation) then return false, 'negotiation_closed' end
    if negotiation.status == 'pending_signature' then return false, 'pending_signature' end
    if not NegotiationRules.isParticipant(negotiation.type, side) then return false, 'forbidden' end
    if negotiation.lastActorSide and negotiation.lastActorSide == side then return false, 'not_your_turn' end
    if not Rules.isMoney(amount) or amount <= 0 then return false, 'invalid_amount' end
    return true, nil
end

---@class NegotiationTransition
---@field ok boolean
---@field error? string
---@field status? string
---@field currentPrice? number
---@field lastActorSide? string

---Applies a counter-offer from a side.
---@param negotiation table
---@param side string
---@param amount number
---@return NegotiationTransition
function NegotiationRules.counter(negotiation, side, amount)
    local ok, err = NegotiationRules.validateOffer(negotiation, side, amount)
    if not ok then return { ok = false, error = err } end
    return { ok = true, status = 'negotiating', currentPrice = math.floor(amount), lastActorSide = side }
end

---Applies an acceptance: the actor accepts the price proposed by the counterpart.
---@param negotiation table
---@param side string
---@return NegotiationTransition
function NegotiationRules.accept(negotiation, side)
    if not NegotiationRules.isOpen(negotiation) then return { ok = false, error = 'negotiation_closed' } end
    if negotiation.status == 'pending_signature' then return { ok = false, error = 'pending_signature' } end
    if not NegotiationRules.isParticipant(negotiation.type, side) then return { ok = false, error = 'forbidden' } end
    if negotiation.lastActorSide and negotiation.lastActorSide == side then return { ok = false, error = 'not_your_turn' } end
    if not negotiation.currentPrice or negotiation.currentPrice <= 0 then return { ok = false, error = 'no_offer' } end
    return { ok = true, status = 'price_agreed', currentPrice = negotiation.currentPrice, lastActorSide = side }
end

---Applies a rejection: the negotiation closes.
---@param negotiation table
---@param side string
---@return NegotiationTransition
function NegotiationRules.reject(negotiation, side)
    if not NegotiationRules.isOpen(negotiation) then return { ok = false, error = 'negotiation_closed' } end
    if not NegotiationRules.isParticipant(negotiation.type, side) then return { ok = false, error = 'forbidden' } end
    return { ok = true, status = 'rejected', lastActorSide = side }
end

---Applies a cancellation: either participant can cancel while it is open.
---@param negotiation table
---@param side string
---@return NegotiationTransition
function NegotiationRules.cancel(negotiation, side)
    if not NegotiationRules.isOpen(negotiation) then return { ok = false, error = 'negotiation_closed' } end
    if not NegotiationRules.isParticipant(negotiation.type, side) then return { ok = false, error = 'forbidden' } end
    return { ok = true, status = 'cancelled', lastActorSide = side }
end

---Checks a price against the limits of a dealership deal.
---@param limits table { minPrice?: number, maxPrice?: number, employeeLimit?: number, minAllowed?: number, maxAllowed?: number }
---@param amount number
---@return boolean ok, string|nil error
function NegotiationRules.withinLimits(limits, amount)
    limits = type(limits) == 'table' and limits or {}
    if not Rules.isMoney(amount) or amount <= 0 then return false, 'invalid_amount' end
    if limits.minPrice and amount < limits.minPrice then return false, 'below_min_price' end
    if limits.maxPrice and amount > limits.maxPrice then return false, 'above_max_price' end
    if limits.employeeLimit and amount > limits.employeeLimit then return false, 'needs_approval' end
    if limits.minAllowed and amount < limits.minAllowed then return false, 'below_min_price' end
    if limits.maxAllowed and amount > limits.maxAllowed then return false, 'above_max_price' end
    return true, nil
end
