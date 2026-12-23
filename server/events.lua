---@diagnostic disable: undefined-global
-- server/events.lua — integration events for other resources. Server-local TriggerEvent only, so a client can
-- never fire one; emit after the change is committed.
PublicEvent = {}

local prefix = ('%s:server:'):format(cache.resource)

---Emits `<resource>:server:<name>` with { v, src, ...data }.
---@param name string past-tense camelCase fact, e.g. 'lockerRented'
---@param src number player server id, 0 when the server acted
---@param data? table stable camelCase fields
---@param version? integer payload schema version, default 1; increase it when a field is removed or changes meaning
function PublicEvent.emit(name, src, data, version)
    local payload = { v = version or 1, src = src or 0 }
    if data then
        for key, value in pairs(data) do
            if payload[key] == nil then payload[key] = value end
        end
    end

    local ok, err = pcall(TriggerEvent, prefix .. name, payload)
    if not ok then
        lib.print.warn(('public event %s failed in a listener: %s'):format(name, err))
    end
end
