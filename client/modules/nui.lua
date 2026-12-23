---@diagnostic disable: undefined-global
--[[
    client/modules/nui.lua - NUI bridge. Global NUI: message queue until the `initialized` handshake,
    callback envelopes, focus control, standard open/close used by the panel exports.
    Resource-specific RegisterNUICallback calls go below the bridge, in this same file.
]]

NUI = {}

local isUiReady = false
local messageQueue = {}
local isOpen = false
local isFocusActive = false
local keepsInput = false
local focusThreadActive = false

---Sends { action, data } to the UI; queued until the handshake finished.
---@param action string
---@param data any
function NUI.send(action, data)
    local payload = { action = action, data = data }
    if not isUiReady then
        messageQueue[#messageQueue + 1] = payload
        return
    end
    SendNUIMessage(payload)
end

local function flushQueue()
    for i = 1, #messageQueue do
        SendNUIMessage(messageQueue[i])
    end
    messageQueue = {}
end

---Registers a NUI callback that always answers { success, data?, error? }.
---A handler may return an envelope itself (with `success`) to report a domain error code.
---@param action string
---@param handler fun(data: any): any
function NUI.register(action, handler)
    RegisterNUICallback(action, function(data, cb)
        local ok, result = pcall(handler, data)
        if not ok then
            lib.print.error(('NUI callback %s failed: %s'):format(action, tostring(result)))
            cb({ success = false, error = 'unknown' })
            return
        end
        if type(result) == 'table' and type(result.success) == 'boolean' then
            cb(result)
            return
        end
        cb({ success = true, data = result })
    end)
end

---@param hasFocus boolean
---@param hasCursor boolean
---@param keepInput? boolean keep game input (overlays); combat stays disabled and push-to-talk enabled
function NUI.setFocus(hasFocus, hasCursor, keepInput)
    isFocusActive = hasFocus or hasCursor
    keepsInput = keepInput == true

    SetNuiFocus(hasFocus, hasCursor)
    SetNuiFocusKeepInput(keepsInput)

    if isFocusActive and not focusThreadActive then
        focusThreadActive = true
        CreateThread(function()
            while isFocusActive do
                DisableControlAction(0, 199, true)
                DisableControlAction(0, 200, true)

                if keepsInput then
                    DisableControlAction(0, 24, true)
                    DisableControlAction(0, 25, true)
                    DisableControlAction(0, 140, true)
                    DisableControlAction(0, 141, true)
                    DisableControlAction(0, 142, true)
                    DisableControlAction(0, 257, true)
                    DisableControlAction(0, 263, true)
                    DisableControlAction(0, 37, true)
                    DisableControlAction(0, 157, true)
                    DisableControlAction(0, 158, true)
                    EnableControlAction(0, 249, true)
                end

                Wait(0)
            end
            focusThreadActive = false
        end)
    end
end

---Releases focus and resets state so the cursor can never get stuck.
function NUI.teardown()
    isOpen = false
    isFocusActive = false
    keepsInput = false
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end

---Opens the panel. The view is a hint for the UI; the server still decides what an admin view may show.
---@param view? string 'player' | 'dealer' | 'admin' | 'creator'
---@param context? table initial screen or preselected target
---@return { success: boolean, error?: string }
function NUI.open(view, context)
    if isOpen then
        NUI.send('open', { view = view or 'player', context = context })
        return { success = true }
    end
    isOpen = true
    NUI.setFocus(true, true, false)
    NUI.send('open', { view = view or 'player', context = context })
    return { success = true }
end

---@return { success: boolean }
function NUI.close()
    if not isOpen then return { success = true } end
    NUI.send('close')
    NUI.teardown()
    return { success = true }
end

---@return boolean
function NUI.isOpen()
    return isOpen
end

---Registers the `initialized` handshake: the UI receives its whole dictionary here and ships no strings.
---@param getPublicConfig fun(): table non-secret config the UI needs
function NUI.initHandshake(getPublicConfig)
    NUI.register('initialized', function()
        local dictionary = Locale.snapshot()
        isUiReady = true
        flushQueue()
        return {
            locale = dictionary.locale,
            messages = dictionary.messages,
            config = getPublicConfig and getPublicConfig() or {},
        }
    end)
end

NUI.register('close', function()
    NUI.close()
end)

RegisterNetEvent(('%s:client:openPanel'):format(cache.resource), function(view, context)
    NUI.open(view, context)
end)

AddEventHandler(('%s:client:localeChanged'):format(cache.resource), function()
    NUI.send('setLocale', Locale.snapshot())
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == cache.resource then
        NUI.teardown()
    end
end)

-- Resource callbacks ----------------------------------------------------------------------------------------------

-- Every screen talks to the server through one callback; the server router owns validation and rate limits.
NUI.register('rpc', function(data)
    local operation = type(data) == 'table' and data.operation or nil
    if type(operation) ~= 'string' or operation == '' then
        return { success = false, error = 'invalid_request' }
    end
    local payload = type(data.payload) == 'table' and data.payload or {}
    return Rpc.request(operation, payload)
end)

-- Visual placement of showroom slots: the creator asks for a model and receives the chosen position.
NUI.register('placementStart', function(data)
    local model = type(data) == 'table' and data.model or nil
    if type(model) ~= 'string' or model == '' then
        return { success = false, error = 'invalid_payload' }
    end
    CreatorModule.startPlacement(model)
    return { success = true }
end)

NUI.register('placementCancel', function()
    CreatorModule.cancelPlacement()
    return { success = true }
end)

-- Closing the panel while placing cancels the placement so focus can never get stuck.
local originalClose = NUI.close
function NUI.close()
    if CreatorModule and CreatorModule.isPlacing and CreatorModule.isPlacing() then
        CreatorModule.cancelPlacement(true)
    end
    return originalClose()
end

---Physical contract item: the buyer opens the sign panel by right-clicking the
-- item in their inventory (AddUsableItem). The server fires this event after
-- validating the buyer is the one using the contract.
RegisterNetEvent(('nb-vehicle-exchange:client:openSignPanel'):format(cache.resource), function(data)
    if not isOpen then NUI.open('signContract') end
    NUI.send('signContract', data)
end)