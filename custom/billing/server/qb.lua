-- custom/billing/server/qb.lua - society account through qb-management (`GetAccount`, `AddMoney`, `RemoveMoney`).
if Integrations.billing ~= 'qb-management' then return end

Billing = { name = 'qb-management' }

local function accountOf(dealer)
    return dealer.societyAccount ~= '' and dealer.societyAccount or dealer.society
end

function Billing.getBalance(dealer)
    local society = accountOf(dealer)
    if society == '' then return 0 end
    local ok, balance = pcall(function()
        return exports['qb-management']:GetAccount(society)
    end)
    if not ok then return 0 end
    return math.floor(tonumber(balance) or 0)
end

function Billing.addMoney(dealer, amount, reason)
    local society, value = accountOf(dealer), math.floor(tonumber(amount) or 0)
    if society == '' or value <= 0 then return false, nil end
    local ok, result = pcall(function()
        return exports['qb-management']:AddMoney(society, value, reason)
    end)
    if not ok or result == false then return false, nil end
    return true, Billing.getBalance(dealer)
end

function Billing.removeMoney(dealer, amount, reason)
    local society, value = accountOf(dealer), math.floor(tonumber(amount) or 0)
    if society == '' or value <= 0 then return false, nil end
    if Billing.getBalance(dealer) < value then return false, nil end
    local ok, result = pcall(function()
        return exports['qb-management']:RemoveMoney(society, value, reason)
    end)
    if not ok or result == false then return false, nil end
    return true, Billing.getBalance(dealer)
end
