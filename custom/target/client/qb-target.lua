-- custom/target/client/qb-target.lua
if Integrations.target ~= 'qb-target' then return end

local qb = exports['qb-target']
local registered = {}

Target = { name = 'qb-target' }

local function convert(options)
    local out, maxDistance = {}, 0.0
    for i, opt in ipairs(options) do
        local distance = opt.distance or 2.0
        if distance > maxDistance then maxDistance = distance end
        out[i] = {
            label = opt.label,
            icon = opt.icon,
            canInteract = opt.canInteract,
            action = function(entity) opt.onSelect({ entity = entity, coords = entity and GetEntityCoords(entity) or nil }) end,
        }
    end
    return { options = out, distance = maxDistance }
end

function Target.addBoxZone(id, zone, options)
    Target.remove(id)
    local name = ('%s:%s'):format(cache.resource, id)
    local z = zone.coords
    qb:AddBoxZone(name, z, zone.size.x, zone.size.y, {
        name = name,
        heading = zone.rotation or 0.0,
        minZ = z.z - zone.size.z / 2,
        maxZ = z.z + zone.size.z / 2,
        debugPoly = zone.debug,
    }, convert(options))
    registered[id] = { kind = 'zone', handle = name }
end

function Target.addLocalEntity(id, entity, options)
    Target.remove(id)
    qb:AddTargetEntity(entity, convert(options))
    registered[id] = { kind = 'entity', handle = entity, labels = options }
end

function Target.addModel(id, models, options)
    Target.remove(id)
    qb:AddTargetModel(models, convert(options))
    registered[id] = { kind = 'model', handle = models, labels = options }
end

local function labels(options)
    local list = {}
    for i, opt in ipairs(options) do list[i] = opt.label end
    return list
end

function Target.remove(id)
    local entry = registered[id]
    if not entry then return end
    if entry.kind == 'zone' then
        qb:RemoveZone(entry.handle)
    elseif entry.kind == 'entity' then
        qb:RemoveTargetEntity(entry.handle, labels(entry.labels))
    else
        qb:RemoveTargetModel(entry.handle, labels(entry.labels))
    end
    registered[id] = nil
end

function Target.removeAll()
    for id in pairs(registered) do Target.remove(id) end
end
