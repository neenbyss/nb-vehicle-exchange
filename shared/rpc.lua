---@diagnostic disable: undefined-global
-- shared/rpc.lua — thin layer over ox_lib callbacks. No framework callbacks, ever.
-- lib.callback.await's second argument is a throttle delay, not a timeout, and ox_lib's own timeout
-- defaults to the ox:callbackTimeout convar (300000 ms). Client calls go through Rpc.await so a dead
-- server handler cannot freeze a UI flow for five minutes.
Rpc = {}

local resource = cache.resource

local function callbackName(action)
    return ('%s:%s'):format(resource, action)
end

if IsDuplicityVersion() then
    ---@class RpcOptions
    ---@field rateLimit? { maxRequests: number, windowMs: number }

    ---Registers `<resource>:<action>`. The handler returns a table envelope { success, data?, error? }.
    ---@param action string
    ---@param handler fun(src: number, payload: any): table
    ---@param opts? RpcOptions
    function Rpc.register(action, handler, opts)
        local name = callbackName(action)
        lib.callback.register(name, function(src, payload)
            if opts and opts.rateLimit and not SafeEvent.RateLimit(src, name, opts.rateLimit.maxRequests, opts.rateLimit.windowMs) then
                return { success = false, error = 'rate_limited' }
            end

            local ok, result = pcall(handler, src, payload)
            if not ok then
                lib.print.error(('%s failed: %s'):format(name, result))
                return { success = false, error = 'unknown' }
            end
            return result
        end)
    end

    return
end

---Awaits `<resource>:<action>` with a hard timeout. Must run inside a thread.
---@param action string
---@param payload any
---@param timeoutMs? number default 5000
---@return table envelope { success, data?, error? }; error = 'timeout' when the server did not answer
function Rpc.await(action, payload, timeoutMs)
    local p = promise.new()
    local settled = false

    CreateThread(function()
        local result = lib.callback.await(callbackName(action), false, payload)
        if settled then return end
        settled = true
        p:resolve(type(result) == 'table' and result or { success = false, error = 'invalid_response' })
    end)

    SetTimeout(timeoutMs or 5000, function()
        if settled then return end
        settled = true
        p:resolve({ success = false, error = 'timeout' })
    end)

    return Citizen.Await(p)
end

---Sends one operation to the resource's request router (server/controllers/router.lua).
---@param operation string camelCase operation name
---@param payload? table
---@param timeoutMs? number default 5000
---@return table envelope { success, data?, error? }
function Rpc.request(operation, payload, timeoutMs)
    local traced = Config.Debug and type(operation) == 'string' and operation:find('ontract', 1, true) ~= nil
    if traced then print(('[nb-vehicle-exchange] rpc -> %s %s'):format(operation, json.encode(payload or {}))) end
    local response = Rpc.await('request', { operation = operation, payload = payload }, timeoutMs)
    if traced then print(('[nb-vehicle-exchange] rpc <- %s %s'):format(operation, json.encode(response))) end
    return response
end
