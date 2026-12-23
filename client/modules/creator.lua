-- client/modules/creator.lua - visual placement of showroom slots. Shows the real vehicle model where it will sit
-- and lets the administrator move and rotate it before confirming. Only runs while placing.
CreatorModule = {}

local placing = false
local session = 0
local preview = nil
local previewModel = nil

local function deletePreview()
    if preview and DoesEntityExist(preview) then
        SetEntityAsMissionEntity(preview, true, true)
        DeleteEntity(preview)
    end
    preview = nil
    if previewModel then
        SetModelAsNoLongerNeeded(previewModel)
        previewModel = nil
    end
end

---Point on the ground in front of the camera heading, at the chosen distance from the player.
local function groundPoint(distance)
    local yaw = math.rad(GetGameplayCamRot(2).z)
    local origin = GetEntityCoords(cache.ped)
    local x, y = origin.x - math.sin(yaw) * distance, origin.y + math.cos(yaw) * distance
    local handle = StartExpensiveSynchronousShapeTestLosProbe(x, y, origin.z + 2.0, x, y, origin.z - 6.0, 1, cache.ped, 0)
    local _, hit, endCoords = GetShapeTestResult(handle)
    if (hit == 1 or hit == true) and endCoords then return vec3(endCoords.x, endCoords.y, endCoords.z) end
    local found, groundZ = GetGroundZFor_3dCoord(x, y, origin.z + 2.0, false)
    return vec3(x, y, found and groundZ or origin.z)
end

---Ends the current placement and hands the result to the creator screen.
---@param result table
local function finish(result)
    session = session + 1
    placing = false
    deletePreview()
    if NUI.isOpen() then NUI.setFocus(true, true, false) end
    NUI.send('creator:placementResult', result)
end

function CreatorModule.isPlacing()
    return placing
end

function CreatorModule.cancelPlacement()
    if placing then finish({ ok = false }) end
end

local function run(current, model, heading)
    local distance = 5.0
    while current == session and DoesEntityExist(preview) and not IsEntityDead(cache.ped) do
        DisableAllControlActions(0)
        EnableControlAction(0, 1, true) -- look left/right
        EnableControlAction(0, 2, true) -- look up/down
        EnableControlAction(0, 199, true)
        EnableControlAction(0, 200, true)

        if IsDisabledControlPressed(0, 32) then distance = math.max(2.0, distance - 0.1) end -- W: closer
        if IsDisabledControlPressed(0, 33) then distance = math.min(14.0, distance + 0.1) end -- S: further
        if IsDisabledControlPressed(0, 34) then heading = heading - 1.5 end -- A: rotate left
        if IsDisabledControlPressed(0, 35) then heading = heading + 1.5 end -- D: rotate right

        local pos = groundPoint(distance)
        SetEntityCoordsNoOffset(preview, pos.x, pos.y, pos.z, false, false, false)
        SetEntityHeading(preview, heading % 360.0)
        SetVehicleOnGroundProperly(preview)

        if IsDisabledControlJustPressed(0, 51) then -- E: confirm
            local final = GetEntityCoords(preview)
            finish({ ok = true, model = model, coords = { x = final.x + 0.0, y = final.y + 0.0, z = final.z + 0.0, heading = GetEntityHeading(preview) + 0.0 } })
            return
        end
        if IsDisabledControlJustPressed(0, 177) then break end -- Backspace: cancel
        Wait(0)
    end
    -- Cancelled, dead or the preview vanished; a newer placement or an explicit cancel already answered.
    if current == session then finish({ ok = false }) end
end

---@param model string
---@return { success: boolean, error?: string }
function CreatorModule.startPlacement(model)
    CreatorModule.cancelPlacement()
    if not IsModelAVehicle(model) then return { success = false, error = 'invalid_model' } end

    -- Placing from here on, so closing the panel while the model loads also cancels it.
    session = session + 1
    local current = session
    placing = true
    local loaded = pcall(lib.requestModel, model, 5000)
    if current ~= session then
        if loaded then SetModelAsNoLongerNeeded(model) end
        return { success = false, error = 'placement_cancelled' }
    end
    if not loaded then
        placing = false
        return { success = false, error = 'invalid_model' }
    end

    previewModel = model
    local coords = groundPoint(5.0)
    local heading = GetEntityHeading(cache.ped) + 180.0
    preview = CreateVehicle(model, coords.x, coords.y, coords.z, heading, false, false)
    if not preview or preview == 0 then
        placing = false
        deletePreview()
        return { success = false, error = 'invalid_model' }
    end
    SetEntityAsMissionEntity(preview, true, true)
    SetVehicleDoorsLocked(preview, 2)
    SetVehicleEngineOn(preview, false, true, true)
    NUI.setFocus(false, false, false)

    CreateThread(function() run(current, model, heading) end)
    return { success = true }
end

function CreatorModule.start()
    Lifecycle.OnCleanup(function()
        session = session + 1
        placing = false
        deletePreview()
    end)
end
