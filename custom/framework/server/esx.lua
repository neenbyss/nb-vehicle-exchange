-- custom/framework/server/esx.lua — ESX Legacy adapter.
if Integrations.framework ~= 'esx' then return end

local ESX = exports.es_extended:getSharedObject()
local resource = cache.resource

Framework = { name = 'esx' }

local function account(name)
    return name == 'cash' and 'money' or name
end

local function player(src)
    return ESX.GetPlayerFromId(tonumber(src) or -1)
end

local function normalizeJob(job)
    job = job or {}
    local gradeName = job.grade_name or 'none'
    return {
        name = job.name or 'unemployed',
        label = job.label or job.name or 'unemployed',
        grade = { level = tonumber(job.grade) or 0, name = gradeName },
        onDuty = job.onDuty ~= false,
        isBoss = gradeName == 'boss',
    }
end

function Framework.getIdentifier(src)
    local p = player(src)
    return p and p.getIdentifier() or nil
end

function Framework.getName(src)
    local p = player(src)
    return p and p.getName() or nil
end

function Framework.getJob(src)
    local p = player(src)
    return normalizeJob(p and p.getJob())
end

function Framework.getGang()
    return nil
end

function Framework.getMoney(src, accountName)
    local p = player(src)
    local acc = p and p.getAccount(account(accountName))
    return acc and math.floor(tonumber(acc.money) or 0) or 0
end

-- ESX addAccountMoney returns nothing, so success is inferred from the balance delta.
function Framework.addMoney(src, accountName, amount, reason)
    local p, value = player(src), math.floor(tonumber(amount) or 0)
    if not p or value <= 0 then return false end
    local before = Framework.getMoney(src, accountName)
    p.addAccountMoney(account(accountName), value, reason or resource)
    return Framework.getMoney(src, accountName) >= before + value
end

function Framework.removeMoney(src, accountName, amount, reason)
    local p, value = player(src), math.floor(tonumber(amount) or 0)
    if not p or value <= 0 then return false end
    if Framework.getMoney(src, accountName) < value then return false end
    p.removeAccountMoney(account(accountName), value, reason or resource)
    return true
end

function Framework.registerUsableItem(name, cb)
    ESX.RegisterUsableItem(name, function(src, itemName, item)
        cb(src, { name = itemName, slot = item and item.slot, metadata = item and item.metadata or {} })
    end)
end

function Framework.getSourceFromIdentifier(identifier)
    local p = ESX.GetPlayerFromIdentifier(identifier)
    return p and p.source or nil
end

function Framework.getPlayers()
    local list = {}
    for _, p in pairs(ESX.GetExtendedPlayers()) do list[#list + 1] = p.source end
    return list
end

AddEventHandler('esx:playerLoaded', function(src)
    TriggerEvent(('%s:server:playerLoaded'):format(resource), src)
end)

AddEventHandler('esx:playerDropped', function(src)
    TriggerEvent(('%s:server:playerUnloaded'):format(resource), src)
end)
