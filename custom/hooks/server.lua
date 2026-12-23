-- custom/hooks/server.lua - owner integration points. Each function is a safe no-op by default;
-- replace the body to connect your dispatch, society, logs or vehicle-keys resource.
Hooks = {}

---Called when an activity should alert the police. Server-side so the alert cannot be faked by a client.
---@param src number
---@param coords vector3
---@param data { code: string, titleKey: string }
function Hooks.dispatchAlert(src, coords, data) end

---@param society string job name
---@param amount number
---@return boolean
function Hooks.addSocietyMoney(society, amount)
    return false
end

---Hands the keys of a vehicle to a player after a transfer. Implement with your vehicle-keys resource.
---@param src number
---@param vehicle number entity handle (0 when the vehicle is stored)
---@param plate string
function Hooks.giveVehicleKeys(src, vehicle, plate) end

---Removes the keys of a plate from a player after selling the vehicle. Implement with your vehicle-keys resource.
---@param src number
---@param plate string
function Hooks.revokeVehicleKeys(src, plate) end

---Audit log. Default sends a Discord embed when a webhook is configured (convar or config/server.lua).
---@param category string
---@param titleKey string locale key
---@param fields { nameKey: string, value: string|number }[]
function Hooks.log(category, titleKey, fields)
    local url = ServerConfig and ServerConfig.Webhook or ''
    if url == '' then return end

    local embedFields = {}
    for i, field in ipairs(fields) do
        embedFields[i] = { name = L(field.nameKey), value = tostring(field.value), inline = true }
    end

    PerformHttpRequest(url, function() end, 'POST', json.encode({
        embeds = { { title = L(titleKey), fields = embedFields, footer = { text = ('%s - %s'):format(cache.resource, category) } } },
    }), { ['Content-Type'] = 'application/json' })
end
