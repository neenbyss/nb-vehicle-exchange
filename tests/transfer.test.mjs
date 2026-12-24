// Transfer engine scenarios (money, ownership, retries, duplicates, recovery) with in-memory fakes under fengari.
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { lua, lauxlib, lualib, to_luastring, to_jsstring } from 'fengari';

const FILES = [
  'config/transfer.lua',
  'shared/rules.lua',
  'server/domain/contract_rules.lua',
  'server/domain/dealer_rules.lua',
  'server/services/transfer.lua',
  'server/services/auto_sale.lua',
];

const PRELUDE = `
Config = {}
cache = { resource = 'nb-vehicle-exchange' }
lib = { print = { warn = function() end, error = function() end, info = function() end } }
function GetHashKey() return 1 end
World = {}
Distance = {}
function GetAllVehicles() local list = {}; for entity in pairs(World) do list[#list + 1] = entity end; return list end
function GetVehicleNumberPlateText(entity) return World[entity] end
function DeleteEntity(entity) World[entity] = nil end
function GetPlayerPed(src) return src end
local point = setmetatable({}, { __sub = function(a, b) return setmetatable({ d = math.abs(a.x - b.x) }, { __len = function(v) return v.d end }) end })
function GetEntityCoords(entity) return setmetatable({ x = Distance[entity] or 0 }, getmetatable(point)) end
function assertEq(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end
function assertTrue(value, label)
  if value ~= true then error(string.format('%s: expected true, got %s', tostring(label), tostring(value)), 2) end
end
`;

// One player sale: seller owns vehicle 1, both parties are online and have signed.
const HARNESS = `
Config.Transfer.keys = { revokeOld = false, handover = false }
Players = { ['char:seller'] = 1, ['char:buyer'] = 2 }
Bank = { [1] = 0, [2] = 5000 }
Calls = { remove = 0, add = 0 }
FailAddFor = nil
Framework = {
  getSourceFromIdentifier = function(id) return Players[id] end,
  getMoney = function(src) return Bank[src] or 0 end,
  removeMoney = function(src, _, amount)
    Calls.remove = Calls.remove + 1
    if (Bank[src] or 0) < amount then return false end
    Bank[src] = Bank[src] - amount
    return true
  end,
  addMoney = function(src, _, amount)
    Calls.add = Calls.add + 1
    if FailAddFor == src then return false end
    Bank[src] = (Bank[src] or 0) + amount
    return true
  end,
}
Billing = {}
Notify = { send = function() end }
Hooks = {}
PublicEvent = { emit = function() end }
GarageFails = false
Garage = {
  findByPlate = function() return { unitId = 'unit-1' } end,
  transfer = function() return not GarageFails end,
}

Vehicle = { id = 1, plate = 'DL02RS', plateNorm = 'DL02RS', model = 'adder', ownerType = 'player', ownerRef = 'char:seller',
  transferStatus = 'available', registrationStatus = 'active', vehicleRef = 'unit-1' }
Contract = { id = 5, number = 'VE-5', type = 'player_sale', status = 'pending_signature', vehicleId = 1, plate = 'DL02RS',
  model = 'adder', price = 1000, paymentMethod = 'bank', sellerIdentifier = 'char:seller', sellerName = 'Seller',
  buyerIdentifier = 'char:buyer', buyerName = 'Buyer', negotiationId = 9,
  signatures = { seller = { identifier = 'char:seller' }, buyer = { identifier = 'char:buyer' } } }
Ops = {}
Events = {}

local function claim(key, opType, payload)
  if Ops[key] then return Ops[key], false end
  Ops[key] = { key = key, type = opType, status = 'started', step = 'init', payload = payload }
  return Ops[key], true
end

Transfer = TransferService.new({
  contracts = {
    get = function() return Contract end,
    transition = function(_, from, to, extra)
      if Contract.status ~= from then return false end
      Contract.status = to
      for k, v in pairs(extra or {}) do Contract[k] = v end
      return true
    end,
  },
  vehicles = {
    getById = function() return Vehicle end,
    update = function(_, fields) for k, v in pairs(fields) do Vehicle[k] = v end; return 1 end,
    eventExists = function(_, _, kind) return Events[kind] == true end,
    addEvent = function(_, kind) Events[kind] = true end,
  },
  inventory = {}, dealers = {}, finance = {}, catalog = {}, valuation = {},
  negotiations = { getOpenForVehicle = function() return nil end, transition = function() return true end },
  operations = {
    claim = claim,
    update = function(key, fields) for k, v in pairs(fields) do Ops[key][k] = v end; return 1 end,
    get = function(key) return Ops[key] end,
    listByStatus = function() return {} end,
  },
  audit = { log = function() end },
})
`;

async function withTransfer(fn) {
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

test('transfer: a player sale moves the money and the vehicle exactly once', async () => {
  await withTransfer((run) => {
    run(`
      local result = Transfer:complete(2, 5)
      assertTrue(result.success, 'sale completes: ' .. tostring(result.error))
      assertEq(Bank[2], 4000, 'buyer paid')
      assertEq(Bank[1], 1000, 'seller received')
      assertEq(Vehicle.ownerRef, 'char:buyer', 'registry owner updated')
      assertEq(Contract.status, 'completed', 'contract closed')
    `);
  });
});

test('transfer: a repeated or duplicated completion never charges twice', async () => {
  await withTransfer((run) => {
    run(`
      assertTrue(Transfer:complete(2, 5).success, 'first run')
      assertTrue(Transfer:complete(2, 5).success, 'second run returns the stored result')
      assertTrue(Transfer:complete(1, 5).success, 'third run from the other party')
      assertEq(Bank[2], 4000, 'buyer charged once')
      assertEq(Bank[1], 1000, 'seller paid once')
    `);
  });
});

test('transfer: a concurrent completion is rejected while one is in progress', async () => {
  await withTransfer((run) => {
    run(`
      local inner
      local original = Framework.removeMoney
      Framework.removeMoney = function(...)
        inner = Transfer:complete(1, 5)
        return original(...)
      end
      local outer = Transfer:complete(2, 5)
      assertTrue(outer.success, 'outer run completes')
      assertEq(inner.success, false, 'nested run rejected')
      assertEq(inner.error, 'operation_in_progress', 'lock error')
      assertEq(Bank[2], 4000, 'single charge')
    `);
  });
});

test('transfer: a buyer without funds is rejected, and can complete after adding funds', async () => {
  await withTransfer((run) => {
    run(`
      Bank[2] = 100
      local first = Transfer:complete(2, 5)
      assertEq(first.success, false, 'rejected without funds')
      assertEq(first.error, 'insufficient_funds', 'funds error')
      assertEq(Bank[2], 100, 'nothing charged')
      assertEq(Vehicle.ownerRef, 'char:seller', 'vehicle untouched')

      Bank[2] = 5000
      local retry = Transfer:complete(2, 5)
      assertTrue(retry.success, 'retry succeeds once funded: ' .. tostring(retry.error))
      assertEq(Vehicle.ownerRef, 'char:buyer', 'vehicle delivered after retry')
    `);
  });
});

test('transfer: a party that is offline blocks the sale before any money moves', async () => {
  await withTransfer((run) => {
    run(`
      Players['char:seller'] = nil
      local result = Transfer:complete(2, 5)
      assertEq(result.error, 'party_offline', 'offline error')
      assertEq(Calls.remove + Calls.add, 0, 'no money movement attempted')
      Players['char:seller'] = 1
      assertTrue(Transfer:complete(2, 5).success, 'completes when the seller is back')
    `);
  });
});

test('transfer: a vehicle the seller no longer owns cannot be sold', async () => {
  await withTransfer((run) => {
    run(`
      Vehicle.ownerRef = 'char:someone_else'
      local result = Transfer:complete(2, 5)
      assertEq(result.error, 'vehicle_not_owned', 'foreign vehicle rejected')
      assertEq(Bank[2], 5000, 'buyer keeps money')
    `);
  });
});

test('transfer: a vehicle locked by another deal cannot be sold', async () => {
  await withTransfer((run) => {
    run(`
      Vehicle.transferStatus = 'locked'
      Transfer.negotiations.getOpenForVehicle = function() return { id = 77 } end
      local result = Transfer:complete(2, 5)
      assertEq(result.error, 'vehicle_in_deal', 'locked by someone else')
    `);
  });
});

test('transfer: a failed ownership step refunds the buyer and keeps the vehicle with the seller', async () => {
  await withTransfer((run) => {
    run(`
      GarageFails = true
      Garage.deliver = function() return false, nil, 'garage_unavailable' end
      local result = Transfer:complete(2, 5)
      assertEq(result.success, false, 'sale fails')
      assertEq(Bank[2], 5000, 'buyer refunded')
      assertEq(Bank[1], 0, 'seller returned the money')
      assertEq(Vehicle.ownerRef, 'char:seller', 'ownership unchanged')
      assertEq(Contract.status, 'pending_signature', 'contract still pending')
    `);
  });
});

test('transfer: a failed payout refunds the buyer, and a failed refund is reported instead of hidden', async () => {
  await withTransfer((run) => {
    run(`
      FailAddFor = 1
      local refunded = Transfer:complete(2, 5)
      assertEq(refunded.error, 'payment_failed', 'payout failure with a working refund')
      assertEq(Bank[2], 5000, 'buyer made whole')
    `);
  });
  await withTransfer((run) => {
    run(`
      local original = Framework.addMoney
      Framework.addMoney = function() return false end
      local result = Transfer:complete(2, 5)
      assertEq(result.error, 'reversal_failed', 'refund failure surfaces for review')
      assertEq(Ops['contract:5:complete'].status, 'failed', 'operation kept for administration')
      Framework.addMoney = original
      local again = Transfer:complete(2, 5)
      assertEq(again.error, 'reversal_failed', 'not retried automatically while money is unaccounted for')
    `);
  });
});

test('transfer: an interrupted operation is resumed without charging again', async () => {
  await withTransfer((run) => {
    run(`
      -- The restart happened after payment and ownership but before the inventory step.
      Bank[2], Bank[1] = 4000, 1000
      Vehicle.ownerRef = 'char:buyer'
      Ops['contract:5:complete'] = {
        key = 'contract:5:complete', status = 'started', step = 'inventory',
        payload = { contractId = 5, moved = { kind = 'player_sale', method = 'bank' } },
      }
      local result = Transfer:complete(0, 5)
      assertTrue(result.success, 'resumed: ' .. tostring(result.error))
      assertEq(Bank[2], 4000, 'no second charge')
      assertEq(Contract.status, 'completed', 'contract closed')
    `);
  });
});

test('transfer: a payment cut off midway is never charged again, by recovery or by a retry', async () => {
  await withTransfer((run) => {
    run(`
      -- The charge landed and the resource stopped before the ledger could record it.
      Bank[2] = 4000
      Ops['contract:5:complete'] = {
        key = 'contract:5:complete', status = 'started', step = 'money', error = '', payload = { contractId = 5 },
      }
      Transfer.operations.listByStatus = function() return { Ops['contract:5:complete'] } end
      local recovered, failed = Transfer:recover()
      assertEq(recovered, 0, 'nothing recovered')
      assertEq(failed, 1, 'left for review')
      assertEq(Ops['contract:5:complete'].error, 'money_unverified', 'honest outcome')
      assertTrue(TransferService.needsManualReview(Ops['contract:5:complete']), 'administration cannot retry it')
      assertEq(Transfer:complete(2, 5).error, 'money_unverified', 'a new attempt is refused')
      assertEq(Bank[2], 4000, 'no second charge')
    `);
  });
});

test('transfer: a retry after a refunded delivery validates the vehicle again', async () => {
  await withTransfer((run) => {
    run(`
      GarageFails = true
      Garage.deliver = function() return false, nil, 'garage_unavailable' end
      assertEq(Transfer:complete(2, 5).success, false, 'delivery fails')
      assertEq(Bank[2], 5000, 'refunded')

      -- Before the administrator retries, the seller no longer owns the vehicle.
      Vehicle.ownerRef = 'char:someone_else'
      local delivered = 0
      GarageFails = false
      Garage.deliver = function() delivered = delivered + 1; return true, 'unit-2' end
      Ops['contract:5:complete'].status = 'started'
      local retry = Transfer:complete(2, 5)
      assertEq(retry.error, 'vehicle_not_owned', 'stale deal rejected')
      assertEq(Bank[2], 5000, 'nothing charged')
      assertEq(delivered, 0, 'no second copy of the vehicle')
    `);
  });
});

test('instant deal: a failure that moved nothing closes the document, one that did stays for review', async () => {
  await withTransfer((run) => {
    run(`

      local cancelled = 0
      local service = setmetatable({
        transfer = Transfer,
        contracts = {
          createForNegotiation = function() return Contract end,
          cancel = function() cancelled = cancelled + 1; Contract.status = 'cancelled' end,
        },
        negotiationRepo = { transition = function() return true end, get = function() return {} end },
        db = { contract = { update = function() end } },
        audit = { log = function() end },
      }, AutoSaleService)

      Bank[2] = 100
      local broke = service:completeInstant(2, {}, 9, Contract.signatures, 'auto_sale', function() return {} end)
      assertEq(broke.error, 'insufficient_funds', 'rejected')
      assertEq(cancelled, 1, 'document closed')
      assertEq(Ops['contract:5:complete'].status, 'discarded', 'not queued for review')
      Bank[2] = 5000
      assertEq(Transfer:complete(0, 5).error, 'contract_closed', 'cannot be completed later')
      assertEq(Bank[2], 5000, 'never charged')

      Ops = {}
      Contract.status = 'pending_signature'
      FailAddFor = 1
      local reversed = service:completeInstant(2, {}, 9, Contract.signatures, 'auto_sale', function() return {} end)
      assertEq(reversed.error, 'payment_failed', 'money went out and came back')
      assertEq(cancelled, 1, 'document kept')
      assertEq(Ops['contract:5:complete'].status, 'failed', 'kept for administration')
    `);
  });
});

test('transfer: the seller loses the vehicle that is standing in the world', async () => {
  await withTransfer((run) => {
    run(`
      World = { [70] = 'DL02RS ', [71] = 'OTHER' }
      assertTrue(Transfer:complete(2, 5).success, 'sale completes')
      assertEq(World[70], nil, 'sold vehicle removed')
      assertEq(World[71], 'OTHER', 'other vehicles stay')
    `);
  });
});

test('transfer: requireNearVehicle blocks a sale before any money moves', async () => {
  await withTransfer((run) => {
    run(`
      Config.Transfer.requireNearVehicle = true
      World = { [70] = 'DL02RS' }
      Distance[70] = 500
      local result = Transfer:complete(2, 5)
      assertEq(result.error, 'vehicle_not_nearby', 'far from the vehicle')
      assertEq(Bank[2], 5000, 'nobody is charged')
      Distance[70] = 5
      assertTrue(Transfer:complete(2, 5).success, 'completes next to it')
    `);
  });
});
