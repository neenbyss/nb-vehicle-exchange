-- custom/notify/server.lua — server → player notifications travel as a locale key so each client
-- renders its own language.
Notify = {}

---@param src number
---@param key string locale key
---@param params? table
---@param kind? 'inform'|'success'|'error'|'warning'
function Notify.send(src, key, params, kind)
    TriggerClientEvent(('%s:client:notify'):format(cache.resource), src, key, params, kind)
end
