-- client/modules/interaction.lua - interaction with nearby players to start a sale and with a dealership's
-- attention point. The physical showroom targets live in ExhibitionModule.
InteractionModule = {}

local function nearestPlayer(maxDistance)
    local origin = GetEntityCoords(cache.ped)
    local best, bestDistance = nil, maxDistance
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= PlayerId() then
            local ped = GetPlayerPed(player)
            if ped and ped > 0 and DoesEntityExist(ped) and not IsEntityDead(ped) then
                local distance = #(origin - GetEntityCoords(ped))
                if distance <= bestDistance then
                    best, bestDistance = player, distance
                end
            end
        end
    end
    return best, bestDistance
end

---Opens the tablet directly on the sale flow with the nearest player preselected.
function InteractionModule.offerToNearest()
    local player, distance = nearestPlayer(Config.Transfer.playerDistance or 3.0)
    if not player then
        Notify.key('notify.no_player_nearby', nil, 'warning')
        return
    end
    local serverId = GetPlayerServerId(player)
    NUI.open('player', { screen = 'sell', targetSrc = serverId, targetName = GetPlayerName(player), distance = distance })
end

function InteractionModule.start()
    local handled = {}
    local function registerDealer(dealer)
        local attention = dealer.attention
        if not attention then return end
        local targetId = ('dealer_attention:%d'):format(dealer.id)
        if handled[targetId] then return end
        handled[targetId] = true
        Target.addBoxZone(targetId, {
            coords = vec3(attention.x + 0.0, attention.y + 0.0, attention.z + 0.0),
            size = vec3(2.5, 2.5, 2.5),
        }, {
            {
                name = ('%s_open'):format(targetId),
                label = L('target.open_dealer', { dealer = dealer.name }),
                icon = 'fa-solid fa-store',
                distance = Config.Transfer.dealerDistance or 4.0,
                onSelect = function()
                    NUI.open('player', { screen = 'catalog', dealerId = dealer.id })
                end,
            },
            {
                name = ('%s_attention'):format(targetId),
                label = L('target.request_attention'),
                icon = 'fa-solid fa-bell',
                distance = Config.Transfer.dealerDistance or 4.0,
                onSelect = function()
                    TriggerServerEvent('nb-vehicle-exchange:server:requestAttention', dealer.id)
                end,
            },
        })
    end

    local function refresh()
        local result = Rpc.request('getExhibition', {}, 5000)
        if result and result.success and result.data then
            for _, dealer in ipairs(result.data.dealers or {}) do registerDealer(dealer) end
        end
    end

    refresh()
    RegisterNetEvent(('nb-vehicle-exchange:client:exhibitionChanged'), refresh)
    AddEventHandler(('nb-vehicle-exchange:client:playerLoaded'), refresh)

    Lifecycle.OnCleanup(function()
        Target.removeAll()
    end)
end
