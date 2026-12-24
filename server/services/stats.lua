-- server/services/stats.lua - commercial statistics computed from real contracts, commissions and inventory.
StatsService = {}
StatsService.__index = StatsService

function StatsService.new(deps)
    return setmetatable({
        contracts = deps.contracts,
        finance = deps.finance,
        inventory = deps.inventory,
        negotiations = deps.negotiations,
        staff = deps.employees,
        dealers = deps.dealers,
    }, StatsService)
end

local function now()
    return os.time()
end

local function startOfDay(ts)
    local date = os.date('*t', ts)
    date.hour, date.min, date.sec = 0, 0, 0
    return os.time(date)
end

local function startOfMonth(ts)
    local date = os.date('*t', ts)
    date.day, date.hour, date.min, date.sec = 1, 0, 0, 0
    return os.time(date)
end

local function endOfMonth(ts)
    local date = os.date('*t', ts)
    date.day = 1
    date.hour, date.min, date.sec = 0, 0, 0
    date.month = date.month + 1
    return os.time(date) - 1
end

---Resolves a period name into an epoch range.
---@param period string 'today'|'7d'|'month'|'prev_month'|'custom'
---@param from number|nil
---@param to number|nil
---@return number from, number to, string label
function StatsService:range(period, from, to)
    local current = now()
    if period == 'today' then
        return startOfDay(current), current, 'today'
    elseif period == '7d' then
        return current - 7 * 86400, current, '7d'
    elseif period == 'month' then
        return startOfMonth(current), current, 'month'
    elseif period == 'prev_month' then
        local first = startOfMonth(current)
        local previous = os.date('*t', first - 86400)
        local fromTs = startOfMonth(os.time(previous))
        return fromTs, first - 1, 'prev_month'
    elseif period == 'custom' then
        local fromTs = tonumber(from) or startOfDay(current)
        local toTs = tonumber(to) or current
        if fromTs > toTs then fromTs, toTs = toTs, fromTs end
        return math.max(0, fromTs), toTs, 'custom'
    end
    return startOfDay(current), current, 'today'
end

---@param ts number
---@return string YYYY-MM-DD
local function dayKey(ts)
    return os.date('%Y-%m-%d', ts)
end

---Builds the full statistics report of a dealership for a period.
---@param dealerId number
---@param period string
---@param from number|nil
---@param to number|nil
---@return table report
function StatsService:report(dealerId, period, from, to)
    local fromTs, toTs, label = self:range(period, from, to)
    local contracts = self.contracts.completedInPeriod(dealerId, fromTs, toTs)
    local sales, purchases, revenue, cost, margin, commissions = 0, 0, 0, 0, 0, 0
    local byDay = {}
    local byEmployee = {}
    local byCategory = {}

    local cursor = startOfDay(fromTs)
    while cursor <= toTs do
        byDay[dayKey(cursor)] = { date = dayKey(cursor), sales = 0, purchases = 0, revenue = 0, margin = 0 }
        cursor = cursor + 86400
    end

    for _, contract in ipairs(contracts) do
        local day = dayKey(contract.completedAt or contract.createdAt)
        local bucket = byDay[day]
        if not bucket then
            bucket = { date = day, sales = 0, purchases = 0, revenue = 0, margin = 0 }
            byDay[day] = bucket
        end
        if contract.type == 'dealer_sale' then
            sales = sales + 1
            -- On a consignment the business only earns its share of the price.
            local income = contract.dealerRevenue or contract.price
            revenue = revenue + income
            local itemCost = contract.costBasis or 0
            cost = cost + itemCost
            local saleMargin = income - itemCost
            margin = margin + saleMargin
            commissions = commissions + (contract.commissionAmount or 0)
            bucket.sales = bucket.sales + 1
            bucket.revenue = bucket.revenue + income
            bucket.margin = bucket.margin + saleMargin
            local category = contract.content and contract.content.vehicle and contract.content.vehicle.category or 'other'
            byCategory[category] = (byCategory[category] or 0) + 1
            local employeeKey = contract.employeeIdentifier or 'unknown'
            local entry = byEmployee[employeeKey]
            if not entry then
                entry = { identifier = employeeKey, name = contract.employeeName or employeeKey, sales = 0, purchases = 0, soldAmount = 0, margin = 0, commissions = 0 }
                byEmployee[employeeKey] = entry
            end
            entry.sales = entry.sales + 1
            entry.soldAmount = entry.soldAmount + contract.price
            entry.margin = entry.margin + saleMargin
            entry.commissions = entry.commissions + (contract.commissionAmount or 0)
        elseif contract.type == 'dealer_purchase' then
            purchases = purchases + 1
            bucket.purchases = bucket.purchases + 1
            local employeeKey = contract.employeeIdentifier or 'unknown'
            local entry = byEmployee[employeeKey]
            if not entry then
                entry = { identifier = employeeKey, name = contract.employeeName or employeeKey, sales = 0, purchases = 0, soldAmount = 0, margin = 0, commissions = 0 }
                byEmployee[employeeKey] = entry
            end
            entry.purchases = entry.purchases + 1
        end
    end

    local series = {}
    for date, bucket in pairs(byDay) do
        bucket.date = date
        series[#series + 1] = bucket
    end
    table.sort(series, function(a, b) return a.date < b.date end)

    local employeeList = {}
    for _, entry in pairs(byEmployee) do employeeList[#employeeList + 1] = entry end
    table.sort(employeeList, function(a, b) return a.soldAmount > b.soldAmount end)

    local categoryList = {}
    for category, count in pairs(byCategory) do categoryList[#categoryList + 1] = { category = category, count = count } end
    table.sort(categoryList, function(a, b) return a.count > b.count end)

    local counts = self.inventory.countByStatus(dealerId)
    local active = 0
    for status, total in pairs(counts) do
        if not Rules.INVENTORY_CLOSED[status] then active = active + total end
    end
    local dealer = self.dealers.get(dealerId)
    local balance = dealer and Billing.getBalance(dealer) or 0

    return {
        period = label, from = fromTs, to = toTs,
        summary = {
            sales = sales, purchases = purchases, revenue = revenue, cost = cost, margin = margin,
            commissions = commissions, balance = balance,
            inventory = {
                active = active, available = counts.available or 0, consignment = counts.consignment or 0,
                reserved = counts.reserved or 0, negotiating = counts.negotiating or 0,
                pending_receipt = counts.pending_receipt or 0, sold = counts.sold or 0, withdrawn = counts.withdrawn or 0,
            },
            pendingNegotiations = self.negotiations.countOpenForDealer(dealerId),
        },
        series = series,
        byEmployee = employeeList,
        byCategory = categoryList,
    }
end

---Per-employee statistics including fired employees, with commission totals for the period.
---@param dealerId number
---@param period string
---@param from number|nil
---@param to number|nil
---@return table[]
function StatsService:employees(dealerId, period, from, to)
    local fromTs, toTs = self:range(period, from, to)
    local list = {}
    for _, employee in ipairs(self.staff:listByDealer(dealerId)) do
        local contracts = self.contracts.listForDealer(dealerId, { employeeIdentifier = employee.identifier, status = 'completed', limit = 200 })
        local sales, purchases, soldAmount, margin = 0, 0, 0, 0
        for _, contract in ipairs(contracts) do
            if contract.completedAt and contract.completedAt >= fromTs and contract.completedAt <= toTs then
                if contract.type == 'dealer_sale' then
                    sales = sales + 1
                    soldAmount = soldAmount + contract.price
                    margin = margin + ((contract.dealerRevenue or contract.price) - (contract.costBasis or 0))
                elseif contract.type == 'dealer_purchase' then
                    purchases = purchases + 1
                end
            end
        end
        local commissions = self.finance.commissionTotalsForEmployee(dealerId, employee.identifier, fromTs, toTs)
        list[#list + 1] = {
            id = employee.id, identifier = employee.identifier, name = employee.name, role = employee.role,
            status = employee.status, hiredAt = employee.hiredAt, firedAt = employee.firedAt,
            sales = sales, purchases = purchases, soldAmount = soldAmount, margin = margin,
            commissionsGenerated = commissions.generated, commissionsPaid = commissions.paid, commissionsPending = commissions.pending,
        }
    end
    table.sort(list, function(a, b)
        if a.soldAmount == b.soldAmount then return a.name < b.name end
        return a.soldAmount > b.soldAmount
    end)
    return list
end
