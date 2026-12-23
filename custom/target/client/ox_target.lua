-- custom/target/client/ox_target.lua
if Integrations.target ~= 'ox_target' then return end

local ox = exports.ox_target
local registered = {}

Target = { name = 'ox_target' }

local function convert(options)
    local out = {}
    for i, opt in ipairs(options) do
        out[i] = {
            name = opt.name,
            label = opt.label,
            icon = opt.icon,
            distance = opt.distance or 2.0,
            canInteract = opt.canInteract,
            onSelect = function(data) opt.onSelect({ entity = data.entity, coords = data.coords }) end,
        }
    end
    return out
end

---@param id string
---@param zone { coords: vector3, size: vector3, rotation?: number, debug?: boolean }
---@param options NormalizedTargetOption[]
function Target.addBoxZone(id, zone, options)
    Target.remove(id)
    local handle = ox:addBoxZone({ coords = zone.coords, size = zone.size, rotation = zone.rotation or 0.0, debug = zone.debug, options = convert(options) })
    registered[id] = { kind = 'zone', handle = handle }
end

function Target.addLocalEntity(id, entity, options)
    Target.remove(id)
    ox:addLocalEntity(entity, convert(options))
    registered[id] = { kind = 'entity', handle = entity, names = options }
end

function Target.addModel(id, models, options)
    Target.remove(id)
    ox:addModel(models, convert(options))
    registered[id] = { kind = 'model', handle = models, names = options }
end

local function optionNames(options)
    local names = {}
    for i, opt in ipairs(options) do names[i] = opt.name end
    return names
end

function Target.remove(id)
    local entry = registered[id]
    if not entry then return end
    if entry.kind == 'zone' then
        ox:removeZone(entry.handle)
    elseif entry.kind == 'entity' then
        ox:removeLocalEntity(entry.handle, optionNames(entry.names))
    else
        ox:removeModel(entry.handle, optionNames(entry.names))
    end
    registered[id] = nil
end

function Target.removeAll()
    for id in pairs(registered) do Target.remove(id) end
end
