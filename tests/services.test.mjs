// Service-level tests for negotiation approval and impersonation rules, run with fengari and in-memory fakes.
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { lua, lauxlib, lualib, to_luastring, to_jsstring } from 'fengari';

const FILES = [
  'config/business.lua',
  'config/valuation.lua',
  'config/transfer.lua',
  'shared/rules.lua',
  'server/domain/finance_rules.lua',
  'server/domain/negotiation_rules.lua',
  'server/domain/contract_rules.lua',
  'server/domain/dealer_rules.lua',
  'server/domain/vehicle_rules.lua',
  'server/services/contract.lua',
  'server/services/negotiation.lua',
];

const PRELUDE = `
Config = {}
lib = { print = { warn = function() end, error = function() end, info = function() end } }
function assertEq(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end
function assertTrue(value, label)
  if value ~= true then error(string.format('%s: expected true, got %s', tostring(label), tostring(value)), 2) end
end
`;

// Lua stubs: source ids map to identifiers; source 99 is an administrator, not part of any dealership.
const HARNESS = `
Sources = { [1] = 'char:seller', [2] = 'char:buyer', [3] = 'char:clerk', [4] = 'char:manager', [5] = 'char:sales', [99] = 'char:admin' }
Identifiers = { ['char:seller'] = 1, ['char:buyer'] = 2, ['char:clerk'] = 3, ['char:manager'] = 4, ['char:sales'] = 5, ['char:admin'] = 99 }
Framework = {
  getIdentifier = function(src) return Sources[src] end,
  getName = function(src) return Sources[src] and ('Name ' .. Sources[src]) or nil end,
  getSourceFromIdentifier = function(id) return Identifiers[id] end,
}
SafeEvent = { Can = function(src, permission) return src == 99 and permission == 'admin' end }
Notify = { send = function() end }
Billing = { getBalance = function() return 10000000 end }

local rows = {}
local nextId = 100
local function copy(value)
  if type(value) ~= 'table' then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copy(v) end
  return out
end

NegotiationRepo = {
  get = function(id) return rows[id] and copy(rows[id]) or nil end,
  create = function(data)
    local id = nextId; nextId = nextId + 1
    data.id = id; data.createdAt = os.time(); data.status = data.status or 'pending'; data.offers = {}
    rows[id] = copy(data)
    return id
  end,
  update = function(id, fields)
    if not rows[id] then return 0 end
    for k, v in pairs(fields) do rows[id][k] = copy(v) end
    return 1
  end,
  transition = function(id, from, to, extra)
    local row = rows[id]
    if not row then return false end
    local allowed = false
    for _, status in ipairs(from) do if row.status == status then allowed = true end end
    if not allowed then return false end
    row.status = to
    for k, v in pairs(extra or {}) do row[k] = copy(v) end
    return true
  end,
  addOffer = function(id, offer)
    rows[id].offers = rows[id].offers or {}
    table.insert(rows[id].offers, offer)
    return #rows[id].offers
  end,
  offers = function(id) return rows[id] and rows[id].offers or {} end,
  listForPlayer = function() return {} end,
  listForDealer = function() return {} end,
  countOpenForPlayer = function() return 0 end,
  getOpenForVehicle = function() return nil end,
  getOpenForInventory = function() return nil end,
}

local contracts = {}
ContractRepo = {
  get = function(id) return contracts[id] end,
  create = function(data)
    local id = nextId; nextId = nextId + 1
    data.id = id; data.number = 'VE-' .. id; data.signatures = data.signatures or {}
    contracts[id] = copy(data)
    return id
  end,
  setNumber = function(id, number) contracts[id].number = number; return 1 end,
  update = function(id, fields) for k, v in pairs(fields) do contracts[id][k] = copy(v) end; return 1 end,
}

Clerk = { id = 11, dealerId = 7, identifier = 'char:clerk', name = 'Clerk', role = 'buyer', status = 'active', permissions = {} }
Manager = { id = 12, dealerId = 7, identifier = 'char:manager', name = 'Manager', role = 'manager', status = 'active', permissions = {} }
Sales = { id = 13, dealerId = 7, identifier = 'char:sales', name = 'Sales', role = 'seller', status = 'active', permissions = {} }
Dealer = {
  id = 7, name = 'Test Motors', status = 'published',
  settings = {
    sellEnabled = true, buyEnabled = true, requireManagerApproval = true,
    minSalePrice = 0, maxSalePrice = 1000000, minPurchasePrice = 0, maxPurchasePrice = 1000000,
    maxEmployeeDiscountPercent = 5, discountMaxPercent = 30, maxInventory = 30,
  },
}
PlayerVehicle = {
  id = 31, plate = 'PL01VE', model = 'sultan', modelLabel = 'Sultan', ownerType = 'player', ownerRef = 'char:seller',
  ownerName = 'Name char:seller', transferStatus = 'available', registrationStatus = 'active', category = 'sedan',
}
SaleItem = {
  id = 21, dealerId = 7, vehicleId = 32, status = 'available', listedPrice = 100000, minPrice = 50000,
  acquisitionPrice = 60000, source = 'purchase',
}
StockVehicle = {
  id = 32, plate = 'DL02RS', model = 'adder', modelLabel = 'Adder', ownerType = 'dealer', ownerRef = '7',
  transferStatus = 'available', registrationStatus = 'active', category = 'super',
}

local svc = NegotiationService.new({
  negotiations = NegotiationRepo,
  vehicles = {
    getById = function(id)
      if id == 31 then return PlayerVehicle end
      if id == 32 then return StockVehicle end
      return nil
    end,
    lockForDeal = function() return true end,
    unlockFromDeal = function() return 1 end,
  },
  inventory = {
    get = function(id) if id == 21 then return SaleItem end return nil end,
    getActiveByVehicle = function() return nil end,
    transition = function() return true end,
    employeeSpendSince = function() return 0 end,
    countOpen = function() return 0 end,
  },
  dealers = { get = function(id) if id == 7 then return Dealer end return nil end },
  employees = {
    get = function(_, id)
      if id == Clerk.id then return Clerk end
      if id == Manager.id then return Manager end
      if id == Sales.id then return Sales end
      return nil
    end,
    find = function(_, dealerId, identifier)
      if dealerId ~= 7 then return nil end
      if identifier == Clerk.identifier then return Clerk end
      if identifier == Manager.identifier then return Manager end
      if identifier == Sales.identifier then return Sales end
      return nil
    end,
    fromSource = function(_, src)
      local id = Sources[src]
      if id == Clerk.identifier then return Clerk, id end
      if id == Manager.identifier then return Manager, id end
      if id == Sales.identifier then return Sales, id end
      return nil, id
    end,
    listByDealer = function() return { Manager, Clerk, Sales } end,
    require = function(_, employee, permission)
      if not employee then return false, 'not_employee' end
      if employee.status ~= 'active' then return false, 'employee_suspended' end
      if not Rules.dealerCan(employee.role, permission, employee.permissions) then return false, 'forbidden' end
      return true, nil
    end,
  },
  contracts = {
    create = function(_, data) return ContractRepo.create(data) end,
    setNumber = function(_, id, number) return ContractRepo.setNumber(id, number) end,
    update = function(_, id, fields) return ContractRepo.update(id, fields) end,
    get = function(_, id) return ContractRepo.get(id) end,
    supersede = function() return true end,
  },
  catalog = { label = function(_, model) return model end, photo = function() return nil end },
  audit = { log = function() end },
})
local DealerDeps = {
  contracts = ContractRepo, negotiations = NegotiationRepo, catalog = svc.catalog,
  vehicles = svc.vehicles, inventory = svc.inventory, dealers = svc.dealers, employees = svc.employees,
  transfer = {}, audit = svc.audit,
}
svc.contracts = ContractService.new(DealerDeps)
App = svc
`;

async function withService(fn) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const run = (code, chunkName = 'chunk') => {
    const status = lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(chunkName));
    if (status !== lua.LUA_OK) throw new Error(`${chunkName}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
    const result = lua.lua_pcall(L, 0, 0, 0);
    if (result !== lua.LUA_OK) throw new Error(`${chunkName}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
  };
  try {
    run(PRELUDE, 'prelude');
    for (const file of FILES) run(await readFile(file, 'utf8'), file);
    run(HARNESS, 'harness');
    await fn(run);
  } finally {
    lua.lua_close(L);
  }
}

test('contracts: an administrator cannot sign a document in place of a player', async () => {
  await withService((run) => {
    run(`
      App.contracts.employees.getByDealerIdentifier = function() return nil end
      local id = ContractRepo.create({
        type = 'player_sale', status = 'pending_signature', version = 1,
        sellerIdentifier = 'char:seller', sellerName = 'Seller',
        buyerIdentifier = 'char:buyer', buyerName = 'Buyer',
        vehicleId = 32, plate = 'DL02RS', model = 'adder', price = 1000, paymentMethod = 'bank',
        signatures = {}, content = {}, conditions = {},
      })
      local adminRole, adminErr = App.contracts:roleFor(99, ContractRepo.get(id))
      assertEq(adminRole, nil, 'admin has no signing role')
      assertEq(adminErr, 'forbidden', 'admin signing role error')

      local adminSign = App.contracts:sign(99, id)
      assertEq(adminSign.success, false, 'admin cannot sign for the buyer')
      assertEq(adminSign.error, 'forbidden', 'admin signing error')
      assertEq(ContractRepo.get(id).signatures.buyer, nil, 'no buyer signature recorded')

      local buyerSign = App.contracts:sign(2, id)
      assertTrue(buyerSign.success, 'buyer signs normally: ' .. tostring(buyerSign.error))
      assertEq(ContractRepo.get(id).signatures.buyer.identifier, 'char:buyer', 'buyer signature stored')
    `);
  });
});

test('contracts: the transfer runs once both parties have signed', async () => {
  await withService((run) => {
    run(`
      App.contracts.employees.getByDealerIdentifier = function() return nil end
      local completed = 0
      App.contracts.transfer = { complete = function(_, src, id) completed = completed + 1; return { success = true, data = {} } end }
      local id = ContractRepo.create({
        type = 'player_sale', status = 'pending_signature', version = 1,
        sellerIdentifier = 'char:seller', sellerName = 'Seller',
        buyerIdentifier = 'char:buyer', buyerName = 'Buyer',
        vehicleId = 31, plate = 'PL01VE', model = 'sultan', price = 1000, paymentMethod = 'bank',
        signatures = {}, content = {}, conditions = {},
      })
      local first = App.contracts:sign(2, id)
      assertTrue(first.success and first.data.completed == false, 'first signature only waits')
      assertEq(completed, 0, 'no transfer after one signature')
      local second = App.contracts:sign(1, id)
      assertTrue(second.success, 'second signature succeeds: ' .. tostring(second.error))
      assertEq(completed, 1, 'transfer runs after the second signature')
    `);
  });
});

test('negotiation: an administrator cannot act as the dealership side', async () => {
  await withService((run) => {
    run(`
      local created = App:createDealerSale(5, { dealerId = 7, inventoryId = 21, buyerSrc = 2, price = 100000, paymentMethod = 'bank' })
      assertTrue(created.success, 'sales employee creates the offer: ' .. tostring(created.error))
      local id = created.data.negotiationId

      assertEq(App:counter(99, id, 85000, 'admin tries to negotiate').error, 'forbidden', 'admin cannot counter as dealer')
      assertEq(App:accept(99, id).error, 'forbidden', 'admin cannot accept as dealer')
      assertEq(App:reject(99, id).error, 'forbidden', 'admin cannot reject as dealer')
      assertEq(NegotiationRepo.get(id).status, 'pending', 'offer untouched by the administrator')

      local buyerAccept = App:accept(2, id)
      assertTrue(buyerAccept.success, 'buyer accepts the clerk offer: ' .. tostring(buyerAccept.error))
      assertEq(buyerAccept.data.status, 'pending_signature', 'buyer accept creates the document')
    `);
  });
});

test('negotiation: a manager approval is kept when the seller accepts the same price', async () => {
  await withService((run) => {
    run(`
      local created = App:createDealerPurchase(3, { dealerId = 7, vehicleId = 31, price = 50000, note = 'clean' })
      assertTrue(created.success, 'clerk opens the purchase: ' .. tostring(created.error))
      assertTrue(created.data.requiresApproval, 'purchase needs manager approval')
      local id = created.data.negotiationId

      local approved = App:approve(4, id)
      assertTrue(approved.success, 'manager approves while negotiating: ' .. tostring(approved.error))
      local stored = NegotiationRepo.get(id)
      assertTrue(stored.approval.approved, 'approval stored')
      assertEq(stored.approval.approvedPrice, 50000, 'approval records the approved price')
      assertEq(stored.employeeIdentifier, 'char:clerk', 'approval keeps the clerk as responsible employee')

      local sellerAccept = App:accept(1, id)
      assertTrue(sellerAccept.success, 'seller accepts the approved price: ' .. tostring(sellerAccept.error))
      assertEq(sellerAccept.data.status, 'pending_signature', 'no second approval needed')
      assertTrue(sellerAccept.data.contractId ~= nil, 'document created right away')
      local contract = ContractRepo.get(sellerAccept.data.contractId)
      assertEq(contract.employeeIdentifier, 'char:clerk', 'commission stays with the clerk')
    `);
  });
});

test('negotiation: manager approval for an old price is not reused after a counter-offer', async () => {
  await withService((run) => {
    run(`
      local created = App:createDealerPurchase(3, { dealerId = 7, vehicleId = 31, price = 50000 })
      local id = created.data.negotiationId
      assertTrue(App:approve(4, id).success, 'manager approves 50000')

      local counter = App:counter(1, id, 60000, 'higher')
      assertTrue(counter.success, 'seller counters higher: ' .. tostring(counter.error))
      assertEq(NegotiationRepo.get(id).approval.approvedPrice, nil, 'old approval is cleared by the counter')

      local clerkAccept = App:accept(3, id)
      assertTrue(clerkAccept.success, 'clerk accepts the counter: ' .. tostring(clerkAccept.error))
      assertEq(clerkAccept.data.status, 'price_agreed', 'new price waits for approval')
      assertEq(clerkAccept.data.needsApproval, true, 'manager must approve the new price')
      assertEq(tonumber(NegotiationRepo.get(id).contractId) or 0, 0, 'no document before the new approval')
    `);
  });
});

test('contracts: a document whose deal was cancelled cannot be signed later', async () => {
  await withService((run) => {
    run(`
      App.contracts.employees.getByDealerIdentifier = function() return nil end
      local completed = 0
      App.contracts.transfer = { complete = function() completed = completed + 1; return { success = true, data = {} } end }
      local deal = NegotiationRepo.create({ type = 'dealer_sale', status = 'cancelled', buyerIdentifier = 'char:buyer' })
      local id = ContractRepo.create({
        type = 'player_sale', status = 'pending_signature', version = 1, negotiationId = deal,
        sellerIdentifier = 'char:seller', sellerName = 'Seller', buyerIdentifier = 'char:buyer', buyerName = 'Buyer',
        vehicleId = 32, plate = 'DL02RS', model = 'adder', price = 1000, paymentMethod = 'bank',
        signatures = { seller = { identifier = 'char:seller' } }, content = {}, conditions = {},
      })
      local result = App.contracts:sign(2, id)
      assertEq(result.success, false, 'signature refused')
      assertEq(result.error, 'contract_closed', 'error code')
      assertEq(completed, 0, 'no transfer')
    `);
  });
});

test('player tablet: deals handled as dealership staff stay out of the personal list', async () => {
  await withService((run) => {
    run(`
      local created = App:createDealerPurchase(3, { dealerId = 7, vehicleId = 31, price = 50000 })
      assertTrue(created.success, 'clerk opens the purchase: ' .. tostring(created.error))
      local id = created.data.negotiationId
      NegotiationRepo.listForPlayer = function() return { NegotiationRepo.get(id) } end

      assertEq(#App:listForPlayer('char:clerk'), 0, 'the clerk does not see the business deal among their own')
      local mine = App:listForPlayer('char:seller')
      assertEq(#mine, 1, 'the seller keeps it')
      assertEq(mine[1].mySide, 'seller', 'as the seller')
    `);
  });
});

test('business panel: the manager can approve from the dealership list, the clerk cannot', async () => {
  await withService((run) => {
    run(`
      local created = App:createDealerPurchase(3, { dealerId = 7, vehicleId = 31, price = 50000 })
      local id = created.data.negotiationId
      NegotiationRepo.listForDealer = function() return { NegotiationRepo.get(id) } end

      assertEq(App:listForDealer(7, nil, 'char:manager')[1].canApprove, true, 'manager may approve')
      assertEq(App:listForDealer(7, nil, 'char:clerk')[1].canApprove, false, 'clerk may not')
      assertEq(App:listForDealer(7, nil, nil)[1].canApprove, false, 'no viewer, no action')
    `);
  });
});

test('contracts: dealership staff are offered the business signature, once', async () => {
  await withService((run) => {
    run(`
      App.contracts.employees.getByDealerIdentifier = function(_, dealerId, identifier) return App.employees:find(dealerId, identifier) end
      local id = ContractRepo.create({
        type = 'dealer_purchase', status = 'pending_signature', version = 1, dealerId = 7,
        sellerIdentifier = 'char:seller', sellerName = 'Seller', price = 1000, signatures = {}, content = {}, conditions = {},
      })
      local function view(src) return App.contracts:getForViewer(src, id).data end

      local manager = view(4)
      assertEq(manager.myRole, 'dealer', 'staff sign for the business')
      assertEq(manager.canSign, true, 'and are offered the button')
      assertEq(view(5).canSign, false, 'a position that cannot buy is not')
      assertEq(view(1).myRole, 'seller', 'the customer keeps their own role')

      ContractRepo.update(id, { signatures = { dealer = { identifier = 'char:manager', name = 'Manager', signedAt = 1 } } })
      assertEq(view(4).canSign, false, 'the business signs once')
      assertEq(view(1).canSign, true, 'the customer can still sign')
    `);
  });
});

