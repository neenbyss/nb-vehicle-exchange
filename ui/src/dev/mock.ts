// Loaded through dynamic imports behind import.meta.env.DEV, so builds ship neither the mock nor the locale files.
import es from '../../../locales/es.json';
import en from '../../../locales/en.json';
import type {
  AdminSnapshot, Brand, Contract, CreatorState, DealerSettings, DealerSnapshot, Handshake, InventoryItem, Negotiation, PlayerSnapshot, View,
} from '@/types/api';

const params = new URLSearchParams(location.search);
const lang = params.get('locale') === 'en' ? 'en' : 'es';

function flatten(source: Record<string, unknown>, prefix = '', out: Record<string, string> = {}) {
  for (const [key, value] of Object.entries(source)) {
    const full = prefix ? `${prefix}.${key}` : key;
    if (value && typeof value === 'object') flatten(value as Record<string, unknown>, full, out);
    else out[full] = String(value);
  }
  return out;
}

const NOW = Math.floor(Date.now() / 1000);
const DAY = 86400;

const settings: DealerSettings = {
  buyEnabled: true, sellEnabled: true, consignmentEnabled: true, autoSaleEnabled: true, autoBuyEnabled: true,
  categories: ['super', 'sports', 'suv'], minPurchasePrice: 500, maxPurchasePrice: 5000000, minSalePrice: 500, maxSalePrice: 5000000,
  maxInventory: 30, maxEmployeePurchase: 500000, maxEmployeeDiscountPercent: 10, requireManagerApproval: false, approvalThreshold: 0,
  requireSocietyFunds: true, allowDamagedVehicles: true, minCondition: 0, allowPendingDocuments: false, discountMaxPercent: 15,
  commission: { type: 'sale_percent', value: 5, pending: false, purchase: { type: 'none', value: 0 }, employeeOverrides: {}, negativeMargin: { type: 'none', value: 0 } },
  autoSale: { fromHour: 0, toHour: 24, categories: [], paymentMethods: ['bank'], maxOwned: 0, discountPercent: 0 },
  autoBuy: { maxPrice: 150000, valuationFactor: 80, maxPerDay: 3, paymentMethod: 'bank' },
  schedule: { enabled: false, openHour: 9, closeHour: 20 },
  display: { showModel: true, showPrice: true, showMileage: true, showCondition: true, showAvailability: true, showRequest: true },
  valuation: { factor: 100, modCapPercent: 25 },
};

const photo = 'https://docs.fivem.net/vehicles/adder.webp';

const vehicle = (id: number, plate: string, model: string, modelLabel: string, category: string, extra: Record<string, unknown> = {}) => ({
  id, plate, model, modelLabel, category, color: 'Negro', mileage: 42000, engineHealth: 92, bodyHealth: 88,
  mods: { engine: 2, brakes: 1, wheels: true }, photo, photoUrl: photo, ownerType: 'player', ownerRef: 'P1', ownerName: 'Marco Vidal',
  registrationStatus: 'active', transferStatus: 'available', acquiredAt: NOW - DAY * 120, createdAt: NOW - DAY * 200, updatedAt: NOW - DAY, transferCount: 1,
  valuation: { value: 125000, isEstimate: true, confidence: 1, limitations: [] },
  ...extra,
});

const events = [
  { id: 1, type: 'registered', origin: 'system', createdAt: NOW - DAY * 200, actorName: 'Marco Vidal' },
  { id: 2, type: 'sale', origin: 'player', createdAt: NOW - DAY * 120, actorName: 'Marco Vidal', details: { from: 'Lucas', to: 'Marco Vidal' } },
  { id: 3, type: 'plate_change', origin: 'admin', createdAt: NOW - DAY * 40, actorName: 'Admin', details: { reason: 'plate_reissue' } },
];

const offers = [
  { id: 1, negotiationId: 1, side: 'seller', actorIdentifier: 'P1', actorName: 'Marco Vidal', action: 'offer', amount: 120000, createdAt: NOW - 3600 },
  { id: 2, negotiationId: 1, side: 'buyer', actorIdentifier: 'P2', actorName: 'Laura Ruiz', action: 'counter', amount: 105000, note: 'Pago al contado', createdAt: NOW - 1800 },
];

const negotiation: Negotiation = {
  id: 1, type: 'player_sale', vehicleId: 1, sellerIdentifier: 'P1', sellerName: 'Marco Vidal', buyerIdentifier: 'P2', buyerName: 'Laura Ruiz',
  status: 'negotiating', effectiveStatus: 'negotiating', initialPrice: 120000, currentPrice: 105000, lastActorSide: 'buyer',
  expiresAt: NOW + 3600, createdAt: NOW - 4000, updatedAt: NOW - 1800, offers,
  vehicle: { id: 1, plate: 'AB12CD', model: 'adder', modelLabel: 'Truffade Adder', photo, category: 'super', color: 'Negro', mileage: 42000, engineHealth: 92, bodyHealth: 88 },
  mySide: 'seller', canAct: true, canAccept: true, canCounter: true, canReject: true, canCancel: true, awaitingMe: true,
};

const playerContracts: Contract[] = [
  {
    id: 7, number: 'VE-2026-000007', type: 'player_sale', status: 'pending_signature', version: 1, vehicleId: 2, plate: 'XY98ZZ', model: 'zentorno', modelLabel: 'Pegassi Zentorno',
    sellerIdentifier: 'P1', sellerName: 'Marco Vidal', buyerIdentifier: 'P2', buyerName: 'Laura Ruiz', price: 250000, paymentMethod: 'bank', channel: 'negotiated',
    commissionAmount: 0, commissionPending: false, conditions: {}, createdAt: NOW - 600, updatedAt: NOW - 300, expiresAt: NOW + 7300,
    content: {
      number: 'VE-2026-000007', type: 'player_sale', issuedAt: NOW - 600,
      seller: { identifier: 'P1', name: 'Marco Vidal' }, buyer: { identifier: 'P2', name: 'Laura Ruiz' },
      vehicle: { id: 2, plate: 'XY98ZZ', model: 'zentorno', modelLabel: 'Pegassi Zentorno', category: 'super', color: 'Rojo', mileage: 18500, engineHealth: 96, bodyHealth: 94 },
      price: 250000, paymentMethod: 'bank', conditions: {},
    },
    signatures: {},
    requiredSignatures: ['seller', 'buyer'], signatureList: [],
    myRole: 'seller', canSign: true,
  },
  {
    id: 3, number: 'VE-2026-000003', type: 'dealer_sale', status: 'completed', version: 1, dealerId: 1, dealerName: 'Premium Motors', vehicleId: 9,
    plate: 'PM01AA', model: 'elegy', modelLabel: 'Annis Elegy RH8', sellerIdentifier: 'P9', sellerName: 'Laura Ruiz', buyerIdentifier: 'P1', buyerName: 'Marco Vidal',
    employeeIdentifier: 'E1', employeeName: 'Diego Sosa', price: 98000, paymentMethod: 'bank', channel: 'negotiated', createdAt: NOW - DAY * 5, completedAt: NOW - DAY * 5, updatedAt: NOW - DAY * 5,
    commissionAmount: 4900,
    content: {
      number: 'VE-2026-000003', type: 'dealer_sale', issuedAt: NOW - DAY * 5, dealer: { id: 1, name: 'Premium Motors', society: 'premium_motors' },
      seller: { identifier: 'P9', name: 'Laura Ruiz' }, buyer: { identifier: 'P1', name: 'Marco Vidal' },
      vehicle: { id: 9, plate: 'PM01AA', model: 'elegy', modelLabel: 'Annis Elegy RH8', category: 'sports' }, price: 98000, paymentMethod: 'bank', conditions: {},
    },
    signatures: { buyer: { identifier: 'P1', name: 'Marco Vidal', signedAt: NOW - DAY * 5 }, dealer: { identifier: 'dealer:1', name: 'Premium Motors', signedAt: NOW - DAY * 5 } },
    requiredSignatures: ['buyer', 'dealer'], myRole: 'buyer', canSign: false,
  },
];

const inventoryItems: InventoryItem[] = [
  { id: 11, dealerId: 1, vehicleId: 3, status: 'available', source: 'purchase', acquisitionPrice: 80000, listedPrice: 105000, minPrice: 95000, createdAt: NOW - DAY * 4, updatedAt: NOW - DAY * 4, ageDays: 4, acquiredFrom: 'Lucas Medina', employeeId: 2,
    vehicle: vehicle(3, 'PM11AA', 'buffalo', 'Bravado Buffalo S', 'muscle', { ownerType: 'dealer', ownerRef: '1', ownerName: 'Premium Motors' }),
    valuation: { value: 100000, base: 80000, isEstimate: true, confidence: 0.85, limitations: ['missing_mileage'], suggestedBuy: 85000, suggestedSell: 115000, breakdown: { base: 80000, categoryMultiplier: 1, conditionFactor: 0.9, mileagePenalty: 0, modsBonusPercent: 3, modsCapPercent: 25, dealerFactor: 1 } } },
  { id: 12, dealerId: 1, vehicleId: 4, status: 'consignment', source: 'consignment', acquisitionPrice: 0, listedPrice: 120000, minPrice: 98000, createdAt: NOW - DAY * 9, updatedAt: NOW - DAY * 9, ageDays: 9,
    consignment: { ownerIdentifier: 'P3', ownerName: 'Sofía Lara', commissionPercent: 10, minPrice: 98000, listedPrice: 120000, expiresAt: NOW + DAY * 20, allowDiscount: true, discountMaxPercent: 10, contractId: 5, startedAt: NOW - DAY * 9 },
    vehicle: vehicle(4, 'CN05BC', 'sultan', 'Karin Sultan', 'sports', { ownerType: 'player', ownerRef: 'P3', ownerName: 'Sofía Lara' }),
    valuation: { value: 110000, base: 90000, isEstimate: true, confidence: 0.85, limitations: ['missing_condition'], suggestedBuy: 93500, suggestedSell: 126500, breakdown: { base: 90000, categoryMultiplier: 1.1, conditionFactor: 0.9, mileagePenalty: 0, modsBonusPercent: 3, modsCapPercent: 25, dealerFactor: 1 } } },
];

const dealerSnapshot: DealerSnapshot = {
  dealer: {
    id: 1, name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados. Compra, venta y consignación con tasación profesional.',
    logo: '', accent: '#8b6cff', status: 'published', society: 'premium_motors', ownerName: 'Marco Vidal', balance: 480000,
    inventory: { active: 2, available: 1, consignment: 1, reserved: 0, negotiating: 0, sold: 4, withdrawn: 0 }, open: true,
    settings, slots: [{ id: 1, dealerId: 1, code: 'S01', coords: { x: 1, y: 2, z: 3 }, heading: 90, status: 'occupied', vehicleId: 3 }, { id: 2, dealerId: 1, code: 'S02', coords: { x: 4, y: 5, z: 3 }, heading: 180, status: 'available' }],
  },
  me: { identifier: 'P1', id: 1, name: 'Marco Vidal', role: 'owner', permissions: null },
  permissions: {
    view_inventory: true, buy_vehicles: true, sell_vehicles: true, edit_prices: true, apply_discount: true, approve_discounts: true, approve_purchases: true,
    hire_employees: true, fire_employees: true, view_finance: true, withdraw_funds: true, configure_commissions: true, view_stats: true, edit_slots: true,
    manage_consignment: true, view_contracts: true, open_requests: true, edit_settings: true, pay_commissions: true,
  },
  report: {
    period: 'today', from: NOW - DAY, to: NOW,
    summary: { sales: 4, purchases: 3, revenue: 396000, cost: 300000, margin: 96000, commissions: 19800, balance: 480000, inventory: { active: 2, available: 1, consignment: 1, reserved: 0, negotiating: 0, sold: 4, withdrawn: 0 }, pendingNegotiations: 1 },
    series: [{ date: new Date((NOW - DAY) * 1000).toISOString().slice(0, 10), sales: 2, purchases: 1, revenue: 190000, margin: 44000 }, { date: new Date(NOW * 1000).toISOString().slice(0, 10), sales: 2, purchases: 2, revenue: 206000, margin: 52000 }],
    byEmployee: [{ identifier: 'E1', name: 'Diego Sosa', sales: 3, purchases: 1, soldAmount: 290000, margin: 70000, commissions: 14500 }],
    byCategory: [{ category: 'super', count: 2 }, { category: 'sports', count: 1 }, { category: 'muscle', count: 1 }],
  },
  negotiations: [
    { ...negotiation, id: 2, type: 'dealer_purchase', dealerId: 1, dealerName: 'Premium Motors', status: 'pending', effectiveStatus: 'pending', initialPrice: 85000, currentPrice: 85000, lastActorSide: 'dealer', employeeName: 'Diego Sosa', sellerName: 'Lucas Medina', buyerName: undefined, buyerIdentifier: undefined, mySide: 'dealer' },
    { ...negotiation, id: 3, type: 'dealer_sale', dealerId: 1, dealerName: 'Premium Motors', inventoryId: 11, status: 'negotiating', effectiveStatus: 'negotiating', initialPrice: 105000, currentPrice: 99000, lastActorSide: 'buyer', buyerName: 'Laura Ruiz', buyerIdentifier: 'P2', sellerName: undefined, sellerIdentifier: undefined, mySide: 'dealer' },
    { ...negotiation, id: 4, type: 'consignment_cancel', dealerId: 1, dealerName: 'Premium Motors', inventoryId: 12, contractId: 5, status: 'negotiating', effectiveStatus: 'negotiating', initialPrice: 0, currentPrice: 0, offers: [], lastActorSide: 'seller', sellerName: 'Sofía Lara', sellerIdentifier: 'P3', buyerName: undefined, buyerIdentifier: undefined, mySide: 'dealer', awaitingMe: true },
  ],
  contracts: playerContracts,
  employees: [
    { id: 1, identifier: 'P1', name: 'Marco Vidal', role: 'owner', status: 'active', hiredAt: NOW - DAY * 90, permissions: null, stats: { sales: 1, purchases: 1, soldAmount: 106000, margin: 26000, commissions: { generated: 0, paid: 0, pending: 0 } } },
    { id: 2, identifier: 'E1', name: 'Diego Sosa', role: 'seller', status: 'active', hiredAt: NOW - DAY * 40, permissions: { buy_vehicles: true }, stats: { sales: 3, purchases: 1, soldAmount: 290000, margin: 70000, commissions: { generated: 14500, paid: 9600, pending: 4900 } } },
    { id: 3, identifier: 'E2', name: 'Ana Cruz', role: 'receptionist', status: 'fired', hiredAt: NOW - DAY * 70, firedAt: NOW - DAY * 20, permissions: null, stats: { sales: 0, purchases: 0, soldAmount: 0, margin: 0, commissions: { generated: 0, paid: 0, pending: 0 } } },
  ],
  finance: {
    balance: 480000,
    totals: { pending: { total: 4900, count: 1 }, paid: { total: 9600, count: 2 } },
    movements: [
      { id: 1, dealerId: 1, type: 'vehicle_purchase', amount: -80000, balanceAfter: 400000, contractId: 1, createdAt: NOW - DAY * 4, description: 'vehicle_purchase' },
      { id: 2, dealerId: 1, type: 'vehicle_sale', amount: 98000, balanceAfter: 498000, contractId: 3, createdAt: NOW - DAY * 5, description: 'vehicle_sale' },
      { id: 3, dealerId: 1, type: 'commission_generated', amount: -4900, balanceAfter: 493100, contractId: 3, createdAt: NOW - DAY * 5, description: 'commission_sale' },
    ],
    commissions: [
      { id: 1, dealerId: 1, employeeId: 2, employeeIdentifier: 'E1', employeeName: 'Diego Sosa', contractId: 3, kind: 'sale', baseAmount: 98000, rate: 5, ruleType: 'sale_percent', amount: 4900, status: 'pending', createdAt: NOW - DAY * 5 },
      { id: 2, dealerId: 1, employeeId: 2, employeeIdentifier: 'E1', employeeName: 'Diego Sosa', contractId: 4, kind: 'sale', baseAmount: 192000, rate: 5, ruleType: 'sale_percent', amount: 9600, status: 'paid', createdAt: NOW - DAY * 8, paidAt: NOW - DAY * 7, paidBy: 'Marco Vidal' },
    ],
  },
  inventory: { items: inventoryItems, total: 2 },
  nearby: [{ src: 12, identifier: 'P4', name: 'Lucas Medina', distance: 2.4 }, { src: 13, identifier: 'P2', name: 'Laura Ruiz', distance: 3.1 }],
  config: { currency: '$', roles: ['owner', 'manager', 'buyer', 'seller', 'receptionist'], permissionLabels: {}, paymentMethods: ['bank', 'cash'] },
};

const playerSnapshot: PlayerSnapshot = {
  profile: { identifier: 'P1', name: 'Marco Vidal' },
  wallet: { bank: 640000, cash: 12500 },
  vehicles: [
    vehicle(1, 'AB12CD', 'adder', 'Truffade Adder', 'super', { canSell: true }),
    vehicle(2, 'XY98ZZ', 'zentorno', 'Pegassi Zentorno', 'super', { transferStatus: 'locked', canSell: false, sellBlockedReason: 'vehicle_in_deal', negotiationId: 1 }),
    vehicle(5, 'KL77MN', 'baller', 'Gallivanter Baller', 'suv', { canSell: true }),
  ],
  negotiations: [negotiation],
  contracts: playerContracts,
  dealers: [
    { id: 1, name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados.', logo: '', accent: '#8b6cff', status: 'published', balance: 480000, available: 2, autoSaleEnabled: true, autoBuyEnabled: true, consignmentEnabled: true, buyEnabled: true, sellEnabled: true, open: true, inventory: { active: 2, available: 1, consignment: 1, reserved: 0, negotiating: 0, sold: 4, withdrawn: 0 } },
    { id: 2, name: 'Los Santos Used Cars', description: 'Coches económicos con revisión mecánica incluida.', logo: '', accent: '#3fe96f', status: 'published', balance: 120000, available: 6, autoSaleEnabled: false, autoBuyEnabled: false, consignmentEnabled: true, buyEnabled: true, sellEnabled: true, open: false },
  ],
  memberships: [{ dealerId: 1, dealerName: 'Premium Motors', status: 'published', role: 'owner', employeeStatus: 'active' }],
  nearby: [{ src: 12, identifier: 'P4', name: 'Lucas Medina', distance: 2.4 }],
  config: { currency: '$', paymentMethods: ['bank', 'cash'], defaultPaymentMethod: 'bank', playerDistance: 3, dealerDistance: 4, showroomDistance: 12, expiryMinutes: 1440 },
  permissions: { admin: true, creator: true },
};

const adminSnapshot: AdminSnapshot = {
  overview: { counts: { dealers: 2, published: 2, draft: 0, disabled: 0 }, contracts: 12, vehicles: 14, operations: { pending: 2 } },
  dealers: [
    { id: 1, name: 'Premium Motors', status: 'published', ownerName: 'Marco Vidal', ownerIdentifier: 'P1', society: 'premium_motors', balance: 480000, inventory: { active: 2, available: 1, consignment: 1, reserved: 0, negotiating: 0, sold: 4, withdrawn: 0 }, employees: 2, slots: 2 },
    { id: 2, name: 'Los Santos Used Cars', status: 'published', ownerName: 'Ana Cruz', ownerIdentifier: 'E9', society: 'ls_used_cars', balance: 120000, inventory: { active: 6, available: 6, consignment: 0, reserved: 0, negotiating: 0, sold: 12, withdrawn: 0 }, employees: 3, slots: 6 },
  ],
  vehicles: [vehicle(1, 'AB12CD', 'adder', 'Truffade Adder', 'super'), vehicle(2, 'XY98ZZ', 'zentorno', 'Pegassi Zentorno', 'super')],
  vehicleTotal: 14, contracts: playerContracts, contractTotal: 12,
  audit: [{ id: 1, adminIdentifier: 'P1', adminName: 'Marco Vidal', action: 'dealer_created', reason: 'initial_setup', referenceType: 'dealer', referenceId: '1', createdAt: NOW - DAY * 30 }],
  auditTotal: 1,
  operations: [{ id: 1, key: 'contract:9:complete', type: 'contract_complete', status: 'failed', step: 'ownership', error: 'garage_unavailable', createdAt: NOW - DAY, updatedAt: NOW - DAY },
    { id: 2, key: 'contract:11:complete', type: 'contract_complete', status: 'failed', step: 'money', error: 'reversal_failed', createdAt: NOW - DAY, updatedAt: NOW - DAY }],
  config: { currency: '$', contractTypes: ['player_sale', 'dealer_purchase', 'dealer_sale', 'consignment', 'consignment_cancel'], contractStatuses: ['pending_signature', 'completed', 'cancelled', 'superseded', 'expired'], movementTypes: [] },
};

const creatorState: CreatorState = {
  dealers: [{ summary: adminSnapshot.dealers[0], draft: { name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados.', logo: '', accent: '#8b6cff', location: { x: 100, y: 200, z: 30, heading: 90 }, attention: { x: 105, y: 202, z: 30, heading: 45 }, society: 'premium_motors', societyAccount: '', ownerIdentifier: 'P1', ownerName: 'Marco Vidal', managerIdentifier: '', settings, slots: [] }, raw: { name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados.', logo: '', accent: '#8b6cff', location: { x: 100, y: 200, z: 30, heading: 90 }, attention: { x: 105, y: 202, z: 30, heading: 45 }, society: 'premium_motors', societyAccount: '', ownerIdentifier: 'P1', ownerName: 'Marco Vidal', managerIdentifier: '', settings, slots: [], status: 'published', hasDraft: false }, slots: dealerSnapshot.dealer.slots as never }],
  models: [{ model: 'adder', label: 'Truffade Adder', category: 'super', price: 1200000 }, { model: 'zentorno', label: 'Pegassi Zentorno', category: 'super', price: 950000 }, { model: 'sultan', label: 'Karin Sultan', category: 'sports' }],
  photos: [], config: { roles: ['owner', 'manager', 'buyer', 'seller', 'receptionist'], permissionLabels: {}, defaultCommission: settings.commission, defaultSettings: settings, limits: { maxDealers: 50, maxSlotsPerDealer: 40, maxEmployeesPerDealer: 60 }, currency: '$', categories: ['compact', 'sedan', 'suv', 'coupe', 'muscle', 'sports', 'super'] },
};

const contractsState = new Map<number, Contract>();
const contractById = (id: number): Contract => {
  const base = playerContracts.find((item) => item.id === id) || playerContracts[0];
  return contractsState.get(base.id) || base;
};

const handshake = (): Handshake => ({
  locale: lang,
  messages: flatten((lang === 'en' ? en : es) as unknown as Record<string, unknown>),
  config: {
    brand: {
      name: 'Neenbyss Vehicle Exchange', accentName: 'Kamerr x Neenbyss', icon: 'CarFront', logo: '',
      colors: { primary: '#8b6cff' },
    } as Brand,
    help: { enabled: true, url: '' },
    admin: true,
    currency: '$',
    playerDistance: 3,
  },
});

const receptionistSnapshot = (): DealerSnapshot => ({
  ...dealerSnapshot,
  dealer: { ...dealerSnapshot.dealer, balance: undefined as unknown as number },
  me: { ...dealerSnapshot.me, role: 'receptionist' },
  permissions: { view_inventory: true, open_requests: true, view_contracts: true },
  report: undefined,
  finance: undefined,
});

export const previewView = (): View => {
  if (params.has('dealer')) return 'dealer';
  if (params.has('admin')) return 'admin';
  if (params.has('creator')) return 'creator';
  if (params.has('player')) return 'player';
  return (localStorage.getItem('vx-preview-view') as View) || 'player';
};

export async function mockRequest<T>(operation: string, payload: unknown): Promise<T> {
  const body = (payload ?? {}) as Record<string, unknown>;
  await new Promise((resolve) => setTimeout(resolve, 60));
  if (params.has('error')) throw Error('unknown');

  switch (operation) {
    case 'initialized':
      return handshake() as T;
    case 'playerSnapshot':
      return playerSnapshot as T;
    case 'getVehicle': {
      const id = Number(body.vehicleId);
      const found = playerSnapshot.vehicles.find((item) => item.id === id) || playerSnapshot.vehicles[0];
      return { ...found, canSell: found.id === 1, sellBlockedReason: found.id === 1 ? undefined : found.sellBlockedReason || 'vehicle_in_deal', events, plates: [{ id: 1, plate: found.plate, plateNorm: found.plate, active: true, createdAt: NOW - DAY * 200 }], transferCount: 1 } as T;
    }
    case 'getHistory':
      return { vehicleId: 1, plate: 'AB12CD', model: 'adder', modelLabel: 'Truffade Adder', events, total: events.length, transfers: 1, role: 'owner' } as T;
    case 'getNegotiation':
      return { ...negotiation, canAct: true, canAccept: true, canCounter: true, canReject: true, canCancel: true } as T;
    case 'getContract': {
      return contractById(Number(body.contractId)) as T;
    }
    case 'dealerContract':
      return { ...contractById(Number(body.contractId)), type: 'consignment', status: 'pending_signature', requiredSignatures: ['owner', 'dealer'], signatures: {}, myRole: 'dealer', canSign: true } as T;
    case 'signContract': {
      const current = contractById(Number(body.contractId));
      const existing: Record<string, { identifier: string; name: string; signedAt: number }> = { ...(current.signatures || {}) };
      const signatures: Record<string, { identifier: string; name: string; signedAt: number }> = existing.seller
        ? { ...existing, buyer: { identifier: 'P2', name: 'Laura Ruiz', signedAt: NOW } }
        : { ...existing, seller: { identifier: 'P1', name: 'Marco Vidal', signedAt: NOW } };
      const completed = Boolean(signatures.seller && signatures.buyer);
      const role = current.myRole || 'seller';
      const next: Contract = { ...current, signatures, status: completed ? 'completed' : 'pending_signature', completedAt: completed ? NOW : undefined, canSign: !signatures[role] };
      contractsState.set(current.id, next);
      return { completed, contract: next } as T;
    }
    case 'listDealerCatalog':
      return { dealer: { id: 1, name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados.', logo: '', accent: '#8b6cff' }, items: inventoryItems, open: true, autoSaleEnabled: true, autoBuyEnabled: true, autoSale: { enabled: true, discountPercent: 0, maxOwned: 0 }, autoBuy: { enabled: true, maxPrice: 150000 } } as T;
    case 'getDealerCatalogItem': {
      const found = inventoryItems.find((item) => item.id === Number(body.inventoryId)) || inventoryItems[0];
      found.vehicle = { ...found.vehicle, engineCondition: 'excellent', bodyCondition: 'excellent' };
      return { ...found, autoSalePrice: found.listedPrice, autoSaleMethod: 'bank', dealer: { id: 1, name: 'Premium Motors', description: 'Vehículos deportivos y de lujo seleccionados.', logo: '', accent: '#8b6cff' }, autoSale: true, display: settings.display, open: true } as T;
    }
    case 'dealerSnapshot':
      // ?role=receptionist previews the panel of a position that manages neither money nor deals.
      return (params.get('role') === 'receptionist' ? receptionistSnapshot() : dealerSnapshot) as T;
    case 'dealerInventory':
      return { items: inventoryItems, total: inventoryItems.length } as T;
    case 'dealerInventoryDetail':
      return { ...(inventoryItems.find((item) => item.id === Number(body.inventoryId)) || inventoryItems[0]), events, contracts: [] } as T;
    case 'dealerEmployeeDetail':
      return { employee: dealerSnapshot.employees[1], events: [{ id: 1, employeeId: 2, event: 'hired', createdAt: NOW - DAY * 40, actorName: 'Marco Vidal' }, { id: 2, employeeId: 2, event: 'updated', createdAt: NOW - DAY * 10, actorName: 'Marco Vidal' }], commissions: dealerSnapshot.finance!.commissions, contracts: playerContracts } as T;
    case 'dealerFinance':
      return dealerSnapshot.finance as T;
    case 'dealerStats':
      return { report: dealerSnapshot.report, employees: dealerSnapshot.report!.byEmployee.map((entry) => ({ ...entry, role: 'seller', status: 'active', commissionsGenerated: entry.commissions, commissionsPaid: 9600, commissionsPending: 4900 })) } as T;
    case 'dealerPlayerVehicles':
      return { player: { identifier: 'P4', name: 'Lucas Medina' }, vehicles: [vehicle(8, 'LM20PQ', 'buffalo', 'Bravado Buffalo S', 'muscle')], settings } as T;
    case 'adminSnapshot':
      return adminSnapshot as T;
    case 'adminSearch':
      return { vehicles: [vehicle(1, 'AB12CD', 'adder', 'Truffade Adder', 'super')], contracts: playerContracts.slice(0, 1), dealers: adminSnapshot.dealers.slice(0, 1), employees: [{ id: 2, dealerId: 1, dealerName: 'Premium Motors', name: 'Diego Sosa', identifier: 'E1', role: 'seller', status: 'active' }], inventory: [{ id: 11, dealerId: 1, vehicleId: 3, status: 'available', listedPrice: 105000, plate: 'PM11AA', model: 'buffalo', modelLabel: 'Bravado Buffalo S', source: 'purchase' }] } as T;
    case 'adminVehicles':
      return { vehicles: adminSnapshot.vehicles, total: adminSnapshot.vehicleTotal } as T;
    case 'adminVehicleDetail':
      return { ...(adminSnapshot.vehicles.find((item) => item.id === Number(body.vehicleId)) || adminSnapshot.vehicles[0]), events, plates: [{ id: 1, plate: 'AB12CD', plateNorm: 'AB12CD', active: true, createdAt: NOW - DAY * 200 }, { id: 2, plate: 'OLD123', plateNorm: 'OLD123', active: false, createdAt: NOW - DAY * 300, replacedAt: NOW - DAY * 40 }], contracts: playerContracts.slice(0, 1), listing: null } as T;
    case 'adminContracts':
      return { contracts: playerContracts, total: adminSnapshot.contractTotal } as T;
    case 'adminContractDetail': {
      const found = playerContracts.find((item) => item.id === Number(body.contractId)) || playerContracts[0];
      return { ...found, corrections: [{ id: 1, contractId: found.id, adminIdentifier: 'P1', adminName: 'Marco Vidal', reason: 'nota_interna', before: { notes: 'x' }, after: { notes: 'y' }, createdAt: NOW - DAY }] } as T;
    }
    case 'adminAudit':
      return { entries: adminSnapshot.audit, total: 1 } as T;
    case 'adminOperations':
      return { operations: adminSnapshot.operations } as T;
    case 'adminMovements':
      return { movements: dealerSnapshot.finance!.movements, total: 3 } as T;
    case 'creatorState':
      return creatorState as T;
    case 'adminPlayers':
      return { players: [{ src: 13, identifier: 'P2', name: 'Laura Ruiz' }, { src: 12, identifier: 'P4', name: 'Lucas Medina' }, { src: 1, identifier: 'P1', name: 'Marco Vidal' }] } as T;
    case 'createConsignment':
      return { negotiationId: 4, contractId: 2 } as T;
    case 'creatorCreate':
      return { dealer: { id: 3 } } as T;
    case 'myPosition':
      return { x: 113.5, y: 205.2, z: 30.0, heading: 180 } as T;
    case 'getExhibition':
      return { dealers: [], currency: '$', showroomDistance: 12 } as T;
    case 'autoBuyQuote':
      return { dealerId: 1, dealerName: 'Premium Motors', estimate: vehicle(5, 'KL77MN', 'baller', 'Gallivanter Baller', 'suv').valuation, offer: 100000, accepted: true } as T;
    case 'placementStart':
      return {} as T;
    case 'close':
      return {} as T;
    default:
      return { success: true } as T;
  }
}
