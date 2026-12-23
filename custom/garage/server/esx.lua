-- custom/garage/server/esx.lua - garage adapter for the ESX Legacy default table `owned_vehicles`.
-- The unit id is the plate; `vehicle` is a JSON document with the model hash, plate and modifications.
if Integrations.garage ~= 'esx' then return end

local TABLE = 'owned_vehicles'
local columns = nil

Garage = { name = 'esx' }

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

local function toUnit(row)
    if not row then return nil end
    local props = decode(row.vehicle)
    local unit = {
        unitId = row.plate,
        ownerIdentifier = row.owner,
        plate = row.plate,
        model = props and (props.model or props.vehicle) and tostring(props.model or props.vehicle):lower() or nil,
        modelHash = props and tonumber(props.model) or nil,
        props = props,
        garage = has('parking') and row.parking or nil,
        state = (tonumber(row.stored) == 1 or row.stored == true) and 'garaged' or 'out',
        color = props and props.color1 and tostring(props.color1) or nil,
    }
    return unit
end

local function selectList()
    local wanted = { 'owner', 'plate', 'vehicle', 'stored', 'parking' }
    local list = {}
    for _, name in ipairs(wanted) do
        if has(name) then list[#list + 1] = ('`%s`'):format(name) end
    end
    return table.concat(list, ', ')
end

function Garage.listVehicles(identifier)
    if not has('owner') then return {} end
    local ok, rows = pcall(function()
        return MySQL.query.await(
            ('SELECT %s FROM `%s` WHERE `owner` = ? LIMIT 200'):format(selectList(), TABLE), { identifier }) or {}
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
    local ok, row = pcall(function()
        return MySQL.single.await(
            ("SELECT %s FROM `%s` WHERE `owner` = ? AND REPLACE(UPPER(`plate`), ' ', '') = ? LIMIT 1"):format(selectList(), TABLE),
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
    return toUnit(row), row.owner
end

function Garage.transfer(unitId, fromIdentifier, toIdentifier)
    local ok, affected = pcall(function()
        return MySQL.update.await(
            ('UPDATE `%s` SET `owner` = ? WHERE `plate` = ? AND `owner` = ?'):format(TABLE),
            { toIdentifier, unitId, fromIdentifier })
    end)
    if not ok then return false, 'garage_unavailable' end
    if (tonumber(affected) or 0) == 0 then return false, 'garage_unit_missing' end
    return true, nil
end

function Garage.takeOwnership(unitId, fromIdentifier)
    local ok, affected = pcall(function()
        return MySQL.update.await(('DELETE FROM `%s` WHERE `plate` = ? AND `owner` = ?'):format(TABLE), { unitId, fromIdentifier })
    end)
    if not ok then return false, 'garage_unavailable' end
    if (tonumber(affected) or 0) == 0 then return false, 'garage_unit_missing' end
    return true, nil
end

function Garage.renamePlate(unitId, oldPlate, newPlate, ownerIdentifier)
    local ok, affected = pcall(function()
        return MySQL.update.await(
            ('UPDATE `%s` SET `plate` = ? WHERE `plate` = ? AND `owner` = ?'):format(TABLE),
            { newPlate, oldPlate, ownerIdentifier })
    end)
    if not ok then return false, 'garage_unavailable' end
    return (tonumber(affected) or 0) > 0, nil
end

function Garage.deliver(identifier, data)
    local props = type(data.mods) == 'table' and data.mods or {}
    props.model = props.model or GetHashKey(data.model or 'adder')
    props.plate = data.plate
    local names = { '`owner`', '`plate`', '`vehicle`' }
    local marks = { '?', '?', '?' }
    local values = { identifier, data.plate, json.encode(props) }
    if has('stored') then
        names[#names + 1] = '`stored`'
        marks[#marks + 1] = '?'
        values[#values + 1] = 1
    end
    if has('parking') then
        names[#names + 1] = '`parking`'
        marks[#marks + 1] = '?'
        values[#values + 1] = data.garage or Config.Transfer.defaultGarage
    end
    local ok, id = pcall(function()
        return MySQL.insert.await(('INSERT INTO `%s` (%s) VALUES (%s)'):format(TABLE, table.concat(names, ', '), table.concat(marks, ', ')), values)
    end)
    if not ok then return false, nil, 'garage_unavailable' end
    return true, id and tostring(id) or data.plate, nil
end
