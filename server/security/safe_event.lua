---@diagnostic disable: undefined-global
--[[
    Safe Event: Server Payload Validator, Spatial Assertion & Anti-Exploit Enforcement
    Validates types, ranges, strings, rate limits, player distances, and session tokens.
    Prevents source spoofing, integer overflows, remote exploits, and client-dictated rewards.
]]

if not IsDuplicityVersion() then
    error('safe_event.lua is a server-only security module.')
end

-- server/security/safe_event.lua — global SafeEvent, server only.
SafeEvent = {}
local rateLimits = {}
local activeSessions = {}

--------------------------------------------------------------------------------
-- Schema Validator
--------------------------------------------------------------------------------

---Validates and sanitizes a single value against a rule definition
---@param val any
---@param rule table
---@param fieldName string
---@return boolean isValid, string|nil error, any sanitizedVal
local function validateField(val, rule, fieldName)
    if val == nil then
        if rule.required then
            return false, ('Field "%s" is required'):format(fieldName), nil
        end
        return true, nil, rule.default
    end

    local expectedType = rule.type or 'any'

    if expectedType == 'integer' or expectedType == 'number' then
        local num = tonumber(val)
        if not num or num ~= num or num == math.huge or num == -math.huge then
            return false, ('Field "%s" must be a valid number'):format(fieldName), nil
        end

        if expectedType == 'integer' and math.floor(num) ~= num then
            return false, ('Field "%s" must be an integer'):format(fieldName), nil
        end

        if rule.min and num < rule.min then
            return false, ('Field "%s" (%s) below minimum %s'):format(fieldName, num, rule.min), nil
        end

        if rule.max and num > rule.max then
            return false, ('Field "%s" (%s) exceeds maximum %s'):format(fieldName, num, rule.max), nil
        end

        return true, nil, num

    elseif expectedType == 'string' then
        if type(val) ~= 'string' then
            return false, ('Field "%s" must be a string'):format(fieldName), nil
        end

        local len = #val
        if rule.minLength and len < rule.minLength then
            return false, ('Field "%s" length (%d) below minimum %d'):format(fieldName, len, rule.minLength), nil
        end

        if rule.maxLength and len > rule.maxLength then
            return false, ('Field "%s" length (%d) exceeds maximum %d'):format(fieldName, len, rule.maxLength), nil
        end

        if rule.pattern and not string.match(val, rule.pattern) then
            return false, ('Field "%s" does not match required pattern'):format(fieldName), nil
        end

        if rule.enum then
            local allowed = false
            for _, v in ipairs(rule.enum) do
                if v == val then allowed = true; break end
            end
            if not allowed then
                return false, ('Field "%s" has invalid enum value: %s'):format(fieldName, val), nil
            end
        end

        return true, nil, val

    elseif expectedType == 'boolean' then
        if type(val) ~= 'boolean' then
            return false, ('Field "%s" must be a boolean'):format(fieldName), nil
        end
        return true, nil, val

    elseif expectedType == 'array' then
        if type(val) ~= 'table' then
            return false, ('Field "%s" must be an array table'):format(fieldName), nil
        end

        local sanitizedList = {}
        for idx, item in ipairs(val) do
            if rule.items then
                local ok, err, sanitizedItem = validateField(item, rule.items, ('%s[%d]'):format(fieldName, idx))
                if not ok then return false, err, nil end
                sanitizedList[idx] = sanitizedItem
            else
                sanitizedList[idx] = item
            end
        end

        return true, nil, sanitizedList

    elseif expectedType == 'table' then
        if type(val) ~= 'table' then
            return false, ('Field "%s" must be a table'):format(fieldName), nil
        end

        if rule.properties then
            local ok, err, sanitizedSub = SafeEvent.validate(val, rule.properties)
            if not ok then return false, err, nil end
            return true, nil, sanitizedSub
        end

        return true, nil, val
    end

    return true, nil, val
end

---Validates a payload table against a schema definition
---@param payload table
---@param schema table<string, table>
---@return boolean isValid, string|nil error, table sanitizedPayload
function SafeEvent.validate(payload, schema)
    if type(payload) ~= 'table' then
        return false, 'Payload must be a table dictionary', {}
    end

    local sanitized = {}

    for field, rule in pairs(schema) do
        local ok, err, cleanVal = validateField(payload[field], rule, field)
        if not ok then
            return false, err, {}
        end
        sanitized[field] = cleanVal
    end

    return true, nil, sanitized
end

--------------------------------------------------------------------------------
-- Authorization Helper
--------------------------------------------------------------------------------

---Checks an ACE permission and normalizes the native return type.
---IsPlayerAceAllowed may return true/false or 1/0 depending on the FiveM artifact.
---@param source number Player server ID
---@param ace string ACE permission name
---@return boolean
function SafeEvent.HasAce(source, ace)
    local src = tonumber(source)
    if not src or src <= 0 or type(ace) ~= 'string' or ace == '' then
        return false
    end
    local allowed = IsPlayerAceAllowed(tostring(src), ace)
    return allowed == true or allowed == 1 or allowed == '1'
end

local LEVELS = { viewer = 1, editor = 2, admin = 3 }

---Cumulative permission check against Config.Permissions: admin implies editor implies viewer.
---Config.AdminAce also grants admin, even beside Config.Permissions.admin: owners' existing add_ace lines
---must keep working after an update.
---@param source number
---@param level 'admin'|'editor'|'viewer'
---@return boolean
function SafeEvent.Can(source, level)
    local needed = LEVELS[level]
    if not needed then return false end
    local perms = Config.Permissions or {}
    for name, rank in pairs(LEVELS) do
        if rank >= needed and SafeEvent.HasAce(source, perms[name]) then
            return true
        end
    end
    return SafeEvent.HasAce(source, Config.AdminAce)
end

--------------------------------------------------------------------------------
-- Spatial Distance Validation Helper
--------------------------------------------------------------------------------

---Validates that a player ped is within maximum distance from target coordinates
---@param source number Player server ID
---@param targetCoords vector3|table Target coordinates (vector3 or table with x,y,z)
---@param maxDistance number|nil Maximum allowed distance in meters (default: 5.0)
---@return boolean isValid, number distance
function SafeEvent.ValidateDistance(source, targetCoords, maxDistance)
    assert(type(source) == 'number' and source > 0, 'SafeEvent.ValidateDistance: invalid source')
    local ped = GetPlayerPed(source)
    if not ped or ped <= 0 then
        return false, math.huge
    end

    local playerCoords = GetEntityCoords(ped)
    local target = targetCoords

    if type(target) == 'table' and target.x and target.y and target.z and type(target) ~= 'vector3' then
        target = vector3(tonumber(target.x) or 0.0, tonumber(target.y) or 0.0, tonumber(target.z) or 0.0)
    end

    if type(target) ~= 'vector3' then
        return false, math.huge
    end

    local maxDist = tonumber(maxDistance) or 5.0
    local dist = #(playerCoords - target)
    return dist <= maxDist, dist
end

--------------------------------------------------------------------------------
-- Session Token & Anti-Replay Engine
--------------------------------------------------------------------------------

---Generates a high-entropy session token
---@return string
local function generateToken()
    local template = 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'
    return string.gsub(template, '[xy]', function(c)
        local v = (c == 'x') and math.random(0, 0xf) or math.random(8, 0xb)
        return string.format('%x', v)
    end)
end

---Creates and registers an active server-tracked session for a player activity
---@param source number Player server ID
---@param activityType string Identifier for the activity (e.g. 'crafting', 'mining', 'checkpoint')
---@param metadata table|nil Optional arbitrary state data associated with the session
---@return string sessionToken
function SafeEvent.CreateSession(source, activityType, metadata)
    assert(type(source) == 'number' and source > 0, 'SafeEvent.CreateSession: invalid source')
    assert(type(activityType) == 'string', 'SafeEvent.CreateSession: activityType must be a string')

    local token = generateToken()
    local now = GetGameTimer()

    activeSessions[token] = {
        source = source,
        activityType = activityType,
        createdAt = now,
        metadata = metadata or {},
    }

    return token
end

---Validates an active server-tracked session token
---@param source number Player server ID
---@param token string Session token
---@param expectedActivity string Expected activity type
---@param options { minDurationMs: number|nil, maxAgeMs: number|nil, consume: boolean|nil }|nil
---@return boolean isValid, string|nil reason, table|nil sessionData
function SafeEvent.ValidateSession(source, token, expectedActivity, options)
    if type(token) ~= 'string' or token == '' then
        return false, 'session_invalid', nil
    end

    local session = activeSessions[token]
    if not session then
        return false, 'session_expired', nil
    end

    if session.source ~= source then
        return false, 'session_invalid', nil
    end

    if session.activityType ~= expectedActivity then
        return false, 'session_invalid', nil
    end

    local opts = options or {}
    local now = GetGameTimer()
    local elapsed = now - session.createdAt

    -- Check minimum duration to prevent instantaneous speed hacks
    if opts.minDurationMs and elapsed < opts.minDurationMs then
        return false, 'too_fast', nil
    end

    -- Check maximum expiration age (default: 300,000ms / 5 minutes)
    local maxAge = opts.maxAgeMs or 300000
    if elapsed > maxAge then
        activeSessions[token] = nil
        return false, 'session_expired', nil
    end

    -- Consume session to prevent replay attacks (default true)
    local shouldConsume = opts.consume ~= false
    local sessionData = session.metadata
    if shouldConsume then
        activeSessions[token] = nil
    end

    return true, nil, sessionData
end

---Invalidates a specific session token
---@param token string
function SafeEvent.InvalidateSession(token)
    activeSessions[token] = nil
end

---Clears all active sessions belonging to a specific player
---@param source number
function SafeEvent.ClearSessions(source)
    for token, session in pairs(activeSessions) do
        if session.source == source then
            activeSessions[token] = nil
        end
    end
end

--------------------------------------------------------------------------------
-- Rate Limiting Engine
--------------------------------------------------------------------------------

---Evaluates per-player rate limits
---@param src number
---@param eventName string
---@param maxRequests number
---@param windowMs number
---@return boolean allowed
local function checkRateLimit(src, eventName, maxRequests, windowMs)
    local now = GetGameTimer()
    rateLimits[src] = rateLimits[src] or {}
    local bucket = rateLimits[src][eventName]

    if not bucket or (now - bucket.windowStart) > windowMs then
        rateLimits[src][eventName] = { count = 1, windowStart = now }
        return true
    end

    bucket.count = bucket.count + 1
    if bucket.count > maxRequests then
        return false
    end

    return true
end

SafeEvent.RateLimit = checkRateLimit

local cooldowns = {}

---Per-player cooldown keyed by action. Returns false while the cooldown is running.
---@param src number
---@param key string
---@param ms number
---@return boolean allowed, number remainingMs
function SafeEvent.Cooldown(src, key, ms)
    local now = GetGameTimer()
    cooldowns[src] = cooldowns[src] or {}
    local readyAt = cooldowns[src][key] or 0
    if now < readyAt then return false, readyAt - now end
    cooldowns[src][key] = now + ms
    return true, 0
end

AddEventHandler('playerDropped', function()
    local src = source
    rateLimits[src] = nil
    cooldowns[src] = nil
    SafeEvent.ClearSessions(src)
end)

--------------------------------------------------------------------------------
-- Safe Event Registration API
--------------------------------------------------------------------------------

---@class SafeEventSessionConfig
---@field activity string Expected activity type
---@field tokenField string|nil Payload property containing the token (default: 'sessionToken')
---@field minDurationMs number|nil Minimum elapsed time before completion
---@field maxAgeMs number|nil Maximum token age in ms (default: 300000)
---@field consume boolean|nil Invalidate token after validation (default: true)

---@class SafeEventOptions
---@field rateLimit { maxRequests: number, windowMs: number }|nil
---@field maxDistance number|nil
---@field getTargetCoords (fun(src: number, payload: table): vector3|table)|vector3|table|nil
---@field session SafeEventSessionConfig|nil
---@field onReject fun(src: number, reason: string)|nil

---Registers a secure, validated net event
---@param eventName string
---@param schema table<string, table> Schema rules
---@param handler fun(source: number, payload: table)
---@param options SafeEventOptions|nil
function SafeEvent.register(eventName, schema, handler, options)
    assert(type(eventName) == 'string', 'SafeEvent.register: eventName must be a string')
    assert(type(schema) == 'table', 'SafeEvent.register: schema must be a table')
    assert(type(handler) == 'function', 'SafeEvent.register: handler must be a function')
    local opts = options or {}

    RegisterNetEvent(eventName, function(rawPayload)
        -- 1. Anti-Spoofing: Strictly capture native engine source
        local src = source
        if not src or src <= 0 then
            return
        end

        -- 2. Rate Limiting Check
        if opts.rateLimit then
            local maxReq = opts.rateLimit.maxRequests or 5
            local winMs = opts.rateLimit.windowMs or 1000
            if not checkRateLimit(src, eventName, maxReq, winMs) then
                print(('[SafeEvent] RATE LIMIT EXCEEDED | Player %d on "%s" | Dropping.'):format(src, eventName))
                if opts.onReject then opts.onReject(src, 'rate_limited') end
                return
            end
        end

        -- 3. Schema & Type Validation
        local valid, err, cleanPayload = SafeEvent.validate(rawPayload, schema)
        if not valid then
            print(('[SafeEvent] REJECTED PAYLOAD | Player %d on "%s" | Error: %s'):format(src, eventName, err))
            if opts.onReject then opts.onReject(src, 'invalid_payload') end
            return
        end

        -- 4. Spatial Distance Validation
        if opts.maxDistance then
            local targetCoords = nil
            if type(opts.getTargetCoords) == 'function' then
                targetCoords = opts.getTargetCoords(src, cleanPayload)
            elseif type(opts.getTargetCoords) == 'vector3' or type(opts.getTargetCoords) == 'table' then
                targetCoords = opts.getTargetCoords
            end

            if targetCoords then
                local inRange, distance = SafeEvent.ValidateDistance(src, targetCoords, opts.maxDistance)
                if not inRange then
                    print(('[SafeEvent] DISTANCE VIOLATION | Player %d on "%s" | Distance: %.2fm (Max: %.2fm)'):format(
                        src, eventName, distance, opts.maxDistance
                    ))
                    if opts.onReject then opts.onReject(src, 'too_far') end
                    return
                end
            end
        end

        -- 5. Session Validation (if required)
        if opts.session then
            local tokenField = opts.session.tokenField or 'sessionToken'
            local activity = opts.session.activity or eventName
            local validSession, sessionErr, sessionMeta = SafeEvent.ValidateSession(
                src,
                cleanPayload[tokenField],
                activity,
                opts.session
            )
            if not validSession then
                print(('[SafeEvent] SESSION VIOLATION | Player %d on "%s" | Error: %s'):format(src, eventName, sessionErr))
                if opts.onReject then opts.onReject(src, sessionErr or 'session_invalid') end
                return
            end
            cleanPayload._sessionMetadata = sessionMeta
        end

        -- 6. Execute Handler with Authoritative Clean Payload
        handler(src, cleanPayload)
    end)
end
