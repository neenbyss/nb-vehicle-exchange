-- client/modules/creator.lua - visual placement of showroom slots. Shows the real vehicle model where it will sit
-- and lets the administrator move and rotate it before confirming. Only runs while placing.
CreatorModule = {}

local placing = false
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

local function groundPoint(distance)
    local camRot = GetGameplayCamRot(2)
    local pitch = math.rad(camRot.x)
    local yaw = math.rad(camRot.y)
    local origin = GetEntityCoords(cache.ped)
    local forward = vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local target = origin + forward * distance
    local handle = StartExpensiveSynchronousShapeTestLosProbe(target.x, target.y, target.z + 1.0, target.x, target.y, target.z - 3.0, 1, cache.ped, 0)
    local _, hit, _, coords = GetShapeTestResult(handle)
    if hit == 1 and coords then return vec3(coords.x, coords.y, coords.z) end
    local found, groundZ = GetGroundZFor_3dCoord(target.x, target.y, target.z + 1.0, false)
    if found then return vec3(target.x, target.y, groundZ) end
    return vec3(target.x, target.y, target.z)
end

local function finish(ok, result)
    placing = false
    deletePreview()
    NUI.setFocus(true, true, false)
    NUI.send('creator:placementResult', ok and result or { ok = false })
end

function CreatorModule.isPlacing()
    return placing
end

function CreatorModule.cancelPlacement(silent)
    if not placing then return end
    placing = false
    deletePreview()
    if not silent then
        NUI.setFocus(true, true, false)
        NUI.send('creator:placementResult', { ok = false })
    else
        NUI.send('creator:placementResult', { ok = false })
    end
end

---@param model string
function CreatorModule.startPlacement(model)
    if placing then CreatorModule.cancelPlacement(true) end
    local loaded = pcall(function() lib.requestModel(model, 5000) end)
    if not loaded then
        NUI.send('creator:placementResult', { ok = false, error = 'invalid_model' })
        return
    end
    previewModel = model
    placing = true
    local coords = groundPoint(5.0)
    local heading = GetEntityHeading(cache.ped) + 180.0
    preview = CreateVehicle(model, coords.x, coords.y, coords.z, heading, false, false)
    if not preview or preview == 0 then
        finish(false)
        return
    end
    SetEntityAsMissionEntity(preview, true, true)
    SetVehicleDoorsLocked(preview, 2)
    SetVehicleEngineOn(preview, false, true, true)
    Lifecycle.TrackVehicle(preview)
    NUI.setFocus(false, false, false)

    local distance = 5.0
    CreateThread(function()
        while placing and preview and DoesEntityExist(preview) do
            Wait(0)
            DisableAllControlActions(0)
            EnableControlAction(0, 30, true)
            EnableControlAction(0, 31, true)
            EnableControlAction(0, 32, true)
            EnableControlAction(0, 33, true)
            EnableControlAction(0, 34, true)
            EnableControlAction(0, 35, true)
            EnableControlAction(0, 51, true)
            EnableControlAction(0, 177, true)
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
                local finalHeading = GetEntityHeading(preview)
                finish(true, { ok = true, coords = { x = final.x + 0.0, y = final.y + 0.0, z = final.z + 0.0, heading = finalHeading + 0.0 }, model = model })
                return
            end
            if IsDisabledControlJustPressed(0, 177) then -- Backspace: cancel
                finish(false)
                return
            end
        end
    end)
end

function CreatorModule.start()
    Lifecycle.OnCleanup(function()
        placing = false
        deletePreview()
    end)
end
