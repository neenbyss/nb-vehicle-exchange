-- custom/target/client/none.lua — no target resource: proximity point + text UI + rebindable key.
-- Uses only the first option of each registration; servers without a target resource get one action per spot.
if Integrations.target ~= 'none' then return end

local points = {}
local active

Target = { name = 'none' }

local function hidePrompt(id)
    if active == id then
        lib.hideTextUI()
        active = nil
    end
end

local function addPoint(id, coordsFn, options)
    Target.remove(id)
    local opt = options[1]
    local distance = opt.distance or 2.0

    local point = lib.points.new({ coords = coordsFn(), distance = distance + 1.0 })

    function point:nearby()
        local inRange = self.currentDistance <= distance and (not opt.canInteract or opt.canInteract())
        if inRange and active ~= id then
            active = id
            lib.showTextUI(opt.label)
        elseif not inRange then
            hidePrompt(id)
        end
    end

    function point:onExit()
        hidePrompt(id)
    end

    points[id] = { point = point, option = opt, coordsFn = coordsFn }
end

lib.addKeybind({
    name = ('%s_interact'):format(cache.resource),
    description = L('keybinds.interact'),
    defaultKey = 'E',
    onPressed = function()
        local entry = active and points[active]
        if entry then entry.option.onSelect({ coords = entry.coordsFn() }) end
    end,
})

function Target.addBoxZone(id, zone, options)
    addPoint(id, function() return zone.coords end, options)
end

function Target.addLocalEntity(id, entity, options)
    addPoint(id, function() return GetEntityCoords(entity) end, options)
end

-- Model targeting has no position to anchor a point; register entities instead when no target resource exists.
function Target.addModel() end

function Target.remove(id)
    local entry = points[id]
    if not entry then return end
    hidePrompt(id)
    entry.point:remove()
    points[id] = nil
end

function Target.removeAll()
    for id in pairs(points) do Target.remove(id) end
end
