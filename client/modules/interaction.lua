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

local attentionZones = {}

---Replaces the attention points with the current published dealerships, so moved or disabled ones disappear.
---@param dealers table[] entries of the getExhibition response
function InteractionModule.apply(dealers)
    for _, zoneId in ipairs(attentionZones) do Target.remove(zoneId) end
    attentionZones = {}
    for _, dealer in ipairs(dealers) do
        local attention = dealer.attention
        if attention then
            local zoneId = ('dealer_attention:%d'):format(dealer.id)
            Target.addBoxZone(zoneId, {
                coords = vec3(attention.x + 0.0, attention.y + 0.0, attention.z + 0.0),
                size = vec3(2.5, 2.5, 2.5),
            }, {
                {
                    name = ('%s_open'):format(zoneId),
                    label = L('target.open_dealer', { dealer = dealer.name }),
                    icon = 'fa-solid fa-store',
                    distance = Config.Transfer.dealerDistance or 4.0,
                    onSelect = function()
                        NUI.open('player', { screen = 'catalog', dealerId = dealer.id })
                    end,
                },
                {
                    name = ('%s_attention'):format(zoneId),
                    label = L('target.request_attention'),
                    icon = 'fa-solid fa-bell',
                    distance = Config.Transfer.dealerDistance or 4.0,
                    onSelect = function()
                        TriggerServerEvent('nb-vehicle-exchange:server:requestAttention', dealer.id)
                    end,
                },
            })
            attentionZones[#attentionZones + 1] = zoneId
        end
    end
end

function InteractionModule.start()
    Lifecycle.OnCleanup(function()
        Target.removeAll()
    end)
end
