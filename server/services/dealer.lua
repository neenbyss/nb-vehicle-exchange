-- server/services/dealer.lua - dealerships: drafts, publication, disabling, duplication, profile, settings and slots.
DealerService = {}
DealerService.__index = DealerService

function DealerService.new(deps)
    return setmetatable({
        dealers = deps.dealers,
        employees = deps.employees,
        inventory = deps.inventory,
        contracts = deps.contracts,
        vehicles = deps.vehicles,
        audit = deps.audit,
        catalog = deps.catalog,
        valuation = deps.valuation,
    }, DealerService)
end

local function now()
    return os.time()
end

local function deepCopy(value)
    if type(value) ~= 'table' then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = deepCopy(item) end
    return copy
end

local function cleanText(value, maxLength, fallback)
    if type(value) ~= 'string' then return fallback or '' end
    local trimmed = value:match('^%s*(.-)%s*$') or ''
    if #trimmed > maxLength then trimmed = trimmed:sub(1, maxLength) end
    return trimmed
end

local function cleanCoords(value)
    if type(value) ~= 'table' then return nil end
    local x, y, z = tonumber(value.x), tonumber(value.y), tonumber(value.z)
    if not x or not y or not z then return nil end
    if math.abs(x) > 100000 or math.abs(y) > 100000 or math.abs(z) > 10000 then return nil end
    return { x = x + 0.0, y = y + 0.0, z = z + 0.0, heading = tonumber(value.heading) or 0.0 }
end

---Default settings of a new dealership, including the default commission rule.
---@return table
function DealerService:defaultSettings()
    local settings = DealerRules.settings(nil)
    settings.commission = deepCopy(Config.Business.defaultCommission)
    return settings
end

---@param raw any
---@return table
function DealerService:normalizeSettings(raw)
    local settings = DealerRules.settings(raw)
    if type(settings.commission) ~= 'table' or not FinanceRules.validateCommission(settings.commission) then
        settings.commission = deepCopy(Config.Business.defaultCommission)
    end
    if settings.commission.employeeOverrides == nil then settings.commission.employeeOverrides = {} end
    if settings.commission.negativeMargin == nil then settings.commission.negativeMargin = { type = 'none', value = 0 } end
    return settings
end

---@param payload table
---@return table profile
function DealerService:normalizeProfile(payload)
    payload = type(payload) == 'table' and payload or {}
    return {
        name = cleanText(payload.name, Config.Business.limits.maxNameLength or 80, 'Draft'),
        description = cleanText(payload.description, Config.Business.limits.maxDescriptionLength or 600, ''),
        logo = DealerRules.normalizeLogo(payload.logo) or '',
        accent = DealerRules.normalizeAccent(payload.accent) or '',
        location = cleanCoords(payload.location),
        attention = cleanCoords(payload.attention),
        society = cleanText(payload.society, 64, ''),
        societyAccount = cleanText(payload.societyAccount, 64, ''),
        ownerIdentifier = type(payload.ownerIdentifier) == 'string' and payload.ownerIdentifier:sub(1, 64) or nil,
        ownerName = cleanText(payload.ownerName, 100, ''),
        managerIdentifier = type(payload.managerIdentifier) == 'string' and payload.managerIdentifier:sub(1, 64) or nil,
        settings = self:normalizeSettings(payload.settings),
        slots = type(payload.slots) == 'table' and payload.slots or {},
    }
end

---@param src number
---@return table
local function adminActor(src)
    return { identifier = Framework.getIdentifier(src) or 'console', name = Framework.getName(src) or 'console' }
end

---@param dealer table
---@return table profile
function DealerService:draftOf(dealer)
    if type(dealer.draft) == 'table' and next(dealer.draft) ~= nil then
        return dealer.draft
    end
    local slots = {}
    for i, slot in ipairs(dealer.id and self.dealers.listSlots(dealer.id) or {}) do
        slots[i] = { id = slot.id, code = slot.code, coords = slot.coords, heading = slot.heading }
    end
    return {
        name = dealer.name, description = dealer.description, logo = dealer.logo, accent = dealer.accent,
        location = dealer.location, attention = dealer.attention, society = dealer.society,
        societyAccount = dealer.societyAccount, ownerIdentifier = dealer.ownerIdentifier, ownerName = dealer.ownerName,
        managerIdentifier = dealer.managerIdentifier, settings = self:normalizeSettings(dealer.settings), slots = slots,
    }
end

---@param profile table
---@param dealerId number|nil
---@return table[] slots cleaned
function DealerService:normalizeSlots(profileSlots, dealerId)
    local slots = {}
    if type(profileSlots) ~= "table" then return slots end
    local limit = Config.Business.limits.maxSlotsPerDealer or 40
    for index, raw in ipairs(profileSlots) do
        if #slots >= limit then break end
        local coords = cleanCoords(raw.coords or raw)
        if coords then
            slots[#slots + 1] = {
                id = tonumber(raw.id),
                code = cleanText(raw.code, 24, ('S%02d'):format(index)),
                coords = coords,
                heading = tonumber(raw.heading) or coords.heading or 0,
            }
        end
    end
    return slots
end

---Creates a dealership draft. Returns its id.
---@param src number
---@param payload table
---@return table envelope
function DealerService:createDraft(src, payload)
    local ok, err = DealerRules.validateProfile(payload)
    if not ok then return { success = false, error = err } end
    local maxDealers = Config.Business.limits.maxDealers or 50
    if self.dealers.count() >= maxDealers then return { success = false, error = 'dealer_limit' } end
    local profile = self:normalizeProfile(payload)
    profile.slots = self:normalizeSlots(profile.slots)
    local actor = adminActor(src)
    local id = self.dealers.create({
        name = profile.name, description = profile.description, logo = profile.logo, accent = profile.accent,
        location = profile.location, attention = profile.attention, society = profile.society,
        societyAccount = profile.societyAccount, ownerIdentifier = profile.ownerIdentifier, ownerName = profile.ownerName,
        managerIdentifier = profile.managerIdentifier, status = 'draft', draft = profile, settings = profile.settings,
        balance = 0, createdBy = actor.identifier,
    })
    if not id then return { success = false, error = 'unknown' } end
    self.audit:log(src, 'dealer_created', {
        referenceType = 'dealer', referenceId = id, after = { name = profile.name },
    })
    return { success = true, data = { dealer = self.dealers.get(id) } }
end

---Saves changes into the draft without touching the published dealership.
---@param src number
---@param dealerId number
---@param payload table
---@return table envelope
function DealerService:saveDraft(src, dealerId, payload)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local ok, err = DealerRules.validateProfile(payload)
    if not ok then return { success = false, error = err } end
    local current = self:draftOf(dealer)
    local merged = {}
    for key, value in pairs(current) do merged[key] = value end
    for key, value in pairs(payload) do merged[key] = value end
    local profile = self:normalizeProfile(merged)
    profile.slots = self:normalizeSlots(payload.slots ~= nil and payload.slots or current.slots, dealerId)
    self.dealers.update(dealerId, { draft = profile, name = profile.name, description = profile.description })
    self.audit:log(src, 'dealer_draft_saved', {
        referenceType = 'dealer', referenceId = dealerId, before = { name = dealer.name }, after = { name = profile.name },
    })
    return { success = true, data = { dealer = self.dealers.get(dealerId), draft = profile } }
end

---@param dealerId number
---@param profile table
---@param src number
---@return boolean ok, string|nil error
function DealerService:applySlots(src, dealerId, profileSlots)
    local existing = self.dealers.listSlots(dealerId)
    local byId = {}
    for _, slot in ipairs(existing) do byId[slot.id] = slot end
    local wanted = {}
    for _, slot in ipairs(profileSlots) do
        if slot.id and byId[slot.id] then
            wanted[slot.id] = true
            self.dealers.updateSlot(slot.id, { code = slot.code, coords = slot.coords, heading = slot.heading })
        else
            local newId = self.dealers.createSlot(dealerId, { code = slot.code, coords = slot.coords, heading = slot.heading })
            if newId then wanted[newId] = true end
        end
    end
    for _, slot in ipairs(existing) do
        if not wanted[slot.id] then
            if slot.vehicleId then
                for _, item in ipairs(self.inventory.listActiveByDealer(dealerId)) do
                    if item.slotId == slot.id then self.inventory.update(item.id, { slotId = 0 }) end
                end
            end
            self.dealers.deleteSlot(slot.id)
        end
    end
    return true, nil
end

---Publishes the draft: applies profile, settings and slots to the live dealership.
---@param src number
---@param dealerId number
---@param payload table|nil optional profile to apply together with the draft
---@return table envelope
function DealerService:publish(src, dealerId, payload)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local base = self:draftOf(dealer)
    if payload then
        for key, value in pairs(payload) do base[key] = value end
    end
    local ok, err = DealerRules.validateProfile(base)
    if not ok then return { success = false, error = err } end
    local profile = self:normalizeProfile(base)
    profile.slots = self:normalizeSlots(payload and payload.slots or (dealer.draft and dealer.draft.slots) or base.slots, dealerId)
    if not profile.ownerIdentifier or profile.ownerIdentifier == '' then
        return { success = false, error = 'owner_required' }
    end
    local ownerName = profile.ownerName
    if ownerName == '' then
        local online = Framework.getSourceFromIdentifier(profile.ownerIdentifier)
        ownerName = online and Framework.getName(online) or profile.ownerIdentifier
    end
    local before = {
        name = dealer.name, status = dealer.status, settings = dealer.settings,
        ownerIdentifier = dealer.ownerIdentifier, society = dealer.society,
    }
    self.dealers.update(dealerId, {
        name = profile.name, description = profile.description, logo = profile.logo, accent = profile.accent,
        location = profile.location, attention = profile.attention, society = profile.society,
        societyAccount = profile.societyAccount, ownerIdentifier = profile.ownerIdentifier, ownerName = ownerName,
        managerIdentifier = profile.managerIdentifier, status = 'published', settings = profile.settings,
        draft = {}, publishedAt = dealer.publishedAt or now(),
    })
    self:applySlots(src, dealerId, profile.slots)
    self:ensureOwner(dealerId, profile.ownerIdentifier, ownerName)
    self.audit:log(src, dealer.status == 'draft' and 'dealer_published' or 'dealer_updated', {
        referenceType = 'dealer', referenceId = dealerId, before = before,
        after = { name = profile.name, status = 'published', settings = profile.settings, ownerIdentifier = profile.ownerIdentifier, society = profile.society },
    })
    PublicEvent.emit('dealerPublished', src, { dealerId = dealerId, name = profile.name })
    return { success = true, data = { dealer = self.dealers.get(dealerId) } }
end

---@param dealerId number
---@param identifier string
---@param name string
function DealerService:ensureOwner(dealerId, identifier, name)
    if not identifier or identifier == '' then return end
    for _, employee in ipairs(self.employees:listByDealer(dealerId)) do
        if employee.role == 'owner' and employee.identifier ~= identifier then
            self.employees:updateRecord(employee.id, { role = 'manager' })
            self.employees:addEvent(employee.id, dealerId, 'updated', { before = { role = 'owner' }, after = { role = 'manager' } }, { identifier = 'system', name = 'system' })
        end
    end
    local existing = self.employees:getByDealerIdentifier(dealerId, identifier)
    if existing then
        if existing.role ~= 'owner' then self.employees:updateRecord(existing.id, { role = 'owner', status = 'active', firedAt = 0 }) end
        return
    end
    local id = self.employees:create({ dealerId = dealerId, identifier = identifier, name = name or identifier, role = 'owner', status = 'active', hiredAt = now() })
    if id then self.employees:addEvent(id, dealerId, 'hired', { role = 'owner' }, { identifier = 'system', name = 'system' }) end
end

---Disables a dealership. Operations, contracts and history are kept.
---@param src number
---@param dealerId number
---@return table envelope
function DealerService:disable(src, dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if dealer.status == 'disabled' then return { success = true, data = { dealer = dealer } } end
    self.dealers.update(dealerId, { status = 'disabled' })
    self.audit:log(src, 'dealer_disabled', {
        referenceType = 'dealer', referenceId = dealerId, before = { status = dealer.status }, after = { status = 'disabled' },
    })
    PublicEvent.emit('dealerDisabled', src, { dealerId = dealerId })
    return { success = true, data = { dealer = self.dealers.get(dealerId) } }
end

---@param src number
---@param dealerId number
---@return table envelope
function DealerService:enable(src, dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if dealer.status ~= 'disabled' then return { success = false, error = 'dealer_not_disabled' } end
    -- A draft that was disabled goes back to being a draft: only publishing validates it.
    local status = dealer.publishedAt and 'published' or 'draft'
    self.dealers.update(dealerId, { status = status })
    self.audit:log(src, 'dealer_enabled', {
        referenceType = 'dealer', referenceId = dealerId, before = { status = dealer.status }, after = { status = status },
    })
    if status == 'published' then PublicEvent.emit('dealerPublished', src, { dealerId = dealerId, name = dealer.name }) end
    return { success = true, data = { dealer = self.dealers.get(dealerId) } }
end

---Duplicates a dealership configuration as a new draft with fresh slots.
---@param src number
---@param dealerId number
---@return table envelope
function DealerService:duplicate(src, dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    if self.dealers.count() >= (Config.Business.limits.maxDealers or 50) then
        return { success = false, error = 'dealer_limit' }
    end
    local profile = deepCopy(self:draftOf(dealer))
    profile.name = cleanText(profile.name .. ' (copy)', Config.Business.limits.maxNameLength or 80, 'Copy')
    profile.ownerIdentifier = nil
    profile.ownerName = ''
    local slots = {}
    for i, slot in ipairs(self:normalizeSlots(profile.slots, dealerId)) do
        slots[i] = { code = slot.code, coords = slot.coords, heading = slot.heading }
    end
    profile.slots = slots
    profile.location = dealer.location
    profile.attention = dealer.attention
    profile.settings = self:normalizeSettings(dealer.settings)
    local actor = adminActor(src)
    local id = self.dealers.create({
        name = profile.name, description = profile.description, logo = profile.logo, accent = profile.accent,
        location = profile.location, attention = profile.attention, society = profile.society,
        societyAccount = profile.societyAccount, ownerIdentifier = nil, ownerName = '', managerIdentifier = nil,
        status = 'draft', draft = profile, settings = profile.settings, balance = 0, createdBy = actor.identifier,
    })
    if not id then return { success = false, error = 'unknown' } end
    self.audit:log(src, 'dealer_duplicated', {
        referenceType = 'dealer', referenceId = id, before = { source = dealerId }, after = { name = profile.name },
    })
    return { success = true, data = { dealer = self.dealers.get(id) } }
end

---Updates the live settings of a dealership. Restricted to employees with edit_settings (or admin).
---@param src number
---@param dealerId number
---@param rawSettings table
---@param reason string|nil
---@return table envelope
function DealerService:updateSettings(src, dealerId, rawSettings, reason)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_settings')
        if not ok then return { success = false, error = err } end
    end
    if type(rawSettings) ~= 'table' then return { success = false, error = 'invalid_payload' } end
    local before = self:normalizeSettings(dealer.settings)
    local merged = deepCopy(before)
    for key, value in pairs(rawSettings) do merged[key] = value end
    local settings = self:normalizeSettings(merged)
    if rawSettings.commission ~= nil then
        local ok, err = FinanceRules.validateCommission(rawSettings.commission)
        if not ok then return { success = false, error = err } end
    end
    self.dealers.update(dealerId, { settings = settings })
    self.audit:log(src, 'dealer_settings_updated', {
        reason = reason, referenceType = 'dealer', referenceId = dealerId, before = before, after = settings,
    })
    return { success = true, data = { settings = settings } }
end

---Updates the public profile of a dealership (name, description, logo, accent, attention point, schedule).
---@param src number
---@param dealerId number
---@param payload table
---@return table envelope
function DealerService:updateProfile(src, dealerId, payload)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_settings')
        if not ok then return { success = false, error = err } end
    end
    local logoChanged = payload.logo ~= nil and payload.logo ~= dealer.logo
    local ok, err = DealerRules.validateProfile({
        name = payload.name or dealer.name, description = payload.description or dealer.description,
        accent = payload.accent, logo = logoChanged and payload.logo or nil,
    })
    if not ok then return { success = false, error = err } end
    local before = { name = dealer.name, description = dealer.description, logo = dealer.logo, accent = dealer.accent, attention = dealer.attention }
    local update = {
        name = cleanText(payload.name, Config.Business.limits.maxNameLength or 80, dealer.name),
        description = cleanText(payload.description, Config.Business.limits.maxDescriptionLength or 600, dealer.description),
        logo = logoChanged and DealerRules.normalizeLogo(payload.logo) or dealer.logo,
        accent = payload.accent ~= nil and DealerRules.normalizeAccent(payload.accent) or dealer.accent,
    }
    if payload.attention ~= nil then
        local coords = cleanCoords(payload.attention)
        if not coords then return { success = false, error = 'invalid_location' } end
        update.attention = coords
    end
    if isAdmin then
        if payload.location ~= nil then
            local coords = cleanCoords(payload.location)
            if not coords then return { success = false, error = 'invalid_location' } end
            update.location = coords
        end
        if payload.society ~= nil then update.society = cleanText(payload.society, 64, '') end
        if payload.societyAccount ~= nil then update.societyAccount = cleanText(payload.societyAccount, 64, '') end
        if payload.ownerIdentifier ~= nil then
            update.ownerIdentifier = type(payload.ownerIdentifier) == 'string' and payload.ownerIdentifier:sub(1, 64) or nil
            update.ownerName = cleanText(payload.ownerName, 100, update.ownerIdentifier or '')
            if update.ownerIdentifier and update.ownerIdentifier ~= '' then
                self:ensureOwner(dealerId, update.ownerIdentifier, update.ownerName)
            end
        end
        if payload.managerIdentifier ~= nil then update.managerIdentifier = cleanText(payload.managerIdentifier, 64, '') end
    end
    self.dealers.update(dealerId, update)
    self.audit:log(src, 'dealer_profile_updated', {
        referenceType = 'dealer', referenceId = dealerId, before = before, after = update,
    })
    return { success = true, data = { dealer = self.dealers.get(dealerId) } }
end

-- Slots ---------------------------------------------------------------------------------------------------------

---@param src number
---@param dealerId number
---@param slot table { code?, coords, heading? }
---@return table envelope
function DealerService:addSlot(src, dealerId, slot)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return { success = false, error = 'dealer_missing' } end
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_slots')
        if not ok then return { success = false, error = err } end
    end
    local coords = cleanCoords(slot and (slot.coords or slot))
    if not coords then return { success = false, error = 'invalid_location' } end
    if self.dealers.countSlots(dealerId) >= (Config.Business.limits.maxSlotsPerDealer or 40) then
        return { success = false, error = 'slot_limit' }
    end
    local code = cleanText(slot.code, 24, ('S%02d'):format(self.dealers.countSlots(dealerId) + 1))
    local id = self.dealers.createSlot(dealerId, { code = code, coords = coords, heading = tonumber(slot.heading) or coords.heading or 0 })
    if not id then return { success = false, error = 'unknown' } end
    self.audit:log(src, 'slot_added', {
        referenceType = 'dealer', referenceId = dealerId, after = { slotId = id, code = code, coords = coords },
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { slot = self.dealers.getSlot(id) } }
end

---@param src number
---@param dealerId number
---@param slotId number
---@param fields table { code?, coords?, heading? }
---@return table envelope
function DealerService:updateSlot(src, dealerId, slotId, fields)
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_slots')
        if not ok then return { success = false, error = err } end
    end
    local slot = self.dealers.getSlot(slotId)
    if not slot or slot.dealerId ~= dealerId then return { success = false, error = 'slot_missing' } end
    local update = {}
    if fields.code ~= nil then update.code = cleanText(fields.code, 24, slot.code) end
    if fields.heading ~= nil then update.heading = tonumber(fields.heading) or slot.heading end
    if fields.coords ~= nil then
        local coords = cleanCoords(fields.coords)
        if not coords then return { success = false, error = 'invalid_location' } end
        update.coords = coords
    end
    if next(update) == nil then return { success = false, error = 'invalid_payload' } end
    self.dealers.updateSlot(slotId, update)
    self.audit:log(src, 'slot_updated', {
        referenceType = 'slot', referenceId = slotId, before = { code = slot.code, coords = slot.coords, heading = slot.heading }, after = update,
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { slot = self.dealers.getSlot(slotId) } }
end

---Removes a slot. If it holds a vehicle, the vehicle stays in the inventory without a slot.
---@param src number
---@param dealerId number
---@param slotId number
---@return table envelope
function DealerService:removeSlot(src, dealerId, slotId)
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_slots')
        if not ok then return { success = false, error = err } end
    end
    local slot = self.dealers.getSlot(slotId)
    if not slot or slot.dealerId ~= dealerId then return { success = false, error = 'slot_missing' } end
    local releasedVehicle = nil
    if slot.vehicleId then
        for _, item in ipairs(self.inventory.listActiveByDealer(dealerId)) do
            if item.slotId == slotId then
                self.inventory.update(item.id, { slotId = 0 })
                releasedVehicle = item.vehicleId
            end
        end
    end
    self.dealers.deleteSlot(slotId)
    self.audit:log(src, 'slot_removed', {
        referenceType = 'slot', referenceId = slotId, before = { code = slot.code, vehicleId = slot.vehicleId },
        after = { releasedVehicle = releasedVehicle },
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { releasedVehicle = releasedVehicle } }
end

---@param src number
---@param dealerId number
---@param inventoryId number
---@param slotId number|nil nil removes the assignment
---@return table envelope
function DealerService:assignSlot(src, dealerId, inventoryId, slotId)
    local isAdmin = SafeEvent.Can(src, 'admin')
    if not isAdmin then
        local actor = self.employees:fromSource(src, dealerId)
        local ok, err = self.employees:require(actor, 'edit_slots')
        if not ok then return { success = false, error = err } end
    end
    local item = self.inventory.get(inventoryId)
    if not item or item.dealerId ~= dealerId then return { success = false, error = 'inventory_missing' } end
    if Rules.INVENTORY_CLOSED[item.status] then return { success = false, error = 'inventory_closed' } end
    if item.slotId then
        self.dealers.clearSlot(item.slotId)
    end
    if slotId then
        local slot = self.dealers.getSlot(slotId)
        if not slot or slot.dealerId ~= dealerId then return { success = false, error = 'slot_missing' } end
        if slot.vehicleId and slot.vehicleId ~= item.vehicleId then return { success = false, error = 'slot_occupied' } end
        self.dealers.updateSlot(slotId, { status = 'occupied', vehicleId = item.vehicleId })
        self.inventory.update(inventoryId, { slotId = slotId })
    else
        self.inventory.update(inventoryId, { slotId = 0 })
    end
    self.audit:log(src, 'slot_assigned', {
        referenceType = 'inventory', referenceId = inventoryId, before = { slotId = item.slotId }, after = { slotId = slotId or 0 },
    })
    PublicEvent.emit('dealerInventoryChanged', 0, { dealerId = dealerId })
    return { success = true, data = { inventoryId = inventoryId, slotId = slotId } }
end

-- Queries -------------------------------------------------------------------------------------------------------

---@param dealer table
---@return table summary
function DealerService:summary(dealer)
    local counts = self.inventory.countByStatus(dealer.id)
    local active = 0
    for status, total in pairs(counts) do
        if not Rules.INVENTORY_CLOSED[status] then active = active + total end
    end
    return {
        id = dealer.id, name = dealer.name, description = dealer.description, logo = dealer.logo, accent = dealer.accent,
        status = dealer.status, society = dealer.society, ownerName = dealer.ownerName, balance = Billing.getBalance(dealer),
        inventory = { active = active, available = counts.available or 0, consignment = counts.consignment or 0, reserved = counts.reserved or 0, negotiating = counts.negotiating or 0, sold = counts.sold or 0, withdrawn = counts.withdrawn or 0 },
        publishedAt = dealer.publishedAt,
    }
end

---@return table[] published dealerships for the player tablet
function DealerService:publicList()
    local list = {}
    for _, dealer in ipairs(self.dealers.listPublished()) do
        local counts = self.inventory.countByStatus(dealer.id)
        local settings = self:normalizeSettings(dealer.settings)
        list[#list + 1] = {
            id = dealer.id, name = dealer.name, description = dealer.description, logo = dealer.logo,
            accent = dealer.accent, location = dealer.location, attention = dealer.attention,
            available = (counts.available or 0) + (counts.consignment or 0),
            autoSaleEnabled = settings.autoSaleEnabled == true,
            autoBuyEnabled = settings.autoBuyEnabled == true,
            consignmentEnabled = settings.consignmentEnabled ~= false,
            buyEnabled = settings.buyEnabled ~= false,
            sellEnabled = settings.sellEnabled ~= false,
            schedule = settings.schedule,
            open = DealerRules.isOpenAt(settings, DealerRules.hourOf(now())),
        }
    end
    return list
end

---@param dealerId number
---@return table|nil
function DealerService:publicDetail(dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer or dealer.status ~= 'published' then return nil end
    local settings = self:normalizeSettings(dealer.settings)
    local summary = self:summary(dealer)
    summary.location = dealer.location
    summary.attention = dealer.attention
    summary.settings = {
        categories = settings.categories, autoSaleEnabled = settings.autoSaleEnabled,
        autoBuyEnabled = settings.autoBuyEnabled, autoSale = settings.autoSale, autoBuy = settings.autoBuy,
        schedule = settings.schedule, display = settings.display, buyEnabled = settings.buyEnabled,
        sellEnabled = settings.sellEnabled, consignmentEnabled = settings.consignmentEnabled,
        maxInventory = settings.maxInventory, discountMaxPercent = settings.discountMaxPercent,
    }
    summary.open = DealerRules.isOpenAt(settings, DealerRules.hourOf(now()))
    return summary
end

---@param dealerId number
---@return table|nil data for the staff panel
function DealerService:staffView(dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return nil end
    local summary = self:summary(dealer)
    summary.description = dealer.description
    summary.location = dealer.location
    summary.attention = dealer.attention
    summary.settings = self:normalizeSettings(dealer.settings)
    summary.draft = dealer.draft
    summary.open = DealerRules.isOpenAt(summary.settings, DealerRules.hourOf(now()))
    summary.slots = self.dealers.listSlots(dealerId)
    return summary
end

---@return table[] all dealerships for the global administration panel
function DealerService:adminList()
    local list = {}
    for _, dealer in ipairs(self.dealers.listAll()) do
        local summary = self:summary(dealer)
        summary.employees = self.employees:countActive(dealer.id)
        summary.slots = self.dealers.countSlots(dealer.id)
        summary.ownerIdentifier = dealer.ownerIdentifier
        summary.societyAccount = dealer.societyAccount
        summary.settings = self:normalizeSettings(dealer.settings)
        summary.hasDraft = type(dealer.draft) == 'table' and next(dealer.draft) ~= nil
        summary.location = dealer.location
        summary.attention = dealer.attention
        summary.createdAt = dealer.createdAt
        summary.updatedAt = dealer.updatedAt
        list[#list + 1] = summary
    end
    return list
end

---@param dealerId number
---@return table|nil dealer, table draft
function DealerService:creatorDetail(dealerId)
    local dealer = self.dealers.get(dealerId)
    if not dealer then return nil end
    return dealer, self:draftOf(dealer)
end

---Builds the showroom data sent to clients: published dealerships with occupied slots and their real inventory.
---@return table[]
function DealerService:exhibitionData()
    local result = {}
    for _, dealer in ipairs(self.dealers.listPublished()) do
        local settings = self:normalizeSettings(dealer.settings)
        local slots = self.dealers.listSlots(dealer.id)
        local items = self.inventory.listActiveByDealer(dealer.id)
        local bySlot = {}
        for _, item in ipairs(items) do
            if item.slotId then bySlot[item.slotId] = item end
        end
        local display = {}
        local open = DealerRules.isOpenAt(settings, DealerRules.hourOf(now()))
        for _, slot in ipairs(slots) do
            local item = bySlot[slot.id]
            if item and (item.status == 'available' or item.status == 'consignment') then
                local vehicle = self.catalog:decorateVehicle(item.vehicle)
                display[#display + 1] = {
                    slotId = slot.id, code = slot.code, coords = slot.coords, heading = slot.heading,
                    inventoryId = item.id, source = item.source, status = item.status,
                    vehicle = {
                        id = item.vehicleId, plate = vehicle.plate, model = vehicle.model, modelLabel = vehicle.modelLabel,
                        photo = vehicle.photo, color = vehicle.color, mileage = vehicle.mileage,
                        engineHealth = vehicle.engineHealth, bodyHealth = vehicle.bodyHealth, category = vehicle.category,
                        listedPrice = item.listedPrice,
                    },
                }
            end
        end
        if #display > 0 or dealer.attention then
            result[#result + 1] = {
                id = dealer.id, name = dealer.name, logo = dealer.logo, accent = dealer.accent,
                attention = dealer.attention, open = open,
                autoSaleEnabled = settings.autoSaleEnabled == true and DealerRules.autoSaleAvailable(settings, DealerRules.hourOf(now())),
                display = settings.display, slots = display,
            }
        end
    end
    return result
end
