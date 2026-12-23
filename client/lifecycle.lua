---@class LifecycleRegistry
--- Production-ready entity tracker, camera governor, FX cleaner, thread supervisor, and teardown registry for CitizenFX.
--- Enforces zero-leak teardown across all transient game entities and native allocations.
-- client/lifecycle.lua defines the global Lifecycle: client_scripts cannot return modules.
Lifecycle = {}

local isRunning = true

-- Internal registries for transient allocations
local trackedPeds = {}
local trackedObjects = {}
local trackedVehicles = {}
local trackedEntities = {}
local trackedCams = {}
local trackedPtfx = {}
local trackedDuis = {}
local trackedSounds = {}
local trackedBlips = {}
local trackedZones = {}
local registeredCleanups = {}

--- Helper to safely delete an entity with mission flag assertion
---@param entity number
local function deleteEntitySafely(entity)
    if entity and DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

--- Registers a ped entity for automatic cleanup on resource stop
---@param ped number Ped entity handle
---@return number ped
function Lifecycle.TrackPed(ped)
    if ped and DoesEntityExist(ped) then
        trackedPeds[#trackedPeds + 1] = ped
    end
    return ped
end

--- Registers an object/prop entity for automatic cleanup on resource stop
---@param obj number Object entity handle
---@return number obj
function Lifecycle.TrackObject(obj)
    if obj and DoesEntityExist(obj) then
        trackedObjects[#trackedObjects + 1] = obj
    end
    return obj
end

--- Registers a vehicle entity for automatic cleanup on resource stop
---@param veh number Vehicle entity handle
---@return number veh
function Lifecycle.TrackVehicle(veh)
    if veh and DoesEntityExist(veh) then
        trackedVehicles[#trackedVehicles + 1] = veh
    end
    return veh
end

--- Legacy / generic entity registration
---@param entity number
---@return number entity
function Lifecycle.TrackEntity(entity)
    if entity and DoesEntityExist(entity) then
        trackedEntities[#trackedEntities + 1] = entity
    end
    return entity
end

--- Registers a scripted or animated camera handle for automatic destruction on resource stop
---@param cam number Camera handle
---@return number cam
function Lifecycle.TrackCam(cam)
    if cam and DoesCamExist(cam) then
        trackedCams[#trackedCams + 1] = cam
    end
    return cam
end

--- Registers a looped particle FX handle and optional asset dictionary for cleanup
---@param ptfxHandle number Particle FX looped handle
---@param assetName? string Optional ptfx asset dictionary name to release
---@return number ptfxHandle
function Lifecycle.TrackPtfx(ptfxHandle, assetName)
    if ptfxHandle then
        trackedPtfx[#trackedPtfx + 1] = {
            handle = ptfxHandle,
            asset = assetName
        }
    end
    return ptfxHandle
end

--- Registers a Chromium DUI browser object or handle for automatic destruction
---@param duiObject table|number DUI handle or object returned by CreateDui
---@return table|number duiObject
function Lifecycle.TrackDui(duiObject)
    if duiObject then
        trackedDuis[#trackedDuis + 1] = duiObject
    end
    return duiObject
end

--- Registers a native sound ID for stop and release on resource stop
---@param soundId number Native sound ID obtained via GetSoundId()
---@return number soundId
function Lifecycle.TrackSound(soundId)
    if soundId and soundId ~= -1 then
        trackedSounds[#trackedSounds + 1] = soundId
    end
    return soundId
end

--- Registers a map blip for automatic removal on resource stop
---@param blip number Blip handle
---@return number blip
function Lifecycle.TrackBlip(blip)
    if blip and DoesBlipExist(blip) then
        trackedBlips[#trackedBlips + 1] = blip
    end
    return blip
end

--- Registers a Target.* registration id (custom/target adapter) for removal on resource stop
---@param zoneId string Target registration id
---@return string zoneId
function Lifecycle.TrackZone(zoneId)
    if zoneId then
        trackedZones[#trackedZones + 1] = zoneId
    end
    return zoneId
end

--- Registers a custom teardown callback executed during resource stop
---@param fn fun()
function Lifecycle.OnCleanup(fn)
    if type(fn) == 'function' then
        registeredCleanups[#registeredCleanups + 1] = fn
    end
end

--- Checks if the current resource instance is actively running
---@return boolean
function Lifecycle.IsRunning()
    return isRunning
end

--- Spawns a managed thread that terminates automatically when resource stops
---@param intervalMs number Sleep interval in milliseconds
---@param fn fun(): boolean|nil Return false to break loop early
function Lifecycle.CreateManagedLoop(intervalMs, fn)
    CreateThread(function()
        while isRunning do
            local status, result = pcall(fn)
            if not status then
                print(('[Lifecycle] Error in managed loop: %s'):format(tostring(result)))
                break
            end
            if result == false then break end
            Wait(intervalMs)
        end
    end)
end

-- Backward compatibility alias
Lifecycle.SafeThread = Lifecycle.CreateManagedLoop

--- Executes full resource teardown in deterministic order and wipes tracking tables
function Lifecycle.Teardown()
    isRunning = false

    -- 1. Execute custom teardown handlers
    for i = 1, #registeredCleanups do
        pcall(registeredCleanups[i])
    end

    -- 2. Deregister active interaction zones
    for i = 1, #trackedZones do
        pcall(Target.remove, trackedZones[i])
    end

    -- 3. Remove active blips
    for i = 1, #trackedBlips do
        local blip = trackedBlips[i]
        if DoesBlipExist(blip) then
            RemoveBlip(blip)
        end
    end

    -- 4. Clean up Looped Particle FX & Ptfx Assets
    for i = 1, #trackedPtfx do
        local entry = trackedPtfx[i]
        if entry.handle and DoesParticleFxLoopedExist(entry.handle) then
            StopParticleFxLooped(entry.handle, false)
        end
        if entry.asset and HasNamedPtfxAssetLoaded(entry.asset) then
            RemoveNamedPtfxAsset(entry.asset)
        end
    end

    -- 5. Stop and release native sound IDs
    for i = 1, #trackedSounds do
        local soundId = trackedSounds[i]
        if soundId and soundId ~= -1 then
            StopSound(soundId)
            ReleaseSoundId(soundId)
        end
    end

    -- 6. Destroy Chromium DUI browser instances
    for i = 1, #trackedDuis do
        local dui = trackedDuis[i]
        local handle = (type(dui) == 'table' and (dui.dui or dui.handle)) or dui
        if handle then
            DestroyDui(handle)
        end
    end

    -- 7. Destroy Scripted & Animated Cameras and restore gameplay rendering
    -- RenderScriptCams is global: calling it without owning the view drops another resource's camera.
    local ownsRender = false
    for i = 1, #trackedCams do
        local cam = trackedCams[i]
        if DoesCamExist(cam) then
            if GetRenderingCam() == cam then
                ownsRender = true
            end
            if IsCamActive(cam) then
                SetCamActive(cam, false)
                ownsRender = true
            end
            DestroyCam(cam, false)
        end
    end
    if ownsRender then
        RenderScriptCams(false, false, 0, true, false)
    end

    -- 8. Delete spawned entities (Peds, Objects, Vehicles, Generic)
    for i = 1, #trackedPeds do
        deleteEntitySafely(trackedPeds[i])
    end
    for i = 1, #trackedObjects do
        deleteEntitySafely(trackedObjects[i])
    end
    for i = 1, #trackedVehicles do
        deleteEntitySafely(trackedVehicles[i])
    end
    for i = 1, #trackedEntities do
        deleteEntitySafely(trackedEntities[i])
    end

    -- 9. Wipe internal registries
    table.wipe(trackedPeds)
    table.wipe(trackedObjects)
    table.wipe(trackedVehicles)
    table.wipe(trackedEntities)
    table.wipe(trackedCams)
    table.wipe(trackedPtfx)
    table.wipe(trackedDuis)
    table.wipe(trackedSounds)
    table.wipe(trackedBlips)
    table.wipe(trackedZones)
    table.wipe(registeredCleanups)
end

-- Hook engine stop event
AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    Lifecycle.Teardown()
end)
