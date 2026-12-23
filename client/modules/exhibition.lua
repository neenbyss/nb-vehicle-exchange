-- client/modules/exhibition.lua - physical showroom: local display vehicles at real inventory slots and the
-- information shown when a player approaches. Everything is local and cleaned on exit or resource stop.
ExhibitionModule = {}

local dealers = {}
local currency = Config.Business.currency or '$'
local spawned = {}
local points = {}
local activeDealer = nil

local function formatMoney(amount)
    local value = math.floor(tonumber(amount) or 0)
    local text = tostring(value)
    local result = ''
    while #text > 3 do
        result = ',' .. text:sub(-3) .. result
        text = text:sub(1, -4)
    end
    return currency .. text .. result
end

local function deleteSlotVehicle(slotId)
    local entity = spawned[slotId]
    if entity then
        spawned[slotId] = nil
        if DoesEntityExist(entity) then
            SetEntityAsMissionEntity(entity, true, true)
            DeleteEntity(entity)
        end
    end
end

local function deleteAllVehicles()
    for slotId in pairs(spawned) do deleteSlotVehicle(slotId) end
end

local function removeTargets()
    for _, point in ipairs(points) do
        if point.targetId then Target.remove(point.targetId) end
        if point.point then point.point:remove() end
    end
    points = {}
end

local function spawnSlotVehicle(dealer, slot)
    if spawned[slot.slotId] then return end
    local coords = slot.coords
    if not coords then return end
    local model = slot.vehicle and slot.vehicle.model
    if type(model) ~= 'string' or model == '' then return end
    local ok = pcall(function() lib.requestModel(model, 5000) end)
    if not ok then return end
    local entity = CreateVehicle(model, coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, tonumber(slot.heading) or 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not entity or entity == 0 then return end
    SetEntityAsMissionEntity(entity, true, true)
    FreezeEntityPosition(entity, true)
    SetVehicleDoorsLocked(entity, 2)
    SetVehicleCanBeTargetted(entity, false)
    SetEntityInvincible(entity, true)
    SetVehicleEngineOn(entity, false, true, true)
    if slot.vehicle.engineHealth or slot.vehicle.bodyHealth then
        local health = math.min(tonumber(slot.vehicle.engineHealth) or 1000, tonumber(slot.vehicle.bodyHealth) or 1000)
        SetVehicleBodyHealth(entity, 1000.0 * (health / 100))
        SetVehicleEngineHealth(entity, 1000.0 * ((tonumber(slot.vehicle.engineHealth) or 100) / 100))
    end
    spawned[slot.slotId] = entity
    Lifecycle.TrackVehicle(entity)
end

local function displayText(dealer, slot)
    local display = dealer.display or {}
    local lines = {}
    if display.showModel ~= false then
        lines[#lines + 1] = slot.vehicle.modelLabel or slot.vehicle.model or ''
    end
    if display.showPrice ~= false then
        lines[#lines + 1] = formatMoney(slot.vehicle.listedPrice)
    end
    if display.showMileage ~= false and slot.vehicle.mileage then
        lines[#lines + 1] = L('showroom.mileage', { km = slot.vehicle.mileage })
    end
    if display.showCondition ~= false then
        local engine = Rules.conditionBucket(slot.vehicle.engineHealth)
        local body = Rules.conditionBucket(slot.vehicle.bodyHealth)
        lines[#lines + 1] = L('showroom.condition', { engine = L('condition.' .. engine), body = L('condition.' .. body) })
    end
    if display.showAvailability ~= false then
        lines[#lines + 1] = L(slot.source == 'consignment' and 'status.inventory.consignment' or 'status.inventory.available')
    end
    return table.concat(lines, '  ·  ')
end

local function buildDealerPoints(dealer)
    for _, slot in ipairs(dealer.slots or {}) do
        local coords = slot.coords
        if coords then
            local targetId = ('exhibition:%d:%d'):format(dealer.id, slot.slotId)
            local info = displayText(dealer, slot)
            local options = {
                {
                    name = ('%s_view'):format(targetId),
                    label = info,
                    icon = 'fa-solid fa-car',
                    distance = Config.Transfer.showroomDistance or 12.0,
                    onSelect = function()
                        NUI.open('player', { screen = 'catalogItem', dealerId = dealer.id, inventoryId = slot.inventoryId })
                    end,
                },
            }
            if (dealer.display and dealer.display.showRequest ~= false) then
                options[#options + 1] = {
                    name = ('%s_attention'):format(targetId),
                    label = L('target.request_attention'),
                    icon = 'fa-solid fa-bell',
                    distance = Config.Transfer.showroomDistance or 12.0,
                    onSelect = function()
                        TriggerServerEvent('nb-vehicle-exchange:server:requestAttention', dealer.id)
                    end,
                }
            end
            Target.addBoxZone(targetId, {
                coords = vec3(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0),
                size = vec3(3.0, 3.0, 2.5),
            }, options)
            points[#points + 1] = { targetId = targetId }
        end
    end
end

local function enterDealer(dealer)
    if activeDealer == dealer.id then return end
    activeDealer = dealer.id
    for _, slot in ipairs(dealer.slots or {}) do spawnSlotVehicle(dealer, slot) end
    buildDealerPoints(dealer)
end

local function leaveDealer(dealerId)
    if activeDealer ~= dealerId then return end
    activeDealer = nil
    deleteAllVehicles()
    removeTargets()
end

local function apply(data)
    local previous = {}
    for _, point in ipairs(points) do
        if point.targetId then Target.remove(point.targetId) end
    end
    points = {}
    deleteAllVehicles()
    activeDealer = nil
    dealers = {}
    currency = data.currency or currency
    for _, dealer in ipairs(data.dealers or {}) do
        dealers[#dealers + 1] = dealer
        local center = dealer.attention or (dealer.slots[1] and dealer.slots[1].coords)
        if center then
            local point = lib.points.new({ coords = vec3(center.x + 0.0, center.y + 0.0, center.z + 0.0), distance = 90.0 })
            function point:onEnter() enterDealer(dealer) end
            function point:onExit() leaveDealer(dealer.id) end
            points[#points + 1] = { point = point }
        end
    end
    -- A dealer whose point is already in range enters immediately.
    for _, dealer in ipairs(dealers) do
        local center = dealer.attention or (dealer.slots[1] and dealer.slots[1].coords)
        if center and #(GetEntityCoords(cache.ped) - vec3(center.x + 0.0, center.y + 0.0, center.z + 0.0)) <= 90.0 then
            enterDealer(dealer)
        end
    end
end

local function refresh()
    local result = Rpc.request('getExhibition', {}, 5000)
    if result and result.success and result.data then apply(result.data) end
end

function ExhibitionModule.refresh()
    refresh()
end

function ExhibitionModule.start()
    refresh()
    RegisterNetEvent(('nb-vehicle-exchange:client:exhibitionChanged'), function()
        refresh()
    end)
    AddEventHandler(('nb-vehicle-exchange:client:playerLoaded'), function()
        refresh()
    end)
    Lifecycle.OnCleanup(function()
        deleteAllVehicles()
        for _, point in ipairs(points) do
            if point.targetId then Target.remove(point.targetId) end
            if point.point then point.point:remove() end
        end
        points = {}
    end)
end
