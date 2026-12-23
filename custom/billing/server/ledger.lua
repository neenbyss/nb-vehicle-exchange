-- custom/billing/server/ledger.lua - internal business ledger stored with each dealership. Default when no
-- society account resource is installed: the balance lives in the dealership row and every change is a movement.
if Integrations.billing ~= 'ledger' then return end

Billing = { name = 'ledger' }

function Billing.getBalance(dealer)
    return DealerRepository.getBalance(dealer.id)
end

function Billing.addMoney(dealer, amount, reason)
    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 then return false, nil end
    local balance = DealerRepository.applyBalance(dealer.id, value)
    return balance ~= nil, balance
end

function Billing.removeMoney(dealer, amount, reason)
    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 then return false, nil end
    local balance = DealerRepository.applyBalance(dealer.id, -value)
    return balance ~= nil, balance
end
