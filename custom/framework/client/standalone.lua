-- custom/framework/client/standalone.lua — no framework: the player counts as loaded once the session starts.
if Integrations.framework ~= 'standalone' then return end

local resource = cache.resource

Framework = { name = 'standalone' }

local unemployed = { name = 'unemployed', label = 'unemployed', grade = { level = 0, name = 'none' }, onDuty = true, isBoss = false }

function Framework.getPlayerData()
    return { identifier = tostring(cache.serverId), name = GetPlayerName(cache.playerId), job = unemployed }
end

function Framework.isLoggedIn()
    return NetworkIsSessionStarted()
end

function Framework.getJob()
    return unemployed
end

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    TriggerEvent(('%s:client:playerLoaded'):format(resource), Framework.getPlayerData())
end)
