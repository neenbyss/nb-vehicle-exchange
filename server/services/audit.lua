-- server/services/audit.lua - administrative audit trail with optional webhook log.
AuditService = {}
AuditService.__index = AuditService

function AuditService.new(deps)
    return setmetatable({ audit = deps.audit }, AuditService)
end

local function actorOf(src)
    src = tonumber(src)
    if not src or src <= 0 then
        return { identifier = 'console', name = 'console' }
    end
    return {
        identifier = Framework.getIdentifier(src) or ('src:' .. tostring(src)),
        name = Framework.getName(src) or ('#' .. tostring(src)),
    }
end

---Records an administrative action. src may be 0 for the server console.
---@param src number
---@param action string
---@param opts? { reason?: string, before?: table, after?: table, referenceType?: string, referenceId?: string|number }
function AuditService:log(src, action, opts)
    opts = opts or {}
    local actor = actorOf(src)
    self.audit.add({
        adminIdentifier = actor.identifier,
        adminName = actor.name,
        action = action,
        reason = opts.reason,
        before = opts.before,
        after = opts.after,
        referenceType = opts.referenceType,
        referenceId = opts.referenceId,
    })
    Hooks.log('audit', 'audit.logged', {
        { nameKey = 'audit.field.admin', value = actor.name },
        { nameKey = 'audit.field.action', value = action },
        { nameKey = 'audit.field.reason', value = opts.reason or '-' },
        { nameKey = 'audit.field.reference', value = ('%s:%s'):format(opts.referenceType or '-', tostring(opts.referenceId or '-')) },
    })
end

---@param filters table
---@return table[] entries, number total
function AuditService:list(filters)
    return self.audit.list(filters)
end
