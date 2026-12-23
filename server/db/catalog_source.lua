-- server/db/catalog_source.lua - optional, read-only lookup of vehicle photos produced by nb-carmanager.
-- The tables belong to that resource; this file only reads them and never writes. When the resource or its
-- tables are absent every function answers nil, so the interface falls back to its own placeholder image.
CatalogSourceRepository = {}

local cache = {}
local CACHE_TTL_SECONDS = 300
local failedUntil = 0

local function available()
    if Integrations.catalog == 'none' then return false end
    if os.time() < failedUntil then return false end
    local state = GetResourceState('nb-carmanager')
    return state == 'started' or state == 'starting'
end

---@param model string spawn name
---@return string|nil url
function CatalogSourceRepository.photoForModel(model)
    if type(model) ~= 'string' or model == '' then return nil end
    model = model:lower()
    local entry = cache[model]
    local now = os.time()
    if entry and (now - entry.at) < CACHE_TTL_SECONDS then return entry.url end
    if not available() then return nil end

    local ok, url = pcall(function()
        local row = MySQL.single.await([[
            SELECT p.`url` FROM `nb_carmanager_photos` p
            JOIN `nb_carmanager_models` m ON m.`id` = p.`model_id`
            WHERE m.`spawn_name` = ? AND p.`status` = 'completed' AND p.`url` IS NOT NULL AND p.`url` <> ''
            ORDER BY p.`is_main` DESC, p.`id` DESC LIMIT 1
        ]], { model })
        return row and row.url or nil
    end)
    if not ok then
        failedUntil = now + 60
        return nil
    end
    cache[model] = { url = url, at = now }
    return url
end

---@return table[] list of models with a photo, used by the creator catalog preview
function CatalogSourceRepository.photoIndex()
    if not available() then return {} end
    local ok, rows = pcall(function()
        return MySQL.query.await([[
            SELECT m.`spawn_name` AS model, p.`url` AS url FROM `nb_carmanager_photos` p
            JOIN `nb_carmanager_models` m ON m.`id` = p.`model_id`
            WHERE p.`status` = 'completed' AND p.`url` IS NOT NULL AND p.`url` <> ''
            ORDER BY p.`is_main` DESC, p.`id` DESC LIMIT 500
        ]]) or {}
    end)
    if not ok then
        failedUntil = os.time() + 60
        return {}
    end
    local seen, list = {}, {}
    for _, row in ipairs(rows) do
        if row.model and not seen[row.model] then
            seen[row.model] = true
            list[#list + 1] = { model = row.model, url = row.url }
        end
    end
    return list
end

function CatalogSourceRepository.clearCache()
    cache = {}
end
