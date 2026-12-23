-- custom/garage/server/qbx_qb.lua - garage adapter for the QBCore / Qbox default table `player_vehicles`.
-- Columns are discovered once, so servers with extra or missing columns keep working.
if Integrations.garage ~= 'qbx_qb' then return end

local TABLE = 'player_vehicles'
local columns = nil

Garage = { name = 'qbx_qb' }

-- GTA reports health 0-1000; the registry stores a condition percentage (0-100), which is what valuation and
-- dealership rules expect. Convert at this boundary only.
local function toPercent(value)
    value = tonumber(value)
    if not value then return nil end
    return math.floor(math.max(0, math.min(1000, value)) / 10 * 100 + 0.5) / 100
end

local function fromPercent(value)
    value = tonumber(value)
    if not value then return 1000 end
    return math.floor(math.max(0, math.min(100, value)) * 10 + 0.5)
end

local function decode(value)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return nil end
    local ok, result = pcall(json.decode, value)
    return ok and type(result) == 'table' and result or nil
end

local function loadColumns()
    if columns then return columns end
    columns = {}
    local ok, rows = pcall(function()
        return MySQL.query.await(
            'SELECT `COLUMN_NAME` FROM `information_schema`.`COLUMNS` WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = ?',
            { TABLE }) or {}
    end)
    if not ok then return columns end
    for _, row in ipairs(rows) do columns[row.COLUMN_NAME or row.column_name] = true end
    return columns
end

local function has(name)
    return loadColumns()[name] == true
end

local function selectList()
    local wanted = { 'id', 'citizenid', 'plate', 'vehicle', 'hash', 'mods', 'garage', 'state', 'fuel', 'engine', 'body', 'color1', 'color2' }
    local list = {}
    for _, name in ipairs(wanted) do
        if has(name) then list[#list + 1] = ('`%s`'):format(name) end
    end
    return table.concat(list, ', ')
end

local function toUnit(row)
    if not row then return nil end
    local state = tonumber(row.state)
    local unit = {
        unitId = tostring(row.id),
        ownerIdentifier = row.citizenid,
        plate = row.plate,
        model = type(row.vehicle) == 'string' and row.vehicle:lower() or nil,
        modelHash = tonumber(row.hash),
        props = decode(row.mods),
        garage = row.garage,
        state = state == 1 and 'garaged' or (state == 2 and 'impounded' or 'out'),
        fuel = tonumber(row.fuel),
        engineHealth = toPercent(row.engine),
        bodyHealth = toPercent(row.body),
        color = row.color1 and tostring(row.color1) or nil,
    }
    return unit
end

function Garage.listVehicles(identifier)
    if not has('citizenid') then return {} end
    local ok, rows = pcall(function()
        return MySQL.query.await(
            ('SELECT %s FROM `%s` WHERE `citizenid` = ? LIMIT 200'):format(selectList(), TABLE), { identifier }) or {}
    end)
    if not ok then return {} end
    local list = {}
    for _, row in ipairs(rows) do
        local unit = toUnit(row)
        if unit then list[#list + 1] = unit end
    end
    return list
end

function Garage.findByPlate(identifier, plateNorm)
    if not has('citizenid') then return nil end
    local ok, row = pcall(function()
        return MySQL.single.await(
            ("SELECT %s FROM `%s` WHERE `citizenid` = ? AND REPLACE(UPPER(`plate`), ' ', '') = ? LIMIT 1"):format(selectList(), TABLE),
            { identifier, plateNorm })
    end)
    if not ok then return nil end
    return toUnit(row)
end

function Garage.findByPlateAny(plateNorm)
    local ok, row = pcall(function()
        return MySQL.single.await(
            ("SELECT %s FROM `%s` WHERE REPLACE(UPPER(`plate`), ' ', '') = ? LIMIT 1"):format(selectList(), TABLE),
            { plateNorm })
    end)
    if not ok or not row then return nil, nil end
    return toUnit(row), row.citizenid
end

function Garage.transfer(unitId, fromIdentifier, toIdentifier)
    local id = tonumber(unitId)
    if not id then return false, 'invalid_unit' end
    local sets, params = { '`citizenid` = ?' }, { toIdentifier }
    if has('license') then
        sets[#sets + 1] = '`license` = ?'
        params[#params + 1] = toIdentifier
    end
    params[#params + 1] = id
    params[#params + 1] = fromIdentifier
    local ok, affected = pcall(function()
        return MySQL.update.await(
            ('UPDATE `%s` SET %s WHERE `id` = ? AND `citizenid` = ?'):format(TABLE, table.concat(sets, ', ')), params)
    end)
    if not ok then return false, 'garage_unavailable' end
    if (tonumber(affected) or 0) == 0 then return false, 'garage_unit_missing' end
    return true, nil
end

function Garage.takeOwnership(unitId, fromIdentifier)
    local id = tonumber(unitId)
    if not id then return false, 'invalid_unit' end
    local ok, affected = pcall(function()
        return MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ? AND `citizenid` = ?'):format(TABLE), { id, fromIdentifier })
    end)
    if not ok then return false, 'garage_unavailable' end
    if (tonumber(affected) or 0) == 0 then return false, 'garage_unit_missing' end
    return true, nil
end

function Garage.renamePlate(unitId, oldPlate, newPlate, ownerIdentifier)
    local id = tonumber(unitId)
    if not id then return false, 'invalid_unit' end
    local ok, affected = pcall(function()
        return MySQL.update.await(
            ('UPDATE `%s` SET `plate` = ? WHERE `id` = ? AND `citizenid` = ?'):format(TABLE),
            { newPlate, id, ownerIdentifier })
    end)
    if not ok then return false, 'garage_unavailable' end
    return (tonumber(affected) or 0) > 0, nil
end

function Garage.deliver(identifier, data)
    if not has('citizenid') or not has('plate') then return false, nil, 'garage_unavailable' end
    local names, values, marks = {}, {}, {}
    local function add(column, value)
        if not has(column) then return end
        names[#names + 1] = ('`%s`'):format(column)
        marks[#marks + 1] = '?'
        values[#values + 1] = value
    end
    add('citizenid', identifier)
    add('license', identifier)
    add('vehicle', tostring(data.model or ''):lower())
    add('hash', tonumber(data.modelHash) or GetHashKey(data.model or 'adder'))
    add('mods', json.encode(data.mods or {}))
    add('plate', data.plate)
    add('garage', data.garage or Config.Transfer.defaultGarage)
    add('state', 1)
    add('fuel', tonumber(data.fuel) or 100)
    add('engine', fromPercent(data.engineHealth))
    add('body', fromPercent(data.bodyHealth))
    add('color1', tonumber(data.color) or 0)
    local ok, id = pcall(function()
        return MySQL.insert.await(('INSERT INTO `%s` (%s) VALUES (%s)'):format(TABLE, table.concat(names, ', '), table.concat(marks, ', ')), values)
    end)
    if not ok then return false, nil, 'garage_unavailable' end
    return true, id and tostring(id) or nil, nil
end
