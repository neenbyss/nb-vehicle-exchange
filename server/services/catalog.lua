-- server/services/catalog.lua - vehicle labels and photos. Photos come from the vehicle row, then from the
-- optional Admin Car catalog (nb-carmanager); when none exists the interface draws its own placeholder.
CatalogService = {}
CatalogService.__index = CatalogService

function CatalogService.new(deps)
    return setmetatable({ source = deps.source }, CatalogService)
end

---@param model string
---@return string
function CatalogService:label(model)
    local models = (Config.Valuation and Config.Valuation.models) or {}
    local entry = models[model or '']
    if type(entry) == 'table' and type(entry.label) == 'string' and entry.label ~= '' then return entry.label end
    if type(model) ~= 'string' or model == '' then return 'unknown' end
    return model:upper()
end

---@param model string
---@return string|nil category
function CatalogService:category(model)
    local models = (Config.Valuation and Config.Valuation.models) or {}
    local entry = models[model or '']
    if type(entry) == 'table' and type(entry.category) == 'string' then return entry.category end
    return nil
end

---@param model string
---@return number|nil price
function CatalogService:referencePrice(model)
    return (Config.Valuation and Config.Valuation.referencePrices or {})[model or '']
end

---@param model string
---@param storedUrl string|nil
---@return string|nil
function CatalogService:photo(model, storedUrl)
    if type(storedUrl) == 'string' and storedUrl ~= '' then return storedUrl end
    return self.source.photoForModel(model)
end

---Returns a display copy of a vehicle with label and photo resolved.
---@param vehicle table
---@return table
function CatalogService:decorateVehicle(vehicle)
    if not vehicle then return nil end
    local copy = {}
    for key, value in pairs(vehicle) do copy[key] = value end
    copy.mods = VehicleRules.upgrades(vehicle.mods)
    copy.modelLabel = vehicle.modelLabel or self:label(vehicle.model)
    copy.photo = self:photo(vehicle.model, vehicle.photoUrl)
    copy.category = vehicle.category or self:category(vehicle.model)
    return copy
end

---@return table[] list of { model, url } for the creator picker
function CatalogService:photoIndex()
    return self.source.photoIndex()
end
