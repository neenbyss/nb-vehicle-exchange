-- custom/framework/server/standalone.lua — no framework: identity from the license, money disabled.
if Integrations.framework ~= 'standalone' then return end

local resource = cache.resource

Framework = { name = 'standalone' }

function Framework.getIdentifier(src)
    return GetPlayerIdentifierByType(tostring(src), 'license')
end

function Framework.getName(src)
    return GetPlayerName(tostring(src))
end

function Framework.getJob()
    return { name = 'unemployed', label = 'unemployed', grade = { level = 0, name = 'none' }, onDuty = true, isBoss = false }
end

function Framework.getGang()
    return nil
end

function Framework.getMoney()
    return 0
end

function Framework.addMoney()
    return false
end

function Framework.removeMoney()
    return false
end

function Framework.registerUsableItem()
    return false
end

function Framework.getSourceFromIdentifier(identifier)
    for _, src in ipairs(GetPlayers()) do
        if GetPlayerIdentifierByType(src, 'license') == identifier then return tonumber(src) end
    end
    return nil
end

function Framework.getPlayers()
    local list = {}
    for _, src in ipairs(GetPlayers()) do list[#list + 1] = tonumber(src) end
    return list
end

AddEventHandler('playerJoining', function()
    TriggerEvent(('%s:server:playerLoaded'):format(resource), source)
end)

AddEventHandler('playerDropped', function()
    TriggerEvent(('%s:server:playerUnloaded'):format(resource), source)
end)
