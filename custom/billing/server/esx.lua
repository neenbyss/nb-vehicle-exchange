-- custom/billing/server/esx.lua - society account through esx_addonaccount (`esx_addonaccount:getSharedAccount`).
if Integrations.billing ~= 'esx_addonaccount' then return end

Billing = { name = 'esx_addonaccount' }

local function accountOf(dealer)
    return dealer.societyAccount ~= '' and dealer.societyAccount or dealer.society
end

local function withAccount(society, fn)
    local done, result = false, nil
    TriggerEvent('esx_addonaccount:getSharedAccount', society, function(account)
        if account then result = fn(account) end
        done = true
    end)
    if not done then return nil end
    return result
end

function Billing.getBalance(dealer)
    local society = accountOf(dealer)
    if society == '' then return 0 end
    return tonumber(withAccount(society, function(account) return account.money end)) or 0
end

function Billing.addMoney(dealer, amount, reason)
    local society, value = accountOf(dealer), math.floor(tonumber(amount) or 0)
    if society == '' or value <= 0 then return false, nil end
    local ok = withAccount(society, function(account)
        account.addMoney(value, reason or cache.resource)
        return true
    end)
    if not ok then return false, nil end
    return true, Billing.getBalance(dealer)
end

function Billing.removeMoney(dealer, amount, reason)
    local society, value = accountOf(dealer), math.floor(tonumber(amount) or 0)
    if society == '' or value <= 0 then return false, nil end
    local ok = withAccount(society, function(account)
        if (tonumber(account.money) or 0) < value then return false end
        account.removeMoney(value, reason or cache.resource)
        return true
    end)
    if not ok then return false, nil end
    return true, Billing.getBalance(dealer)
end
