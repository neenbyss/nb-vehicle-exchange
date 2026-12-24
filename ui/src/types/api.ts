export type View = 'player' | 'dealer' | 'admin' | 'creator' | 'signContract';

export interface Envelope<T> {
  success: boolean;
  data?: T;
  error?: string;
}

export interface Brand {
  name: string;
  accentName: string;
  icon: string;
  logo: string;
  colors: Record<string, string>;
}

export interface PublicConfig {
  brand: Brand;
  help: { enabled: boolean; url: string };
  admin: boolean;
  currency: string;
  playerDistance: number;
}

export interface Handshake {
  locale: string;
  messages: Record<string, string>;
  config: PublicConfig;
}

export interface OpenContext {
  screen?: string;
  dealerId?: number;
  inventoryId?: number;
  targetSrc?: number;
  targetName?: string;
  distance?: number;
}

export interface ValuationBreakdown {
  base: number;
  categoryMultiplier: number;
  conditionFactor: number;
  engineHealth?: number | null;
  bodyHealth?: number | null;
  mileage?: number | null;
  mileagePenalty: number;
  modsCount?: number | null;
  modsBonusPercent: number;
  modsCapPercent: number;
  dealerFactor: number;
}

/** Players receive only the appraisal; the formula fields reach dealership staff. */
export interface Valuation {
  value: number;
  base?: number;
  isEstimate: boolean;
  confidence: number;
  limitations: string[];
  suggestedBuy?: number;
  suggestedSell?: number;
  breakdown?: ValuationBreakdown;
}

export interface VehicleEvent {
  id: number;
  type: string;
  origin?: string;
  createdAt: number;
  actorName?: string;
  actorIdentifier?: string;
  dealerId?: number;
  contractId?: number;
  details?: Record<string, unknown>;
}

export interface PlateEntry {
  id: number;
  plate: string;
  plateNorm: string;
  active: boolean;
  createdAt: number;
  replacedAt?: number;
}

export interface Vehicle {
  id: number;
  plate: string;
  model: string;
  modelLabel?: string;
  class?: number;
  category?: string;
  color?: string;
  mileage?: number;
  engineHealth?: number;
  bodyHealth?: number;
  mods?: Record<string, unknown>;
  photoUrl?: string;
  photo?: string;
  engineCondition?: string;
  bodyCondition?: string;
  ownerType?: string;
  ownerRef?: string;
  ownerName?: string;
  registrationStatus?: string;
  transferStatus?: string;
  source?: string;
  vehicleRef?: string;
  acquiredAt?: number;
  createdAt?: number;
  updatedAt?: number;
  canSell?: boolean;
  sellBlockedReason?: string;
  negotiationId?: number;
  listingId?: number;
  valuation?: Valuation;
  events?: VehicleEvent[];
  plates?: PlateEntry[];
  transferCount?: number;
  matchedAlias?: boolean;
  listing?: InventoryItem | null;
  negotiation?: Negotiation | null;
  contracts?: Contract[];
  estimate?: Valuation;
}

export interface Offer {
  id: number;
  negotiationId: number;
  side: string;
  actorIdentifier?: string;
  actorName?: string;
  action: string;
  amount?: number;
  note?: string;
  createdAt: number;
}

export interface Negotiation {
  id: number;
  type: string;
  dealerId?: number;
  dealerName?: string;
  vehicleId: number;
  inventoryId?: number;
  sellerIdentifier?: string;
  sellerName?: string;
  buyerIdentifier?: string;
  buyerName?: string;
  employeeIdentifier?: string;
  employeeName?: string;
  status: string;
  effectiveStatus?: string;
  initialPrice: number;
  currentPrice: number;
  lastActorSide?: string;
  approval?: { required?: boolean; approved?: boolean; kind?: string; approvedBy?: string; discountPercent?: number };
  expiresAt?: number;
  contractId?: number;
  createdAt: number;
  updatedAt: number;
  closedAt?: number;
  meta?: Record<string, unknown>;
  vehicle?: Vehicle;
  offers: Offer[];
  mySide?: string;
  canAct?: boolean;
  canAccept?: boolean;
  canCounter?: boolean;
  canReject?: boolean;
  canCancel?: boolean;
  canApprove?: boolean;
  awaitingMe?: boolean;
}

export interface ContractSignature {
  identifier: string;
  name: string;
  signedAt: number;
}

export interface Contract {
  id: number;
  number: string;
  type: string;
  status: string;
  version: number;
  dealerId?: number;
  dealerName?: string;
  vehicleId?: number;
  inventoryId?: number;
  negotiationId?: number;
  plate?: string;
  model?: string;
  modelLabel?: string;
  sellerIdentifier?: string;
  sellerName?: string;
  buyerIdentifier?: string;
  buyerName?: string;
  employeeId?: number;
  employeeIdentifier?: string;
  employeeName?: string;
  price: number;
  paymentMethod: string;
  channel?: string;
  costBasis?: number;
  dealerRevenue?: number;
  ownerPayout?: number;
  commissionAmount?: number;
  commissionPending?: boolean;
  commission?: { amount?: number; ruleType?: string; rate?: number; pending?: boolean; baseAmount?: number };
  conditions?: Record<string, unknown>;
  content: ContractContent;
  signatures: Record<string, ContractSignature>;
  requiredSignatures?: string[];
  signatureList?: { role: string; identifier: string; name: string; signedAt: number }[];
  createdAt: number;
  updatedAt: number;
  completedAt?: number;
  expiresAt?: number;
  myRole?: string;
  canSign?: boolean;
  corrections?: ContractCorrection[];
  distribution?: { owner: number; dealer: number; total: number };
}

export interface ContractContent {
  number?: string;
  type?: string;
  version?: number;
  issuedAt?: number;
  dealer?: { id: number; name: string; society?: string; logo?: string };
  employee?: { id: number; identifier: string; name: string; role: string };
  seller?: { identifier: string; name: string };
  buyer?: { identifier: string; name: string };
  vehicle?: {
    id?: number;
    plate?: string;
    model?: string;
    modelLabel?: string;
    category?: string;
    color?: string;
    mileage?: number;
    engineHealth?: number;
    bodyHealth?: number;
    vehicleRef?: string;
  };
  price?: number;
  paymentMethod?: string;
  channel?: string;
  commission?: { amount?: number; ruleType?: string; rate?: number; pending?: boolean; baseAmount?: number };
  conditions?: Record<string, unknown>;
  distribution?: { owner: number; dealer: number; total: number };
  notes?: string;
}

export interface ContractCorrection {
  id: number;
  contractId: number;
  adminIdentifier: string;
  adminName?: string;
  reason: string;
  before?: Record<string, unknown>;
  after?: Record<string, unknown>;
  createdAt: number;
}

export interface InventoryItem {
  id: number;
  dealerId: number;
  vehicleId: number;
  status: string;
  source: string;
  /** Absent for positions that neither price nor pay for vehicles. */
  acquisitionPrice?: number;
  listedPrice: number;
  minPrice: number;
  consignment?: {
    ownerIdentifier?: string;
    ownerName?: string;
    commissionPercent?: number;
    minPrice?: number;
    listedPrice?: number;
    expiresAt?: number;
    allowDiscount?: boolean;
    discountMaxPercent?: number;
    contractId?: number;
    startedAt?: number;
  };
  acquiredFrom?: string;
  employeeId?: number;
  slotId?: number;
  contractId?: number;
  saleContractId?: number;
  createdAt: number;
  updatedAt: number;
  soldAt?: number;
  closedAt?: number;
  ageDays?: number;
  ageHours?: number;
  margin?: number;
  valuation?: Valuation;
  dealerName?: string;
  vehicle: Vehicle;
  contracts?: Contract[];
  events?: VehicleEvent[];
  openNegotiation?: Negotiation | null;
}

export interface DealerSummary {
  id: number;
  name: string;
  description?: string;
  logo?: string;
  accent?: string;
  status: string;
  society?: string;
  societyAccount?: string;
  ownerName?: string;
  ownerIdentifier?: string;
  balance: number;
  inventory?: {
    active: number;
    available: number;
    consignment: number;
    reserved: number;
    negotiating: number;
    sold: number;
    withdrawn: number;
  };
  publishedAt?: number;
  available?: number;
  autoSaleEnabled?: boolean;
  autoBuyEnabled?: boolean;
  consignmentEnabled?: boolean;
  buyEnabled?: boolean;
  sellEnabled?: boolean;
  schedule?: Schedule;
  open?: boolean;
  employees?: number;
  slots?: number | Slot[];
  hasDraft?: boolean;
  settings?: DealerSettings;
  draft?: DealerProfile | null;
  location?: Coords | null;
  attention?: Coords | null;
  createdAt?: number;
  updatedAt?: number;
}

export interface Coords {
  x: number;
  y: number;
  z: number;
  heading?: number;
}

export interface Slot {
  id: number;
  dealerId: number;
  code: string;
  coords: Coords | null;
  heading: number;
  status: string;
  vehicleId?: number;
  createdAt?: number;
  updatedAt?: number;
}

export interface Schedule {
  enabled?: boolean;
  openHour?: number;
  closeHour?: number;
}

export interface CommissionRule {
  type: 'none' | 'fixed' | 'sale_percent' | 'margin_percent';
  value: number;
  pending?: boolean;
  purchase?: { type: string; value: number };
  employeeOverrides?: Record<string, { type: string; value: number }>;
  negativeMargin?: { type: 'none' | 'fixed' | 'percent_of_price'; value: number };
}

export interface DealerSettings {
  buyEnabled: boolean;
  sellEnabled: boolean;
  consignmentEnabled: boolean;
  autoSaleEnabled: boolean;
  autoBuyEnabled: boolean;
  categories: string[];
  minPurchasePrice: number;
  maxPurchasePrice: number;
  minSalePrice: number;
  maxSalePrice: number;
  maxInventory: number;
  maxEmployeePurchase: number;
  maxEmployeeDiscountPercent: number;
  requireManagerApproval: boolean;
  approvalThreshold: number;
  requireSocietyFunds: boolean;
  allowDamagedVehicles: boolean;
  minCondition: number;
  allowPendingDocuments: boolean;
  discountMaxPercent: number;
  commission: CommissionRule;
  autoSale: { fromHour: number; toHour: number; categories: string[]; paymentMethods: string[]; maxOwned: number; discountPercent: number };
  autoBuy: { maxPrice: number; valuationFactor: number; maxPerDay: number; paymentMethod: string };
  schedule: Schedule;
  display: {
    showModel: boolean;
    showPrice: boolean;
    showMileage: boolean;
    showCondition: boolean;
    showAvailability: boolean;
    showRequest: boolean;
  };
  valuation: { factor: number; modCapPercent: number };
}

export interface DealerProfile {
  name: string;
  description: string;
  logo: string;
  accent: string;
  location: Coords | null;
  attention: Coords | null;
  society: string;
  societyAccount: string;
  ownerIdentifier?: string | null;
  ownerName: string;
  managerIdentifier?: string | null;
  settings: DealerSettings;
  slots: { id?: number; code?: string; coords: Coords; heading?: number }[];
}

export interface Employee {
  id: number;
  dealerId?: number;
  identifier: string;
  name: string;
  role: string;
  permissions?: Record<string, boolean> | null;
  status: string;
  hiredAt?: number;
  firedAt?: number;
  stats?: {
    sales: number;
    purchases: number;
    soldAmount: number;
    margin: number;
    commissions: { generated: number; paid: number; pending: number };
  };
  dealerName?: string;
}

export interface EmployeeEvent {
  id: number;
  employeeId: number;
  event: string;
  detail?: Record<string, unknown>;
  actorName?: string;
  createdAt: number;
}

export interface Movement {
  id: number;
  dealerId: number;
  type: string;
  amount: number;
  balanceAfter?: number;
  referenceType?: string;
  referenceId?: number;
  contractId?: number;
  employeeId?: number;
  description?: string;
  meta?: Record<string, unknown>;
  createdAt: number;
}

export interface Commission {
  id: number;
  dealerId: number;
  employeeId?: number;
  employeeIdentifier?: string;
  employeeName?: string;
  contractId?: number;
  kind: string;
  baseAmount: number;
  rate: number;
  ruleType: string;
  amount: number;
  status: string;
  createdAt: number;
  paidAt?: number;
  paidBy?: string;
}

export interface StatsSummary {
  sales: number;
  purchases: number;
  revenue: number;
  cost: number;
  margin: number;
  commissions: number;
  balance: number;
  inventory: Record<string, number>;
  pendingNegotiations: number;
}

export interface StatsSeriesPoint {
  date: string;
  sales: number;
  purchases: number;
  revenue: number;
  margin: number;
}

export interface StatsEmployee {
  id?: number;
  identifier: string;
  name: string;
  role?: string;
  status?: string;
  hiredAt?: number;
  firedAt?: number;
  sales: number;
  purchases: number;
  soldAmount: number;
  margin: number;
  commissionsGenerated?: number;
  commissionsPaid?: number;
  commissionsPending?: number;
  commissions?: number;
}

export interface StatsReport {
  period: string;
  from: number;
  to: number;
  summary: StatsSummary;
  series: StatsSeriesPoint[];
  byEmployee: StatsEmployee[];
  byCategory: { category: string; count: number }[];
}

export interface AuditEntry {
  id: number;
  adminIdentifier: string;
  adminName?: string;
  action: string;
  reason?: string;
  before?: Record<string, unknown> | null;
  after?: Record<string, unknown> | null;
  referenceType?: string;
  referenceId?: string;
  createdAt: number;
}

export interface Operation {
  id: number;
  key: string;
  type: string;
  status: string;
  step: string;
  payload?: Record<string, unknown> | null;
  result?: Record<string, unknown> | null;
  error?: string;
  createdAt: number;
  updatedAt: number;
}

export interface Membership {
  dealerId: number;
  dealerName: string;
  status: string;
  role: string;
  employeeStatus: string;
}

export interface NearbyPlayer {
  src: number;
  identifier?: string;
  name?: string;
  distance: number;
}

export interface PlayerSnapshot {
  profile: { identifier: string; name: string };
  wallet: { bank: number; cash: number };
  vehicles: Vehicle[];
  negotiations: Negotiation[];
  contracts: Contract[];
  dealers: DealerSummary[];
  memberships: Membership[];
  nearby: NearbyPlayer[];
  config: {
    currency: string;
    paymentMethods: string[];
    defaultPaymentMethod: string;
    playerDistance: number;
    dealerDistance: number;
    showroomDistance: number;
    expiryMinutes: number;
  };
  permissions: { admin: boolean; creator: boolean };
}

export interface AdminOverview {
  counts: { dealers: number; published: number; draft: number; disabled: number };
  contracts: number;
  vehicles: number;
  operations: { pending: number };
}

export interface AdminSnapshot {
  overview: AdminOverview;
  dealers: DealerSummary[];
  vehicles: Vehicle[];
  vehicleTotal: number;
  contracts: Contract[];
  contractTotal: number;
  audit: AuditEntry[];
  auditTotal: number;
  operations: Operation[];
  config: {
    currency: string;
    contractTypes: string[];
    contractStatuses: string[];
    movementTypes: string[];
  };
}

export interface AdminInventoryHit {
  id: number;
  dealerId: number;
  vehicleId: number;
  status: string;
  listedPrice: number;
  plate: string;
  model: string;
  modelLabel?: string;
  source: string;
}

export interface AdminSearchResults {
  vehicles: Vehicle[];
  contracts: Contract[];
  dealers: DealerSummary[];
  employees: Employee[];
  inventory: AdminInventoryHit[];
}

export interface DealerSnapshot {
  dealer: DealerSummary;
  me: { identifier: string; id: number; name: string; role: string; permissions?: Record<string, boolean> | null };
  permissions: Record<string, boolean>;
  report?: StatsReport | null;
  negotiations: Negotiation[];
  contracts: Contract[];
  employees: Employee[];
  finance?: {
    balance: number;
    movements: Movement[];
    commissions: Commission[];
    totals: Record<string, { total: number; count: number }>;
  } | null;
  inventory: { items: InventoryItem[]; total: number };
  nearby: NearbyPlayer[];
  config: {
    currency: string;
    roles: string[];
    permissionLabels: Record<string, string>;
    paymentMethods: string[];
  };
}

export interface CreatorDealer {
  summary: DealerSummary;
  draft: DealerProfile;
  raw: DealerProfile & { status: string; publishedAt?: number; hasDraft: boolean };
  slots: Slot[];
}

export interface ModelEntry {
  model: string;
  label: string;
  category?: string;
  price?: number;
}

export interface CreatorState {
  dealers: CreatorDealer[];
  models: ModelEntry[];
  photos: { model: string; url: string }[];
  config: {
    roles: string[];
    permissionLabels: Record<string, string>;
    defaultCommission: CommissionRule;
    defaultSettings: DealerSettings;
    limits: { maxDealers: number; maxSlotsPerDealer: number; maxEmployeesPerDealer: number };
    currency: string;
    /** True when an external society resource holds the business money. */
    usesSocietyAccount?: boolean;
    categories: string[];
  };
}

export interface CatalogResponse {
  dealer: { id: number; name: string; description?: string; logo?: string; accent?: string; location?: Coords | null; attention?: Coords | null };
  items: InventoryItem[];
  open: boolean;
  autoSaleEnabled: boolean;
  autoBuyEnabled: boolean;
  autoSale?: { enabled: boolean; discountPercent: number; maxOwned: number };
  autoBuy?: { enabled: boolean; maxPrice: number };
}

export interface Person {
  src: number;
  identifier: string;
  name: string;
}

export interface CatalogItem {
  id: number;
  dealerId: number;
  status: string;
  source: string;
  listedPrice: number;
  ageDays: number;
  dealer: { id: number; name: string; description?: string; logo?: string; accent?: string; location?: Coords | null; attention?: Coords | null };
  vehicle: Vehicle;
  valuation: Valuation;
  autoSale: boolean;
  autoSalePrice?: number;
  autoSaleMethod?: 'bank' | 'cash';
  ownedByViewer?: boolean;
  display: DealerSettings['display'];
  open: boolean;
}

export interface ExhibitionSlot {
  slotId: number;
  code: string;
  coords: Coords;
  heading: number;
  inventoryId: number;
  source: string;
  status: string;
  vehicle: Vehicle & { listedPrice: number; minPrice: number };
}

export interface ExhibitionDealer {
  id: number;
  name: string;
  logo?: string;
  accent?: string;
  attention?: Coords | null;
  open: boolean;
  autoSaleEnabled: boolean;
  display: DealerSettings['display'];
  slots: ExhibitionSlot[];
}

export interface HistoryData {
  vehicleId: number;
  plate: string;
  model: string;
  modelLabel: string;
  events: VehicleEvent[];
  total: number;
  transfers?: number;
  plates?: PlateEntry[];
  registrationStatus?: string;
  transferStatus?: string;
  role?: string;
  listedPrice?: number;
  available?: boolean;
  dealerId?: number;
  ownerName?: string;
}

export interface AutoBuyQuote {
  dealerId: number;
  dealerName: string;
  estimate: Valuation;
  offer: number;
  accepted: boolean;
}
