---@diagnostic disable: undefined-global
-- shared/validate.lua — declarative startup validation for Config. Exposes the global ConfigValidator.
ConfigValidator = {}

--- Check if a value matches expected FiveM vector types
--- @param val any
--- @param expectedType string 'vector2' | 'vector3' | 'vector4'
--- @return boolean
local function checkVectorType(val, expectedType)
    local actualType = type(val)
    if actualType == expectedType then return true end

    -- Fallback check for vector tables without native metatable
    if actualType == 'table' then
        if expectedType == 'vector2' and val.x and val.y then return true end
        if expectedType == 'vector3' and val.x and val.y and val.z then return true end
        if expectedType == 'vector4' and val.x and val.y and val.z and val.w then return true end
    end

    return false
end

--- Validate a single field against a rule specification
--- @param value any
--- @param rule table Field validation rule
--- @param path string Property path for error reporting
--- @param errors table List of accumulated error objects
local function validateField(value, rule, path, errors)
    -- Required check
    if value == nil then
        if rule.required then
            table.insert(errors, { field = path, message = 'Required field is missing or nil' })
        end
        return
    end

    -- Type check
    local expectedType = rule.type
    if expectedType then
        if string.sub(expectedType, 1, 6) == 'vector' then
            if not checkVectorType(value, expectedType) then
                table.insert(errors, {
                    field = path,
                    message = string.format("Expected %s, received %s", expectedType, type(value))
                })
                return
            end
        elseif type(value) ~= expectedType then
            table.insert(errors, {
                field = path,
                message = string.format("Expected %s, received %s", expectedType, type(value))
            })
            return
        end
    end

    -- Numeric range checks
    if type(value) == 'number' then
        if rule.min and value < rule.min then
            table.insert(errors, {
                field = path,
                message = string.format("Value %s is below minimum allowed (%s)", value, rule.min)
            })
        end
        if rule.max and value > rule.max then
            table.insert(errors, {
                field = path,
                message = string.format("Value %s exceeds maximum allowed (%s)", value, rule.max)
            })
        end
    end

    -- Whitelist / enum checks
    if rule.allowed and type(rule.allowed) == 'table' then
        local found = false
        for _, allowedVal in ipairs(rule.allowed) do
            if value == allowedVal then
                found = true
                break
            end
        end
        if not found then
            table.insert(errors, {
                field = path,
                message = string.format("Value '%s' is not in allowed set [%s]", tostring(value), table.concat(rule.allowed, ', '))
            })
        end
    end

    -- String length checks
    if type(value) == 'string' and rule.nonEmpty and string.len(value) == 0 then
        table.insert(errors, {
            field = path,
            message = 'String value cannot be empty'
        })
    end

    -- Custom predicate check
    if rule.validator and type(rule.validator) == 'function' then
        local ok, customMsg = rule.validator(value)
        if not ok then
            table.insert(errors, {
                field = path,
                message = customMsg or 'Custom validation predicate failed'
            })
        end
    end

    -- Nested table validation
    if rule.schema and type(value) == 'table' then
        for nestedKey, nestedRule in pairs(rule.schema) do
            local nestedPath = string.format('%s.%s', path, tostring(nestedKey))
            validateField(value[nestedKey], nestedRule, nestedPath, errors)
        end
    end
end

--- Validate a configuration table against a declarative schema
--- @param configTable table
--- @param schema table
--- @return boolean isValid
--- @return table errors
function ConfigValidator.validate(configTable, schema)
    local errors = {}

    if not configTable or type(configTable) ~= 'table' then
        return false, { { field = 'Config', message = 'Root config table is nil or invalid' } }
    end

    for field, rule in pairs(schema) do
        validateField(configTable[field], rule, field, errors)
    end

    return #errors == 0, errors
end

--- Report every problem on its own console line; error() only when haltOnError is true
--- @param configTable table
--- @param schema table
--- @param haltOnError? boolean
--- @return boolean
function ConfigValidator.assertValid(configTable, schema, haltOnError)
    local isValid, errors = ConfigValidator.validate(configTable, schema)
    if isValid then return true end

    for _, err in ipairs(errors) do
        lib.print.warn(('config %s: %s'):format(err.field, err.message))
    end

    if haltOnError then
        error(('[%s] stopped: %d invalid config value(s), see warnings above'):format(cache.resource, #errors), 0)
    end
    return false
end
