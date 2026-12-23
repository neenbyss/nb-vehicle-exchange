// What a player may read and what an instant purchase charges, with in-memory fakes under fengari.
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { lua, lauxlib, lualib, to_luastring, to_jsstring } from 'fengari';

const PRELUDE = `
Config = {}
function assertEq(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end
`;

async function withLua(files, fn) {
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
    for (const file of files) run(await readFile(file, 'utf8'), file);
    await fn(run);
  } finally {
    lua.lua_close(L);
  }
}

test('vehicle file: only the owner or the staff of the holding dealership can open it', async () => {
  await withLua(['shared/rules.lua', 'server/domain/vehicle_rules.lua', 'server/domain/valuation_rules.lua', 'server/services/vehicle.lua'], (run) => {
    run(`
      local file = { id = 1, ownerType = 'dealer', ownerRef = '7' }
      local service = VehicleService.new({
        vehicles = { getById = function() return file end, eventsFor = function() return {}, 0 end,
          platesFor = function() return {} end, countTransfers = function() return 0 end },
        catalog = { decorateVehicle = function(_, v) return { id = v.id } end },
        valuation = { estimate = function() return {} end },
        negotiations = {}, inventory = {}, audit = {},
      })
      local nobody = function() return false end
      local staff = function(dealerId) return dealerId == 7 end
      assertEq(service:detailForOwner('char:stranger', 1, nobody), nil, 'a stranger cannot read a dealership vehicle')
      assertEq(service:detailForOwner('char:clerk', 1, staff).id, 1, 'staff of the dealership can')

      file = { id = 1, ownerType = 'player', ownerRef = 'char:owner' }
      assertEq(service:detailForOwner('char:owner', 1, nobody).id, 1, 'the owner can')
      assertEq(service:detailForOwner('char:clerk', 1, staff), nil, 'dealership staff cannot read a private vehicle')
    `);
  });
});

test('instant purchase: the quoted amount applies discount, consignment terms and minimum price', async () => {
  await withLua(['shared/rules.lua', 'server/services/auto_sale.lua'], (run) => {
    run(`
      local quote = function(item, autoSale) return AutoSaleService.quoteSale(nil, item, { autoSale = autoSale }) end
      local item = { listedPrice = 100000, minPrice = 0, source = 'purchase' }
      local price, method = quote(item, {})
      assertEq(price, 100000, 'no discount configured')
      assertEq(method, 'bank', 'bank by default')
      price, method = quote(item, { discountPercent = 10, paymentMethods = { 'cash' } })
      assertEq(price, 90000, 'discount applied')
      assertEq(method, 'cash', 'configured method')
      assertEq(quote({ listedPrice = 100000, minPrice = 95000, source = 'purchase' }, { discountPercent = 10 }), 95000, 'never below the minimum')
      local consigned = { listedPrice = 100000, minPrice = 0, source = 'consignment', consignment = { allowDiscount = false } }
      assertEq(quote(consigned, { discountPercent = 10 }), 100000, 'owner did not allow discounts')
    `);
  });
});

const RULE_FILES = ['config/business.lua', 'config/valuation.lua', 'shared/rules.lua', 'server/domain/vehicle_rules.lua', 'server/domain/finance_rules.lua', 'server/domain/dealer_rules.lua', 'server/domain/valuation_rules.lua'];

test('player appraisal: the figure is shown, the pricing formula is not', async () => {
  await withLua(RULE_FILES, (run) => {
    run(`
      local full = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 90, bodyHealth = 90, mileage = 100, mods = {} })
      local shown = ValuationRules.publicView(full)
      assertEq(shown.value, full.value, 'value kept')
      assertEq(shown.confidence, full.confidence, 'confidence kept')
      assertEq(shown.breakdown, nil, 'no formula')
      assertEq(shown.suggestedBuy, nil, 'no dealership buying price')
      assertEq(shown.suggestedSell, nil, 'no dealership selling price')
      assertEq(shown.base, nil, 'no base price')
    `);
  });
});

test('business panel: money and commission rules reach only the positions that manage them', async () => {
  await withLua(RULE_FILES, (run) => {
    run(`
      local function view() return { id = 1, balance = 5000, draft = {}, settings = { commission = { value = 5 }, minPurchasePrice = 100 } } end

      local clerk = DealerRules.redactStaffView(view(), { view_inventory = true })
      assertEq(clerk.balance, nil, 'no balance')
      assertEq(clerk.settings.commission, nil, 'no commission rules')
      assertEq(clerk.draft, nil, 'no creator draft')
      assertEq(clerk.settings.minPurchasePrice, 100, 'the limits the clerk works with stay')

      local owner = DealerRules.redactStaffView(view(), { view_finance = true, edit_settings = true, configure_commissions = true })
      assertEq(owner.balance, 5000, 'finance sees the balance')
      assertEq(owner.settings.commission.value, 5, 'and the commission rules')

      assertEq(DealerRules.seesCost({ sell_vehicles = true }), false, 'a salesperson does not see what was paid')
      assertEq(DealerRules.seesCost({ buy_vehicles = true }), true, 'a buyer does')
    `);
  });
});
