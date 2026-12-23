-- custom/framework/server/qbx.lua — Qbox adapter. Uses qbx_core exports, never the QBCore compatibility object.
if Integrations.framework ~= 'qbx' then return end

local qbx = exports.qbx_core
local resource = cache.resource

Framework = { name = 'qbx' }

local function account(name)
    return name == 'money' and 'cash' or name
end

local function normalizeJob(job)
    job = job or {}
    local grade = job.grade or {}
    return {
        name = job.name or 'unemployed',
        label = job.label or job.name or 'unemployed',
        grade = { level = tonumber(grade.level) or 0, name = tostring(grade.name or 'none') },
        onDuty = job.onduty == true,
        isBoss = job.isboss == true,
    }
end

local function player(src)
    return qbx:GetPlayer(tonumber(src) or -1)
end

function Framework.getIdentifier(src)
    local p = player(src)
    return p and p.PlayerData.citizenid or nil
end

function Framework.getName(src)
    local p = player(src)
    if not p then return nil end
    local info = p.PlayerData.charinfo or {}
    return ('%s %s'):format(info.firstname or '', info.lastname or ''):match('^%s*(.-)%s*$')
end

function Framework.getJob(src)
    local p = player(src)
    return normalizeJob(p and p.PlayerData.job)
end

function Framework.getGang(src)
    local p = player(src)
    local gang = p and p.PlayerData.gang
    if not gang then return nil end
    local grade = gang.grade or {}
    return {
        name = gang.name,
        label = gang.label,
        grade = { level = tonumber(grade.level) or 0, name = tostring(grade.name or 'none') },
        isBoss = gang.isboss == true,
    }
end

function Framework.getMoney(src, accountName)
    local p = player(src)
    return p and (p.PlayerData.money[account(accountName)] or 0) or 0
end

function Framework.addMoney(src, accountName, amount, reason)
    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 or not player(src) then return false end
    return qbx:AddMoney(src, account(accountName), value, reason or resource) == true
end

function Framework.removeMoney(src, accountName, amount, reason)
    local value = math.floor(tonumber(amount) or 0)
    if value <= 0 or not player(src) then return false end
    return qbx:RemoveMoney(src, account(accountName), value, reason or resource) == true
end

function Framework.registerUsableItem(name, cb)
    qbx:CreateUseableItem(name, function(src, item)
        cb(src, { name = item.name, slot = item.slot, metadata = item.metadata or item.info or {} })
    end)
end

function Framework.getSourceFromIdentifier(identifier)
    local p = qbx:GetPlayerByCitizenId(identifier)
    return p and p.PlayerData.source or nil
end

function Framework.getPlayers()
    local list = {}
    for src in pairs(qbx:GetQBPlayers()) do list[#list + 1] = src end
    return list
end

RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    TriggerEvent(('%s:server:playerLoaded'):format(resource), source)
end)

-- Qbox can run the unload path twice (logout, then drop); internal listeners must be idempotent.
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    TriggerEvent(('%s:server:playerUnloaded'):format(resource), src)
end)
