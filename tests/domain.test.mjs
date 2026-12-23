import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { lua, lauxlib, lualib, to_luastring, to_jsstring } from 'fengari';

const FILES = [
  'config/business.lua',
  'config/valuation.lua',
  'config/transfer.lua',
  'shared/rules.lua',
  'server/domain/finance_rules.lua',
  'server/domain/valuation_rules.lua',
  'server/domain/negotiation_rules.lua',
  'server/domain/contract_rules.lua',
  'server/domain/dealer_rules.lua',
  'server/domain/vehicle_rules.lua',
];

const PRELUDE = `
Config = {}
function assertEq(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end
function assertTrue(value, label)
  if value ~= true then error(string.format('%s: expected true, got %s', tostring(label), tostring(value)), 2) end
end
function assertNear(actual, expected, label)
  if math.abs((tonumber(actual) or 0) - expected) > 0.001 then
    error(string.format('%s: expected %s, got %s', tostring(label), tostring(expected), tostring(actual)), 2)
  end
end
function contains(list, value)
  for _, item in ipairs(list or {}) do if item == value then return true end end
  return false
end
`;

async function withLua(fn) {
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
    await fn(run);
  } finally {
    lua.lua_close(L);
  }
}

test('plate normalization and money validation', async () => {
  await withLua((run) => {
    run(`
      assertEq(Rules.normalizePlate('ab 12-cd'), 'AB12CD', 'normalize strips separators')
      assertEq(Rules.normalizePlate('  xyz 999  '), 'XYZ999', 'normalize trims')
      assertEq(Rules.normalizePlate(nil), '', 'normalize nil')
      assertEq(Rules.displayPlate('  ab 12  '), 'AB 12', 'display keeps spaces')
      assertTrue(Rules.validPlate('AB12CD'), 'valid plate')
      assertEq(Rules.validPlate('A'), false, 'too short')
      assertEq(Rules.validPlate('ABCDEFGHI'), false, 'too long after normalization')
      assertTrue(Rules.isMoney(1000), 'integer money')
      assertEq(Rules.isMoney(10.5), false, 'fractional money rejected')
      assertEq(Rules.isMoney(-1), false, 'negative rejected')
      assertEq(Rules.isMoney('100'), false, 'string rejected')
      assertEq(Rules.categoryFromClass(7), 'super', 'class 7')
      assertEq(Rules.categoryFromClass(99), 'other', 'unknown class')
      assertEq(Rules.conditionBucket(90), 'excellent', 'excellent')
      assertEq(Rules.conditionBucket(50), 'fair', 'fair')
      assertEq(Rules.conditionBucket(nil), 'unknown', 'unknown')
    `, 'rules');
  });
});

test('dealership permissions: owner, role defaults and overrides', async () => {
  await withLua((run) => {
    run(`
      assertTrue(Rules.dealerCan('owner', 'withdraw_funds', nil), 'owner has every permission')
      assertTrue(Rules.dealerCan('seller', 'sell_vehicles', nil), 'seller default')
      assertEq(Rules.dealerCan('seller', 'buy_vehicles', nil), false, 'seller cannot buy')
      assertTrue(Rules.dealerCan('seller', 'buy_vehicles', { buy_vehicles = true }), 'override grants')
      assertEq(Rules.dealerCan('manager', 'edit_settings', { edit_settings = false }), false, 'override denies')
      assertEq(Rules.dealerCan('receptionist', 'view_finance', nil), false, 'receptionist no finance')
      assertTrue(Rules.dealerCan('manager', 'fire_employees', nil), 'manager fires')
    `, 'permissions');
  });
});

test('commission: sale percent, fixed, margin percent and no-margin rule', async () => {
  await withLua((run) => {
    run(`
      local sale = { type = 'sale_percent', value = 5, pending = false }
      local r = FinanceRules.saleCommission(sale, { price = 100000, acquisitionCost = 80000 })
      assertEq(r.amount, 5000, '5 percent of sale')
      assertEq(r.ruleType, 'sale_percent', 'rule type')
      assertEq(r.pending, false, 'auto')

      local fixed = FinanceRules.saleCommission({ type = 'fixed', value = 2500 }, { price = 100000 })
      assertEq(fixed.amount, 2500, 'fixed amount')

      local margin = FinanceRules.saleCommission({ type = 'margin_percent', value = 10 }, { price = 100000, acquisitionCost = 80000 })
      assertEq(margin.amount, 2000, '10 percent of margin')
      assertEq(margin.margin, 20000, 'margin value')

      local negative = FinanceRules.saleCommission({ type = 'margin_percent', value = 10, negativeMargin = { type = 'none', value = 0 } }, { price = 90000, acquisitionCost = 100000 })
      assertEq(negative.amount, 0, 'no commission without margin')

      local negativeFixed = FinanceRules.saleCommission({ type = 'margin_percent', value = 10, negativeMargin = { type = 'fixed', value = 500 } }, { price = 90000, acquisitionCost = 100000 })
      assertEq(negativeFixed.amount, 500, 'configured fallback on negative margin')

      local negativePct = FinanceRules.saleCommission({ type = 'margin_percent', value = 10, negativeMargin = { type = 'percent_of_price', value = 2 } }, { price = 90000, acquisitionCost = 100000 })
      assertEq(negativePct.amount, 1800, 'percent of price fallback')

      local capped = FinanceRules.saleCommission({ type = 'fixed', value = 999999 }, { price = 1000 })
      assertEq(capped.amount, 1000, 'commission never exceeds price')

      local override = FinanceRules.saleCommission({
        type = 'sale_percent', value = 5,
        employeeOverrides = { ['EMP1'] = { type = 'sale_percent', value = 8 } },
      }, { price = 100000, employeeIdentifier = 'EMP1' })
      assertEq(override.amount, 8000, 'employee override')

      local pending = FinanceRules.saleCommission({ type = 'sale_percent', value = 5, pending = true }, { price = 100000 })
      assertEq(pending.pending, true, 'pending commission')

      local purchase = FinanceRules.purchaseCommission({ purchase = { type = 'fixed', value = 300 } }, { price = 50000 })
      assertEq(purchase.amount, 300, 'purchase commission')
      local noPurchase = FinanceRules.purchaseCommission({ type = 'sale_percent', value = 5 }, { price = 50000 })
      assertEq(noPurchase.amount, 0, 'no purchase rule by default')
    `, 'commission');
  });
});

test('consignment split and rule validation', async () => {
  await withLua((run) => {
    run(`
      local split = FinanceRules.consignmentSplit(120000, 10)
      assertEq(split.owner, 108000, 'owner receives 90 percent')
      assertEq(split.dealer, 12000, 'dealer receives 10 percent')
      assertEq(split.total, 120000, 'total kept')
      local zero = FinanceRules.consignmentSplit(100000, 0)
      assertEq(zero.owner, 100000, 'zero commission')
      local full = FinanceRules.consignmentSplit(100000, 150)
      assertEq(full.dealer, 100000, 'commission clamped to 100 percent')
      assertEq(full.owner, 0, 'owner gets nothing at 100 percent')

      assertTrue((FinanceRules.validateRule({ type = 'sale_percent', value = 5 })), 'valid rule')
      assertEq((FinanceRules.validateRule({ type = 'sale_percent', value = 150 })), false, 'percent over 100')
      assertEq((FinanceRules.validateRule({ type = 'weird', value = 1 })), false, 'unknown type')
      assertEq((FinanceRules.validateRule({ type = 'fixed', value = -5 })), false, 'negative value')
      assertTrue((FinanceRules.validateCommission({ type = 'margin_percent', value = 10, purchase = { type = 'fixed', value = 100 }, employeeOverrides = { ['A'] = { type = 'fixed', value = 10 } }, negativeMargin = { type = 'fixed', value = 0 } })), 'valid commission')
      assertEq((FinanceRules.validateCommission({ type = 'margin_percent', value = 10, negativeMargin = { type = 'bad' } })), false, 'bad fallback')
    `, 'consignment');
  });
});

test('valuation: reference, category, condition, mileage, capped mods and limitations', async () => {
  await withLua((run) => {
    run(`
      Config.Valuation.referencePrices['adder'] = 100000
      Config.Valuation.models['adder'] = { label = 'Truffade Adder', category = 'super' }
      local full = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = {} })
      assertEq(full.value, 125000, 'super multiplier 1.25 on 100000')
      assertEq(#full.limitations, 0, 'no limitations with full data')
      assertEq(full.confidence, 1, 'full confidence')
      assertEq(full.isEstimate, true, 'marked as estimate')

      local missing = ValuationRules.estimate({ model = 'adder' })
      assertTrue(contains(missing.limitations, 'missing_category'), 'missing category reported')
      assertTrue(contains(missing.limitations, 'missing_mileage'), 'missing mileage reported')
      assertTrue(contains(missing.limitations, 'missing_engine_health'), 'missing engine reported')
      assertTrue(contains(missing.limitations, 'missing_body_health'), 'missing body reported')
      assertTrue(contains(missing.limitations, 'missing_mods'), 'missing mods reported')
      assertTrue(missing.confidence < 1, 'confidence lowered')

      local poor = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 0, bodyHealth = 0, mileage = 0, mods = {} })
      assertEq(poor.value, 0, 'zero condition worth nothing')
      local damaged = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 50, bodyHealth = 100, mileage = 0, mods = {} })
      assertTrue(damaged.value < full.value, 'damage lowers value')

      local highKm = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 10000000, mods = {} })
      assertNear(highKm.breakdown.mileagePenalty, 0.35, 'mileage penalty capped at 35 percent')
      assertEq(highKm.value, 81250, 'capped mileage penalty applied')

      local manyMods = {}
      for i = 1, 30 do manyMods['k' .. i] = 1 end
      for _, name in ipairs(Config.Valuation.mods.counted) do manyMods[name] = 1 end
      local tuned = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = manyMods })
      assertNear(tuned.breakdown.modsBonusPercent, 12.0, 'only counted modifications add value')
      assertEq(tuned.value, 140000, 'mods bonus applied')

      local cappedConfig = {}
      for i = 1, 20 do cappedConfig['m' .. i] = 1 end
      Config.Valuation.mods.counted = {}
      for i = 1, 20 do Config.Valuation.mods.counted[i] = 'm' .. i end
      local cappedMods = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = cappedConfig })
      assertNear(cappedMods.breakdown.modsBonusPercent, 25.0, 'mods capped at 25 percent')
      assertEq(cappedMods.value, 156250, 'mods bonus capped')
      Config.Valuation.mods.counted = { 'engine', 'transmission', 'brakes', 'suspension', 'turbo', 'armor', 'wheels', 'body' }

      local dealer = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = {} }, { factor = 80, modCapPercent = 10 })
      assertEq(dealer.value, 100000, 'dealer factor 80 percent')

      local unknown = ValuationRules.estimate({ model = 'unknownmodel', class = 1, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = {} })
      assertEq(unknown.value, 25000, 'base price for unknown model')
    `, 'valuation');
  });
});

test('negotiation transitions: counter, accept, reject, cancel, limits', async () => {
  await withLua((run) => {
    run(`
      local n = { type = 'player_sale', status = 'pending', currentPrice = 100000, lastActorSide = 'seller' }
      assertEq(NegotiationRules.canAct(n, 'seller'), false, 'author waits for the counterpart')
      assertEq(NegotiationRules.canAct(n, 'buyer'), true, 'counterpart can act')
      local counter = NegotiationRules.counter(n, 'buyer', 85000)
      assertTrue(counter.ok, 'buyer counter accepted')
      assertEq(counter.status, 'negotiating', 'status negotiating')
      assertEq(counter.currentPrice, 85000, 'new price')
      assertEq(counter.lastActorSide, 'buyer', 'last actor buyer')

      local afterCounter = { type = 'player_sale', status = counter.status, currentPrice = counter.currentPrice, lastActorSide = counter.lastActorSide }
      local again = NegotiationRules.counter(afterCounter, 'seller', 95000)
      assertTrue(again.ok, 'seller counter accepted')
      assertEq(again.currentPrice, 95000, 'seller counter price')
      assertEq(again.error, nil, 'no error')

      local badAmount = NegotiationRules.counter(n, 'buyer', -5)
      assertEq(badAmount.ok, false, 'negative rejected')
      assertEq(badAmount.error, 'invalid_amount', 'invalid amount error')

      local wrongSide = NegotiationRules.counter(n, 'intruder', 10)
      assertEq(wrongSide.error, 'forbidden', 'non participant')

      local accept = NegotiationRules.accept(n, 'buyer')
      assertTrue(accept.ok, 'accept works')
      assertEq(accept.status, 'price_agreed', 'price agreed')
      assertEq(accept.currentPrice, 100000, 'agreed price is the last offer')

      local acceptByAuthor = NegotiationRules.accept(n, 'seller')
      assertEq(acceptByAuthor.error, 'not_your_turn', 'author cannot accept own offer')

      local pendingSig = { type = 'player_sale', status = 'pending_signature', currentPrice = 1000, lastActorSide = 'buyer' }
      assertEq(NegotiationRules.counter(pendingSig, 'seller', 900).error, 'pending_signature', 'counter blocked while signing')
      assertEq(NegotiationRules.counter(pendingSig, 'seller', 900).ok, false, 'no transition while signing')

      local closed = { type = 'player_sale', status = 'completed', currentPrice = 1000 }
      assertEq(NegotiationRules.counter(closed, 'buyer', 900).error, 'negotiation_closed', 'closed negotiation')
      assertEq(NegotiationRules.reject(closed, 'buyer').ok, false, 'cannot reject closed')

      local dealerPurchase = { type = 'dealer_purchase', status = 'pending', currentPrice = 85000, lastActorSide = 'dealer' }
      assertEq(NegotiationRules.canAct(dealerPurchase, 'seller'), true, 'player can answer dealer offer')
      assertEq(NegotiationRules.canAct(dealerPurchase, 'dealer'), false, 'dealer waits')
      local rejected = NegotiationRules.reject(dealerPurchase, 'seller')
      assertEq(rejected.status, 'rejected', 'rejected')

      local dealerSale = { type = 'dealer_sale', status = 'negotiating', currentPrice = 50000, lastActorSide = 'buyer' }
      assertEq(NegotiationRules.canAct(dealerSale, 'dealer'), true, 'dealer answers client counter')
      assertEq(NegotiationRules.cancel(dealerSale, 'buyer').status, 'cancelled', 'buyer cancels')

      assertTrue((NegotiationRules.withinLimits({ minPrice = 1000, maxPrice = 5000 }, 3000)), 'within limits')
      assertEq((NegotiationRules.withinLimits({ minPrice = 1000 }, 500)), false, 'below min')
      assertEq((NegotiationRules.withinLimits({ maxPrice = 5000 }, 6000)), false, 'above max')
      assertEq((NegotiationRules.withinLimits({ employeeLimit = 1000 }, 1500)), false, 'above employee limit')

      local consignment = { type = 'consignment', status = 'pending_signature' }
      assertEq(NegotiationRules.canAct(consignment, 'dealer'), false, 'no counter while signing consignment')
      assertTrue(Rules.isOpenNegotiation('pending_signature'), 'pending signature is open')
      assertEq(Rules.effectiveNegotiationStatus({ status = 'negotiating', expiresAt = 10 }, 100), 'expired', 'expired effective status')
      assertEq(Rules.effectiveNegotiationStatus({ status = 'pending_signature', expiresAt = 10 }, 100), 'pending_signature', 'signature phase keeps status')
    `, 'negotiation');
  });
});

test('contracts: numbering, roles, signatures and expiry', async () => {
  await withLua((run) => {
    run(`
      assertEq(ContractRules.number(12, 2026), 'VE-2026-000012', 'document number')
      assertEq(#ContractRules.requiredSignatures('player_sale'), 2, 'two signatures')
      assertEq(ContractRules.roleForSide('player_sale', 'seller'), 'seller', 'seller role')
      assertEq(ContractRules.roleForSide('dealer_purchase', 'dealer'), 'dealer', 'dealer role')
      assertEq(ContractRules.roleForSide('consignment', 'seller'), 'owner', 'consignment owner role')
      assertEq(ContractRules.roleForSide('dealer_sale', 'seller'), nil, 'dealer sale has no seller side')

      local c = { type = 'player_sale', status = 'pending_signature', signatures = {} }
      assertEq(ContractRules.isComplete(c), false, 'empty contract incomplete')
      c.signatures = ContractRules.withSignature(c.signatures, 'seller', { identifier = 'S1', name = 'Seller', signedAt = 10 })
      assertEq(ContractRules.isComplete(c), false, 'one signature incomplete')
      c.signatures = ContractRules.withSignature(c.signatures, 'buyer', { identifier = 'B1', name = 'Buyer', signedAt = 20 })
      assertTrue(ContractRules.isComplete(c), 'both signatures complete')
      assertEq(#ContractRules.signatureList(c), 2, 'signature list')

      local reset = ContractRules.resetSignatures(c.signatures, { 'seller' })
      assertTrue(reset.seller ~= nil, 'kept role remains')
      assertEq(reset.buyer, nil, 'changed conditions invalidate the other acceptance')

      local expired = { type = 'player_sale', status = 'pending_signature', expiresAt = 1 }
      local expiredOk, expiredErr = ContractRules.canSign(expired)
      assertEq(expiredOk, false, 'expired contract cannot be signed')
      assertEq(expiredErr, 'contract_expired', 'expired contract error')
      local completed = { type = 'player_sale', status = 'completed' }
      local completedOk, completedErr = ContractRules.canSign(completed)
      assertEq(completedOk, false, 'completed contract cannot be signed')
      assertEq(completedErr, 'contract_closed', 'completed contract error')

      local snapshot = ContractRules.buildSnapshot({
        number = 'VE-2026-000001', type = 'player_sale', issuedAt = 100,
        seller = { identifier = 'S1', name = 'Seller' }, buyer = { identifier = 'B1', name = 'Buyer' },
        vehicle = { id = 5, plate = 'AB12CD', model = 'adder', modelLabel = 'Adder' },
        price = 100000, paymentMethod = 'bank',
      })
      assertEq(snapshot.vehicle.plate, 'AB12CD', 'snapshot keeps the vehicle')
      assertEq(snapshot.price, 100000, 'snapshot keeps the price')
      assertEq(snapshot.seller.name, 'Seller', 'snapshot keeps the seller')
    `, 'contracts');
  });
});

test('dealership rules: settings, schedule, purchase and sale checks', async () => {
  await withLua((run) => {
    run(`
      local settings = DealerRules.settings({ maxInventory = 9999, minPurchasePrice = 500, maxPurchasePrice = 100, discountMaxPercent = 200 })
      assertEq(settings.maxInventory, 500, 'max inventory clamped')
      assertEq(settings.maxPurchasePrice, 500, 'max cannot be lower than min')
      assertEq(settings.discountMaxPercent, 100, 'discount clamped')
      assertEq(settings.commission.type, 'sale_percent', 'default commission merged')

      local strict = DealerRules.settings({ categories = { 'sports', 'super' }, minPurchasePrice = 1000, maxPurchasePrice = 100000, maxInventory = 2, minCondition = 40, allowDamagedVehicles = false, maxEmployeePurchase = 50000, approvalThreshold = 80000 })
      assertTrue(DealerRules.acceptsCategory(strict, 'super'), 'accepted category')
      assertEq(DealerRules.acceptsCategory(strict, 'van'), false, 'rejected category')
      assertTrue(DealerRules.acceptsCategory(DealerRules.settings({}), 'anything'), 'empty list accepts all')

      assertTrue(DealerRules.isOpenAt(DealerRules.settings({ schedule = { enabled = true, openHour = 9, closeHour = 20 } }), 10), 'open in range')
      assertEq(DealerRules.isOpenAt(DealerRules.settings({ schedule = { enabled = true, openHour = 9, closeHour = 20 } }), 22), false, 'closed at night')
      assertTrue(DealerRules.isOpenAt(DealerRules.settings({ schedule = { enabled = true, openHour = 22, closeHour = 4 } }), 1), 'overnight open')
      assertTrue(DealerRules.isOpenAt(DealerRules.settings({}), 3), 'schedule disabled is always open')

      local auto = DealerRules.settings({ autoSaleEnabled = true, autoSale = { fromHour = 8, toHour = 18 } })
      assertTrue(DealerRules.autoSaleAvailable(auto, 9), 'auto sale inside hours')
      assertEq(DealerRules.autoSaleAvailable(auto, 20), false, 'auto sale outside hours')
      assertEq(DealerRules.autoSaleAvailable(DealerRules.settings({}), 9), false, 'auto sale disabled')

      local vehicle = { category = 'super', engineHealth = 90, bodyHealth = 85, registrationStatus = 'active' }
      local ok = DealerRules.checkPurchase(strict, vehicle, 40000, { inventoryCount = 0, balance = 100000 })
      assertTrue(ok.ok, 'purchase allowed')
      assertEq(ok.requiresApproval, false, 'no approval needed')
      assertEq(DealerRules.checkPurchase(strict, vehicle, 100, { inventoryCount = 0 }).error, 'below_min_price', 'below min')
      assertEq(DealerRules.checkPurchase(strict, vehicle, 400000, { inventoryCount = 0 }).error, 'above_max_price', 'above max')
      assertEq(DealerRules.checkPurchase(strict, { category = 'van', engineHealth = 90, bodyHealth = 90 }, 40000, { inventoryCount = 0 }).error, 'category_not_accepted', 'category rejected')
      assertEq(DealerRules.checkPurchase(strict, vehicle, 40000, { inventoryCount = 2 }).error, 'inventory_full', 'inventory full')
      assertEq(DealerRules.checkPurchase(strict, { category = 'super', engineHealth = 10, bodyHealth = 90 }, 40000, { inventoryCount = 0 }).error, 'vehicle_damaged', 'damaged rejected')
      assertEq(DealerRules.checkPurchase(strict, { category = 'super', engineHealth = 90, bodyHealth = 90, registrationStatus = 'pending' }, 40000, { inventoryCount = 0 }).error, 'documents_pending', 'documents pending')
      assertEq(DealerRules.checkPurchase(strict, vehicle, 40000, { inventoryCount = 0, balance = 1000 }).error, 'insufficient_funds', 'no funds')
      local expensive = DealerRules.checkPurchase(strict, vehicle, 90000, { inventoryCount = 0, balance = 500000 })
      assertEq(expensive.requiresApproval, true, 'approval above threshold')
      local employeeLimit = DealerRules.checkPurchase(DealerRules.settings({ maxEmployeePurchase = 10000 }), vehicle, 20000, { inventoryCount = 0, balance = 500000 })
      assertEq(employeeLimit.requiresApproval, true, 'approval above employee limit')
      local approvalSetting = DealerRules.checkPurchase(DealerRules.settings({ requireManagerApproval = true }), vehicle, 20000, { inventoryCount = 0, balance = 500000 })
      assertEq(approvalSetting.requiresApproval, true, 'approval required by setting')
      assertEq(DealerRules.checkPurchase(DealerRules.settings({ buyEnabled = false }), vehicle, 20000, { inventoryCount = 0 }).error, 'purchases_disabled', 'purchases disabled')

      local saleSettings = DealerRules.settings({ maxEmployeeDiscountPercent = 10, discountMaxPercent = 20, minSalePrice = 1000, maxSalePrice = 500000 })
      local item = { listedPrice = 100000, minPrice = 85000 }
      local plain = DealerRules.checkSale(saleSettings, item, 100000, {})
      assertTrue(plain.ok, 'full price sale')
      assertEq(plain.discountPercent, 0, 'no discount')
      local allowed = DealerRules.checkSale(saleSettings, item, 95000, { canDiscount = true })
      assertTrue(allowed.ok, 'small discount allowed')
      assertEq(allowed.requiresApproval, false, 'no approval for small discount')
      local needsApproval = DealerRules.checkSale(saleSettings, item, 85000, { canDiscount = true })
      assertEq(needsApproval.ok, false, 'large discount needs approval')
      assertEq(needsApproval.error, 'needs_approval', 'needs approval error')
      local manager = DealerRules.checkSale(saleSettings, item, 85000, { canDiscount = true, canApprove = true })
      assertTrue(manager.ok, 'manager approves discount')
      assertEq(manager.requiresApproval, true, 'manager approval recorded')
      local low = { listedPrice = 100000, minPrice = 70000 }
      assertEq(DealerRules.checkSale(saleSettings, low, 65000, { canDiscount = true, canApprove = true }).error, 'below_min_price', 'below minimum price')
      local wide = { listedPrice = 100000, minPrice = 60000 }
      assertEq(DealerRules.checkSale(saleSettings, wide, 70000, { canDiscount = true, canApprove = true }).error, 'discount_too_high', 'above max discount')
      assertEq(DealerRules.checkSale(saleSettings, item, 95000, {}).error, 'forbidden', 'employee without discount permission')
      assertEq(DealerRules.checkSale(DealerRules.settings({ sellEnabled = false }), item, 100000, {}).error, 'sales_disabled', 'sales disabled')
    `, 'dealer');
  });
});

test('dealership profile: brand color and logo are normalized and unsafe values rejected', async () => {
  await withLua((run) => {
    run(`
      assertEq(DealerRules.normalizeAccent('#8B6CFF'), '#8b6cff', 'hex lowercased')
      assertEq(DealerRules.normalizeAccent(' #abc '), '#aabbcc', 'short hex expanded')
      assertEq(DealerRules.normalizeAccent(''), '', 'empty means no accent')
      assertEq(DealerRules.normalizeAccent(nil), '', 'nil means no accent')
      assertEq(DealerRules.normalizeAccent('red'), nil, 'named color rejected')
      assertEq(DealerRules.normalizeAccent('#12345'), nil, 'five digits rejected')
      assertEq(DealerRules.normalizeAccent('#8b6cff;x'), nil, 'css injection rejected')
      assertEq(DealerRules.normalizeAccent(42), nil, 'non string rejected')

      assertEq(DealerRules.normalizeLogo(''), '', 'empty logo')
      assertEq(DealerRules.normalizeLogo(' https://cdn.example.com/a.png '), 'https://cdn.example.com/a.png', 'https accepted and trimmed')
      assertEq(DealerRules.normalizeLogo('nui://res/logo.png'), 'nui://res/logo.png', 'nui accepted')
      assertEq(DealerRules.normalizeLogo('http://cdn.example.com/a.png'), nil, 'plain http rejected')
      assertEq(DealerRules.normalizeLogo('javascript:alert(1)'), nil, 'script scheme rejected')
      assertEq(DealerRules.normalizeLogo('https://x.com/a b.png'), nil, 'whitespace rejected')
      assertEq(DealerRules.normalizeLogo('https://x.com/a".png'), nil, 'quote rejected')
      assertEq(DealerRules.normalizeLogo('https://' .. string.rep('a', 260)), nil, 'too long rejected')

      local ok, err = DealerRules.validateProfile({ name = 'Oscar', accent = 'blue' })
      assertEq(ok, false, 'invalid accent blocks the profile')
      assertEq(err, 'invalid_color', 'accent error code')
      ok, err = DealerRules.validateProfile({ name = 'Oscar', logo = 'ftp://x/y.png' })
      assertEq(err, 'invalid_logo', 'logo error code')
      assertTrue(DealerRules.validateProfile({ name = 'Oscar', accent = '#8b6cff', logo = 'https://x.com/y.png' }), 'valid profile passes')
    `);
  });
});

test('vehicle upgrades: garage property dumps are reduced to real modifications', async () => {
  await withLua((run) => {
    run(`
      -- Shape of ox_lib vehicle properties: -1 is stock, wheels is the wheel type, the rest is noise.
      local props = { modEngine = 0, modBrakes = -1, modTransmission = 2, modTurbo = true, modXenon = false,
        wheels = 7, color1 = 12, fuelLevel = 65, bodyHealth = 1000, modFrontWheels = -1, modSpoilers = 3 }
      local mods = VehicleRules.upgrades(props)
      assertEq(mods.engine, 1, 'mod index 0 is level 1')
      assertEq(mods.transmission, 3, 'level from index')
      assertEq(mods.turbo, true, 'toggle mod')
      assertEq(mods.body, true, 'body kit detected')
      assertEq(mods.brakes, nil, 'stock brakes are not a mod')
      assertEq(mods.wheels, nil, 'wheel type alone is not a mod')
      assertEq(mods.color1, nil, 'paint is not a mod')
      assertEq(mods.fuelLevel, nil, 'fuel is not a mod')

      local canonical = { engine = 2, brakes = 1 }
      assertEq(VehicleRules.upgrades(canonical), canonical, 'already reduced tables pass through')
      assertEq(VehicleRules.upgrades(nil), nil, 'unknown stays unknown')

      local stock = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0,
        mods = { modEngine = -1, wheels = 7, color1 = 3 } })
      assertEq(stock.breakdown.modsBonusPercent, 0, 'a stock car earns no bonus')
      local tuned = ValuationRules.estimate({ model = 'adder', class = 7, engineHealth = 100, bodyHealth = 100, mileage = 0, mods = props })
      assertTrue(tuned.value > stock.value, 'installed upgrades raise the estimate')
    `);
  });
});

test('vehicle rules: sell eligibility and garage mapping', async () => {
  await withLua((run) => {
    run(`
      local owned = { ownerType = 'player', ownerRef = 'P1', registrationStatus = 'active', transferStatus = 'available' }
      local ok1, err1 = VehicleRules.canSell(owned, { ownerIdentifier = 'P1' })
      assertTrue(ok1, 'owner can sell')
      assertEq(err1, nil, 'no error for owner')
      local ok2, err2 = VehicleRules.canSell(owned, { ownerIdentifier = 'P2' })
      assertEq(ok2, false, 'other player cannot sell')
      assertEq(err2, 'vehicle_not_owned', 'other player error')
      local ok3, err3 = VehicleRules.canSell(nil, {})
      assertEq(ok3, false, 'missing vehicle')
      assertEq(err3, 'vehicle_missing', 'missing vehicle error')
      local ok4, err4 = VehicleRules.canSell({ ownerType = 'dealer', ownerRef = '1' }, {})
      assertEq(ok4, false, 'dealer stock cannot be sold by a player')
      assertEq(err4, 'vehicle_not_owned', 'dealer stock error')
      local restricted = { ownerType = 'player', ownerRef = 'P1', registrationStatus = 'pending', transferStatus = 'available' }
      local _, err5 = VehicleRules.canSell(restricted, {})
      assertEq(err5, 'vehicle_restricted', 'pending documents')
      local consigned = { ownerType = 'player', ownerRef = 'P1', registrationStatus = 'active', transferStatus = 'consignment' }
      local _, err6 = VehicleRules.canSell(consigned, {})
      assertEq(err6, 'vehicle_in_consignment', 'in consignment')
      local locked = { ownerType = 'player', ownerRef = 'P1', registrationStatus = 'active', transferStatus = 'locked' }
      local _, err7 = VehicleRules.canSell(locked, {})
      assertEq(err7, 'vehicle_locked', 'locked in a deal')
      local _, err8 = VehicleRules.canSell(owned, { openNegotiation = true })
      assertEq(err8, 'vehicle_in_deal', 'open negotiation')
      local _, err9 = VehicleRules.canSell(owned, { activeListing = true })
      assertEq(err9, 'vehicle_in_deal', 'listed in a dealership')

      local mapped = VehicleRules.fromGarageUnit({ unitId = 7, plate = 'ab 12 cd', model = 'ADDER', props = { engine = 2 }, color = 'red', mileage = 1000 })
      assertEq(mapped.plateNorm, 'AB12CD', 'normalized plate')
      assertEq(mapped.model, 'adder', 'lowercase model')
      assertEq(mapped.vehicleRef, '7', 'garage unit reference kept')
      assertEq(mapped.color, 'red', 'color mapped')
      assertTrue(VehicleRules.isOwnershipChange('sale'), 'sale is an ownership change')
      assertEq(VehicleRules.isOwnershipChange('plate_change'), false, 'plate change is not ownership')
      assertTrue(VehicleRules.isPublicEvent('transfer'), 'transfer visible publicly')
      assertEq(VehicleRules.isPublicEvent('admin_correction'), false, 'correction stays private')
      assertEq(VehicleRules.eventKey('sale'), 'vehicle.event.sale', 'event locale key')
    `, 'vehicle');
  });
});
