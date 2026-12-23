-- client/modules/exhibition.lua - physical showroom: local display vehicles at real inventory slots and the
-- information shown when a player approaches. Everything is local and cleaned on exit or resource stop.
ExhibitionModule = {}

local SPAWN_DISTANCE = 90.0

-- One entry per dealership: walking out of one showroom must never touch another one.
local areas = {}
local revision = 0
local currency = Config.Business.currency or '$'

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

local function deleteVehicle(entity)
    if DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

local function unload(area)
    area.generation = area.generation + 1
    for _, entity in ipairs(area.vehicles) do deleteVehicle(entity) end
    for _, zoneId in ipairs(area.zones) do Target.remove(zoneId) end
    area.vehicles, area.zones = {}, {}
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

local function addSlotZone(area, slot)
    local dealer, coords = area.dealer, slot.coords
    local zoneId = ('exhibition:%d:%d'):format(dealer.id, slot.slotId)
    local distance = Config.Transfer.showroomDistance or 12.0
    local options = {
        {
            name = ('%s_view'):format(zoneId),
            label = displayText(dealer, slot),
            icon = 'fa-solid fa-car',
            distance = distance,
            onSelect = function()
                NUI.open('player', { screen = 'catalogItem', dealerId = dealer.id, inventoryId = slot.inventoryId })
            end,
        },
    }
    if not dealer.display or dealer.display.showRequest ~= false then
        options[#options + 1] = {
            name = ('%s_attention'):format(zoneId),
            label = L('target.request_attention'),
            icon = 'fa-solid fa-bell',
            distance = distance,
            onSelect = function()
                TriggerServerEvent('nb-vehicle-exchange:server:requestAttention', dealer.id)
            end,
        }
    end
    Target.addBoxZone(zoneId, {
        coords = vec3(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0),
        size = vec3(3.0, 3.0, 2.5),
    }, options)
    area.zones[#area.zones + 1] = zoneId
end

local function createDisplayVehicle(slot, isCurrent)
    local model = slot.vehicle and slot.vehicle.model
    if type(model) ~= 'string' or model == '' then return nil end
    if not pcall(lib.requestModel, model, 5000) then return nil end
    -- The player may have left while the model was loading.
    if not isCurrent() then
        SetModelAsNoLongerNeeded(model)
        return nil
    end
    local coords = slot.coords
    local entity = CreateVehicle(model, coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, tonumber(slot.heading) or 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not entity or entity == 0 then return nil end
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
    return entity
end

local function load(area)
    unload(area)
    local generation = area.generation
    local function isCurrent() return area.generation == generation end

    local slots = {}
    for _, slot in ipairs(area.dealer.slots or {}) do
        if slot.coords and slot.vehicle then
            slots[#slots + 1] = slot
            addSlotZone(area, slot)
        end
    end

    -- Model loading yields, so it must not run inside the shared lib.points loop.
    CreateThread(function()
        for _, slot in ipairs(slots) do
            if not isCurrent() then return end
            local entity = createDisplayVehicle(slot, isCurrent)
            if entity then area.vehicles[#area.vehicles + 1] = entity end
        end
    end)
end

local function removeAll()
    for _, area in pairs(areas) do
        area.point:remove()
        unload(area)
    end
    areas = {}
end

local function apply(data)
    removeAll()
    currency = data.currency or currency
    for _, dealer in ipairs(data.dealers or {}) do
        local center = dealer.attention or (dealer.slots[1] and dealer.slots[1].coords)
        if center then
            local area = { dealer = dealer, vehicles = {}, zones = {}, generation = 0 }
            area.point = lib.points.new({ coords = vec3(center.x + 0.0, center.y + 0.0, center.z + 0.0), distance = SPAWN_DISTANCE })
            function area.point:onEnter() load(area) end
            function area.point:onExit() unload(area) end
            areas[dealer.id] = area
        end
    end
end

---Reloads the published dealerships. Only the latest request is applied when several changes arrive together.
function ExhibitionModule.refresh()
    revision = revision + 1
    local requested = revision
    local result = Rpc.request('getExhibition', {}, 5000)
    if requested ~= revision or not (result and result.success and result.data) then return end
    apply(result.data)
    InteractionModule.apply(result.data.dealers or {})
end

function ExhibitionModule.start()
    RegisterNetEvent('nb-vehicle-exchange:client:exhibitionChanged', ExhibitionModule.refresh)
    AddEventHandler('nb-vehicle-exchange:client:playerLoaded', ExhibitionModule.refresh)
    Lifecycle.OnCleanup(removeAll)
    ExhibitionModule.refresh()
end
