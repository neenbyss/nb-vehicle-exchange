-- server/services/finance.lua - dealership account, movements, commission payouts, withdrawals and adjustments.
FinanceService = {}
FinanceService.__index = FinanceService

function FinanceService.new(deps)
    return setmetatable({
        finance = deps.finance,
        dealers = deps.dealers,
        employees = deps.employees,
        audit = deps.audit,
        reversing = {},
    }, FinanceService)
end

local function now()
    return os.time()
end

---@param dealer table
---@return number
function FinanceService:balance(dealer)
    return Billing.getBalance(dealer)
end

---@param dealerId number
---@param filters table|nil
---@return table[] movements, number total
function FinanceService:movements(dealerId, filters)
    local query = { dealerId = dealerId, type = filters and filters.type or nil, from = filters and filters.from or nil, to = filters and filters.to or nil, limit = filters and filters.limit or 80, offset = filters and filters.offset or 0 }
    return self.finance.listMovements(query)
end

---@param dealerId number
---@return table { pending, paid, cancelled }
function FinanceService:commissionTotals(dealerId)
    return self.finance.commissionTotals(dealerId)
end

---@param dealerId number
---@param filters table|nil
---@return table[] commissions, number total
function FinanceService:commissions(dealerId, filters)
    local query = { dealerId = dealerId, status = filters and filters.status or nil, employeeIdentifier = filters and filters.employeeIdentifier or nil, limit = filters and filters.limit or 100, offset = filters and filters.offset or 0 }
    return self.finance.listCommissions(query)
end

---Pays one or more pending commissions. A paid commission can never be paid twice.
---@param src number
---@param dealerId number
---@param commissionIds number[]
---@return table envelope
function FinanceService:payCommissions(src, dealerId, commissionIds)
    local actor, actorIdentifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(actor, 'pay_commissions')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if type(commissionIds) ~= 'table' or #commissionIds == 0 then return { success = false, error = 'invalid_payload' } end
    if #commissionIds > 50 then return { success = false, error = 'invalid_payload' } end

    local paid, failed = {}, {}
    local payerName = actor.name or actorIdentifier
    for _, id in ipairs(commissionIds) do
        local commission = self.finance.getCommission(tonumber(id) or 0)
        local entry = { id = tonumber(id) or 0 }
        if not commission or commission.dealerId ~= dealerId then
            entry.error = 'commission_missing'
        elseif commission.status ~= 'pending' then
            entry.error = 'commission_already_paid'
        else
            local employeeSrc = commission.employeeIdentifier and Framework.getSourceFromIdentifier(commission.employeeIdentifier)
            if not employeeSrc then
                entry.error = 'employee_offline'
            else
                local removed = Billing.removeMoney(dealer, commission.amount, ('commission:%d'):format(commission.id))
                if not removed then
                    entry.error = 'insufficient_funds'
                else
                    local credited = Framework.addMoney(employeeSrc, 'bank', commission.amount, ('commission:%d'):format(commission.id))
                    if not credited then
                        Billing.addMoney(dealer, commission.amount, 'commission_reversal')
                        entry.error = 'payment_failed'
                    else
                        local marked = self.finance.payCommission(commission.id, payerName)
                        if not marked then
                            Framework.removeMoney(employeeSrc, 'bank', commission.amount, 'commission_reversal')
                            Billing.addMoney(dealer, commission.amount, 'commission_reversal')
                            entry.error = 'commission_already_paid'
                        else
                            local balanceAfter = Billing.getBalance(dealer)
                            local movementId = self.finance.addMovement({
                                dealerId = dealerId, type = 'commission_paid', amount = -commission.amount,
                                balanceAfter = balanceAfter, referenceType = 'commission', referenceId = commission.id,
                                contractId = commission.contractId, employeeId = commission.employeeId,
                                description = 'commission_paid',
                                meta = { employee = commission.employeeName, ruleType = commission.ruleType, rate = commission.rate },
                            })
                            if movementId then self.finance.setCommissionMovement(commission.id, movementId) end
                            entry.paid = true
                            paid[#paid + 1] = entry
                        end
                    end
                end
            end
        end
        if not entry.paid then failed[#failed + 1] = entry end
    end

    if #paid > 0 then
        self.audit:log(src, 'commissions_paid', {
            referenceType = 'dealer', referenceId = dealerId,
            after = { paid = #paid, failed = #failed },
        })
    end
    return { success = #paid > 0 or #failed == 0, data = { paid = paid, failed = failed }, error = (#paid == 0 and failed[1] and failed[1].error) or nil }
end

---Withdraws money from the dealership account to the owner's bank account.
---@param src number
---@param dealerId number
---@param amount number
---@param reason string|nil
---@return table envelope
function FinanceService:withdraw(src, dealerId, amount, reason)
    local actor, actorIdentifier = self.employees:fromSource(src, dealerId)
    local ok, err = self.employees:require(actor, 'withdraw_funds')
    if not ok then return { success = false, error = err } end
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if not Rules.isMoney(amount) or amount <= 0 then return { success = false, error = 'invalid_amount' } end
    local ownerSrc = dealer.ownerIdentifier and Framework.getSourceFromIdentifier(dealer.ownerIdentifier)
    if not ownerSrc then return { success = false, error = 'owner_offline' } end
    local balance = Billing.getBalance(dealer)
    if balance < amount then return { success = false, error = 'insufficient_funds' } end
    if not Billing.removeMoney(dealer, amount, 'dealer_withdrawal') then
        return { success = false, error = 'insufficient_funds' }
    end
    if not Framework.addMoney(ownerSrc, 'bank', amount, ('withdrawal:%d'):format(dealerId)) then
        Billing.addMoney(dealer, amount, 'withdrawal_reversal')
        return { success = false, error = 'payment_failed' }
    end
    local balanceAfter = Billing.getBalance(dealer)
    self.finance.addMovement({
        dealerId = dealerId, type = 'withdrawal', amount = -amount, balanceAfter = balanceAfter,
        referenceType = 'dealer', referenceId = dealerId, description = 'withdrawal',
        meta = { by = actorIdentifier, reason = reason, owner = dealer.ownerName },
    })
    self.audit:log(src, 'funds_withdrawn', {
        reason = reason, referenceType = 'dealer', referenceId = dealerId,
        before = { balance = balance }, after = { balance = balanceAfter, amount = amount },
    })
    return { success = true, data = { balance = balanceAfter, amount = amount } }
end

---Administrative adjustment of the dealership balance. Always audited.
---@param src number
---@param dealerId number
---@param amount number positive credit, negative debit
---@param reason string
---@return table envelope
function FinanceService:adjust(src, dealerId, amount, reason)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if type(amount) ~= 'number' or amount == 0 or math.floor(amount) ~= amount then return { success = false, error = 'invalid_amount' } end
    if type(reason) ~= 'string' or #reason < 3 then return { success = false, error = 'reason_required' } end
    local before = Billing.getBalance(dealer)
    local ok, balanceAfter
    if amount > 0 then ok, balanceAfter = Billing.addMoney(dealer, amount, 'adjustment')
    else ok, balanceAfter = Billing.removeMoney(dealer, -amount, 'adjustment') end
    if not ok then return { success = false, error = 'insufficient_funds' } end
    self.finance.addMovement({
        dealerId = dealerId, type = 'adjustment', amount = amount, balanceAfter = balanceAfter,
        referenceType = 'dealer', referenceId = dealerId, description = 'adjustment', meta = { reason = reason },
    })
    self.audit:log(src, 'funds_adjusted', {
        reason = reason, referenceType = 'dealer', referenceId = dealerId,
        before = { balance = before }, after = { balance = balanceAfter, amount = amount },
    })
    return { success = true, data = { balance = balanceAfter } }
end

---Reverses a movement with the opposite amount. Administrative action with audit trail.
---@param src number
---@param movementId number
---@param reason string
---@return table envelope
function FinanceService:reverseMovement(src, movementId, reason)
    if self.reversing[movementId] then return { success = false, error = 'operation_in_progress' } end
    self.reversing[movementId] = true
    local ok, result = pcall(self.applyReversal, self, src, movementId, reason)
    self.reversing[movementId] = nil
    if not ok then error(result, 0) end
    return result
end

function FinanceService:applyReversal(src, movementId, reason)
    local movement = self.finance.getMovement(movementId)
    if not movement then return { success = false, error = 'movement_missing' } end
    if type(reason) ~= 'string' or #reason < 3 then return { success = false, error = 'reason_required' } end
    if movement.type == 'reversal' or self.finance.isReversed(movement.id) then return { success = false, error = 'already_reversed' } end
    local dealer = self.dealers.get(movement.dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local delta = -movement.amount
    local ok, balanceAfter
    if delta > 0 then ok, balanceAfter = Billing.addMoney(dealer, delta, 'reversal')
    else ok, balanceAfter = Billing.removeMoney(dealer, -delta, 'reversal') end
    if not ok then return { success = false, error = 'insufficient_funds' } end
    self.finance.addMovement({
        dealerId = movement.dealerId, type = 'reversal', amount = delta, balanceAfter = balanceAfter,
        referenceType = 'movement', referenceId = movement.id, contractId = movement.contractId,
        employeeId = movement.employeeId, description = 'reversal', meta = { reason = reason, original = movement.id },
    })
    self.audit:log(src, 'movement_reversed', {
        reason = reason, referenceType = 'movement', referenceId = movement.id,
        before = { amount = movement.amount }, after = { amount = delta, balance = balanceAfter },
    })
    return { success = true, data = { balance = balanceAfter } }
end
