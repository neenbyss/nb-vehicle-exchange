-- custom/notify/client.lua — the only place that decides how notifications look. Default: ox_lib.
-- Replace the body of Notify.show to use another notification resource; keep the signature.
Notify = {}

---@param text string already translated
---@param kind? 'inform'|'success'|'error'|'warning'
---@param duration? number ms
function Notify.show(text, kind, duration)
    lib.notify({ description = text, type = kind or 'inform', duration = duration or 5000 })
end

---@param key string locale key
---@param params? table
---@param kind? 'inform'|'success'|'error'|'warning'
function Notify.key(key, params, kind)
    Notify.show(L(key, params), kind)
end

RegisterNetEvent(('%s:client:notify'):format(cache.resource), function(key, params, kind)
    if type(key) ~= 'string' then return end
    Notify.key(key, type(params) == 'table' and params or nil, kind)
end)
