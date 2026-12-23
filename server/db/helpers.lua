-- server/db/helpers.lua - small conversions shared by the repositories. No SQL lives here.
DbHelpers = {}

---@param value any
---@return string|nil
function DbHelpers.encode(value)
    if value == nil then return nil end
    if type(value) == 'string' then return value end
    return json.encode(value)
end

---@param value any
---@return table|nil
function DbHelpers.decode(value)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return nil end
    local ok, result = pcall(json.decode, value)
    if ok and type(result) == 'table' then return result end
    return nil
end

---@param value any
---@return number|nil
function DbHelpers.num(value)
    if value == nil then return nil end
    return tonumber(value)
end

---@param value any
---@return boolean
function DbHelpers.bool(value)
    return value == true or value == 1 or value == '1'
end

---@return number
function DbHelpers.now()
    return os.time()
end

---Builds a parameterized UPDATE from a whitelist of columns.
---@param tableName string
---@param id number
---@param fields table
---@param columns table<string, string> map field name -> column name
---@return number affectedRows
function DbHelpers.update(tableName, id, fields, columns)
    local sets, params = {}, {}
    for field, column in pairs(columns) do
        if fields[field] ~= nil then
            sets[#sets + 1] = ('`%s` = ?'):format(column)
            params[#params + 1] = fields[field]
        end
    end
    if #sets == 0 then return 0 end
    params[#params + 1] = id
    return MySQL.update.await(('UPDATE `%s` SET %s WHERE `id` = ?'):format(tableName, table.concat(sets, ', ')), params) or 0
end

---Escapes a LIKE term so user input cannot inject wildcards.
---@param term string
---@return string
function DbHelpers.like(term)
    return (tostring(term):gsub('[!%%_]', '!%0'))
end

---Builds "WHERE" clauses from a list of conditions and appends params.
---@param where table
---@param clause string
---@param ... any
function DbHelpers.add(where, clause, ...)
    where[#where + 1] = clause
    local params = { ... }
    for i = 1, #params do where.params[#where.params + 1] = params[i] end
end

---Creates a where accumulator with its own params list.
---@return table
function DbHelpers.where()
    local list = { params = {} }
    function list:add(clause, ...)
        self[#self + 1] = clause
        for i = 1, select('#', ...) do self.params[#self.params + 1] = select(i, ...) end
    end
    function list:sql()
        if #self == 0 then return '' end
        return ' WHERE ' .. table.concat(self, ' AND ')
    end
    return list
end
