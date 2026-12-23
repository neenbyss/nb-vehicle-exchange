-- custom/framework/client/qbx.lua — Qbox client adapter.
if Integrations.framework ~= 'qbx' then return end

local qbx = exports.qbx_core
local resource = cache.resource

Framework = { name = 'qbx' }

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

function Framework.getPlayerData()
    local data = qbx:GetPlayerData()
    if not data or not data.citizenid then return nil end
    local info = data.charinfo or {}
    return {
        identifier = data.citizenid,
        name = ('%s %s'):format(info.firstname or '', info.lastname or ''):match('^%s*(.-)%s*$'),
        job = normalizeJob(data.job),
    }
end

function Framework.isLoggedIn()
    return LocalPlayer.state.isLoggedIn == true
end

function Framework.getJob()
    local data = qbx:GetPlayerData()
    return normalizeJob(data and data.job)
end

local function emit(name, ...)
    TriggerEvent(('%s:client:%s'):format(resource, name), ...)
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    emit('playerLoaded', Framework.getPlayerData())
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    emit('playerUnloaded')
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    emit('jobUpdated', normalizeJob(job))
end)

AddEventHandler('onClientResourceStart', function(name)
    if name ~= resource or not Framework.isLoggedIn() then return end
    emit('playerLoaded', Framework.getPlayerData())
end)
