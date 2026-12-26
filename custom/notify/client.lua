-- custom/notify/client.lua — the only place that decides how notifications look: nb-hud while it runs, ox_lib otherwise.
-- Replace the body of Notify.show to use another notification resource; keep the signature.
Notify = {}

local HUD = 'nb-hud'

-- Asked on every message, so the start order does not matter. A HUD without this export, or with its notifications off, answers no.
local function showInHud(notice)
    if GetResourceState(HUD) ~= 'started' then return false end
    local ok, result = pcall(function() return exports[HUD]:Notify(notice) end)
    return ok and type(result) == 'table' and result.success == true
end

---@param text string already translated
---@param kind? 'inform'|'success'|'error'|'warning'
---@param duration? number ms
function Notify.show(text, kind, duration)
    kind = kind or 'inform'
    if showInHud({ description = text, type = kind, duration = duration }) then return end
    lib.notify({ description = text, type = kind, duration = duration or 5000 })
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
