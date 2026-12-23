-- custom/framework/client/esx.lua — ESX Legacy client adapter.
if Integrations.framework ~= 'esx' then return end

local ESX = exports.es_extended:getSharedObject()
local resource = cache.resource

Framework = { name = 'esx' }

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

function Framework.getPlayerData()
    local data = ESX.GetPlayerData()
    if not data or not data.identifier then return nil end
    return {
        identifier = data.identifier,
        name = data.name or ('%s %s'):format(data.firstName or '', data.lastName or ''):match('^%s*(.-)%s*$'),
        job = normalizeJob(data.job),
    }
end

function Framework.isLoggedIn()
    return ESX.IsPlayerLoaded()
end

function Framework.getJob()
    local data = ESX.GetPlayerData()
    return normalizeJob(data and data.job)
end

local function emit(name, ...)
    TriggerEvent(('%s:client:%s'):format(resource, name), ...)
end

RegisterNetEvent('esx:playerLoaded', function()
    emit('playerLoaded', Framework.getPlayerData())
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    emit('playerUnloaded')
end)

RegisterNetEvent('esx:setJob', function(job)
    emit('jobUpdated', normalizeJob(job))
end)

AddEventHandler('onClientResourceStart', function(name)
    if name ~= resource or not Framework.isLoggedIn() then return end
    emit('playerLoaded', Framework.getPlayerData())
end)
