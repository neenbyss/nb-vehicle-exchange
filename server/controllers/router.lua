---@diagnostic disable: undefined-global
-- server/controllers/router.lua — the resource's single client → server request callback (`<resource>:request`).
-- Feature controllers add operations; the router owns the envelope, permission, rate limit and payload schema,
-- so every operation gets the same guards and the same error codes.
RpcRouter = {}

local operations = {}

---@class RpcOperation
---@field handler fun(src: number, payload: table): table   returns { success, data?, error? }
---@field schema? table<string, table>                      SafeEvent.validate schema for the payload
---@field permission? 'admin'|'editor'|'viewer'              checked with SafeEvent.Can
---@field rateLimit? { maxRequests: number, windowMs: number }

---@param name string camelCase operation name
---@param op RpcOperation
function RpcRouter.operation(name, op)
    assert(type(name) == 'string' and name ~= '', 'RpcRouter.operation: name required')
    assert(type(op) == 'table' and type(op.handler) == 'function', ('RpcRouter.operation %s: handler required'):format(name))
    assert(not operations[name], ('RpcRouter.operation %s: registered twice'):format(name))
    operations[name] = op
end

local function run(src, request)
    if type(request) ~= 'table' or type(request.operation) ~= 'string' then
        return { success = false, error = 'invalid_request' }
    end

    local name = request.operation
    local op = operations[name]
    if not op then
        return { success = false, error = 'unknown_operation' }
    end

    if op.permission and not SafeEvent.Can(src, op.permission) then
        return { success = false, error = 'forbidden' }
    end

    local limit = op.rateLimit
    if limit and not SafeEvent.RateLimit(src, 'op:' .. name, limit.maxRequests, limit.windowMs) then
        return { success = false, error = 'rate_limited' }
    end

    local payload = type(request.payload) == 'table' and request.payload or {}
    if op.schema then
        local valid, _, clean = SafeEvent.validate(payload, op.schema)
        if not valid then
            return { success = false, error = 'invalid_payload' }
        end
        payload = clean
    end

    local result = op.handler(src, payload)
    if type(result) ~= 'table' or type(result.success) ~= 'boolean' then
        lib.print.error(('operation %s returned no envelope'):format(name))
        return { success = false, error = 'unknown' }
    end
    return result
end

-- With Config.Debug every contract operation is traced, and so is any operation that fails (the rejections that
-- happen before the handler - schema, rate limit, permission - are otherwise silent). A failed negotiation action
-- also prints the stored status of the negotiation, which is what "negotiation_closed" depends on.
local function dispatch(src, request)
    local response = run(src, request)
    local name = type(request) == 'table' and request.operation or nil
    if Config.Debug and type(name) == 'string' then
        local isContract = name:find('ontract', 1, true) ~= nil
        if isContract or not response.success then
            local payload = type(request.payload) == 'table' and request.payload or {}
            local extra = ''
            local negotiationId = tonumber(payload.negotiationId)
            if not response.success and negotiationId and NegotiationRepository then
                local row = NegotiationRepository.get(negotiationId)
                extra = row and (' negotiation[status=%s type=%s contract=%s expires=%s]'):format(
                    tostring(row.status), tostring(row.type), tostring(row.contractId), tostring(row.expiresAt)) or ' negotiation[missing]'
            end
            lib.print.info(('[rpc] %s src=%s payload=%s -> %s%s'):format(name, tostring(src),
                json.encode(payload), response.success and 'ok' or ('FAILED ' .. tostring(response.error)), extra))
        end
    end
    return response
end

Rpc.register('request', dispatch, { rateLimit = { maxRequests = 20, windowMs = 1000 } })
