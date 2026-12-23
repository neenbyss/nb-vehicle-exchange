import { createStore } from '@/stores/createStore';
import { call, showError, showKey } from '@/stores/session';
import type {
  Contract, DealerProfile, DealerSettings, DealerSnapshot, Employee, EmployeeEvent, InventoryItem, Movement, Negotiation, StatsEmployee, StatsReport, Vehicle,
} from '@/types/api';

interface DealerState {
  dealerId: number | null;
  snapshot: DealerSnapshot | null;
  loading: boolean;
  error: string;
  section: string;
  inventory: InventoryItem[];
  inventoryTotal: number;
  inventoryFilters: { status: string; search: string; category: string; sort: string };
  inventoryDetail: InventoryItem | null;
  employeeDetail: { employee: Employee; events: EmployeeEvent[]; commissions: DealerSnapshot['finance'] extends infer F ? (F extends { commissions: infer C } ? C : never) : never; contracts: Contract[] } | null;
  report: StatsReport | null;
  statsEmployees: StatsEmployee[];
  period: string;
  from: string;
  to: string;
  finance: { balance: number; movements: Movement[]; commissions: DealerSnapshot['finance'] extends infer F ? (F extends { commissions: infer C } ? C : never) : never; totals: Record<string, { total: number; count: number }> } | null;
  contract: Contract | null;
  busy: boolean;
}

export const dealer = createStore<DealerState>({
  dealerId: null,
  snapshot: null,
  loading: false,
  error: '',
  section: 'overview',
  inventory: [],
  inventoryTotal: 0,
  inventoryFilters: { status: '', search: '', category: '', sort: 'newest' },
  inventoryDetail: null,
  employeeDetail: null,
  report: null,
  statsEmployees: [],
  period: 'today',
  from: '',
  to: '',
  finance: null,
  contract: null,
  busy: false,
});

let chain: Promise<unknown> = Promise.resolve();

async function guarded<T>(work: () => Promise<T>): Promise<T | null> {
  const run = chain.then(async () => {
    dealer.set({ busy: true });
    try {
      return await work();
    } catch (error) {
      showError(error);
      return null;
    } finally {
      dealer.set({ busy: false });
    }
  });
  chain = run.catch(() => null);
  return run;
}

function periodRange(state: DealerState): Record<string, unknown> {
  const payload: Record<string, unknown> = { period: state.period };
  if (state.period === 'custom') {
    if (state.from) payload.from = Math.floor(new Date(`${state.from}T00:00:00`).getTime() / 1000);
    if (state.to) payload.to = Math.floor(new Date(`${state.to}T23:59:59`).getTime() / 1000);
  }
  return payload;
}

export async function loadDealer(dealerId: number, section?: string): Promise<void> {
  dealer.set({ dealerId, loading: true, error: '', snapshot: null, ...(section ? { section } : {}) });
  try {
    const state = dealer.get();
    const snapshot = await call<DealerSnapshot>('dealerSnapshot', { dealerId, ...periodRange(state) });
    // Another dealership may have been opened while this one was loading.
    if (dealer.get().dealerId !== dealerId) return;
    dealer.set({ snapshot, loading: false, report: snapshot.report || null, finance: snapshot.finance || null });
    await loadInventory();
  } catch (error) {
    if (dealer.get().dealerId !== dealerId) return;
    dealer.set({ loading: false, error: (error as Error).message });
  }
}

export function setDealerSection(section: string): void {
  dealer.set({ section });
}

let inventoryRequest = 0;

export async function loadInventory(filters?: Partial<DealerState['inventoryFilters']>): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  const next = { ...state.inventoryFilters, ...(filters || {}) };
  dealer.set({ inventoryFilters: next });
  const request = ++inventoryRequest;
  await guarded(async () => {
    if (request !== inventoryRequest) return;
    const payload: Record<string, unknown> = { dealerId: state.dealerId, limit: 100 };
    if (next.status) payload.status = next.status;
    if (next.search) payload.search = next.search;
    if (next.category) payload.category = next.category;
    if (next.sort && next.sort !== 'newest') payload.sort = next.sort;
    const result = await call<{ items: InventoryItem[]; total: number }>('dealerInventory', payload);
    dealer.set({ inventory: result.items, inventoryTotal: result.total });
  });
}

export async function openInventoryItem(inventoryId: number): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  await guarded(async () => {
    const detail = await call<InventoryItem>('dealerInventoryDetail', { dealerId: state.dealerId, inventoryId });
    dealer.set({ inventoryDetail: detail, section: 'inventoryDetail' });
  });
}

export async function refreshDealer(): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  try {
    const snapshot = await call<DealerSnapshot>('dealerSnapshot', { dealerId: state.dealerId, ...periodRange(state) });
    dealer.set({ snapshot, report: snapshot.report || dealer.get().report, finance: snapshot.finance || dealer.get().finance });
  } catch (error) {
    showError(error);
  }
}

async function mutate(work: () => Promise<unknown>, successKey: string, extra?: () => Promise<void>): Promise<boolean> {
  const result = await guarded(async () => {
    await work();
    showKey(successKey);
    await refreshDealer();
    return true;
  });
  if (result === null) return false;
  // These queue their own requests: awaiting them inside the block above would wait on itself forever.
  await loadInventory();
  if (extra) await extra();
  return true;
}

export async function dealerPurchaseOffer(payload: { vehicleId: number; playerIdentifier: string; price: number; note?: string }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerPurchaseOffer', { dealerId: state.dealerId, ...payload }), 'notify.dealer_offer_sent');
}

export interface ConsignmentDraft {
  vehicleId: number;
  listedPrice: number;
  minPrice: number;
  commissionPercent: number;
  durationDays: number;
}

/** Returns the agreement's document id so the employee can sign it right away. */
export async function createConsignment(payload: ConsignmentDraft): Promise<number | null> {
  const state = dealer.get();
  if (!state.dealerId) return null;
  let contractId: number | null = null;
  await mutate(async () => {
    contractId = (await call<{ contractId: number }>('createConsignment', { dealerId: state.dealerId, ...payload })).contractId;
  }, 'notify.consignment_created');
  return contractId;
}

export async function dealerSaleOffer(payload: { inventoryId: number; buyerIdentifier: string; price: number; note?: string; paymentMethod: string }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerSaleOffer', { dealerId: state.dealerId, ...payload }), 'notify.dealer_offer_sent');
}

export async function dealerNegotiationAction(negotiationId: number, action: 'accept' | 'reject' | 'cancel' | 'approve', amount?: number, note?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  const key = action === 'accept' ? 'notify.offer_accepted' : action === 'approve' ? 'notify.approved' : action === 'reject' ? 'notify.offer_rejected' : 'notify.negotiation_cancelled';
  return mutate(() => call('dealerNegotiationAction', { dealerId: state.dealerId, negotiationId, action, amount, note }), key);
}

export async function dealerCounter(negotiationId: number, amount: number, note?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  const negotiation = state.snapshot?.negotiations.find((item) => item.id === negotiationId);
  if (!negotiation) return false;
  // Countering from the dealership panel uses the player-side endpoint: the server resolves the employee side.
  return mutate(() => call('counterOffer', { negotiationId, amount, note }), 'notify.counter_sent');
}

export async function hireEmployee(payload: { targetSrc?: number; identifier?: string; name?: string; role: string }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerHire', { dealerId: state.dealerId, ...payload }), 'notify.employee_hired');
}

export async function updateEmployee(employeeId: number, payload: { role?: string; permissions?: Record<string, boolean> }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerUpdateEmployee', { dealerId: state.dealerId, employeeId, ...payload }), 'notify.employee_updated');
}

export async function suspendEmployee(employeeId: number, suspended: boolean): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerSuspendEmployee', { dealerId: state.dealerId, employeeId, suspended }), suspended ? 'notify.employee_suspended' : 'notify.employee_reactivated');
}

export async function fireEmployee(employeeId: number, reason?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerFireEmployee', { dealerId: state.dealerId, employeeId, reason }), 'notify.employee_fired', async () => {
    if (dealer.get().employeeDetail?.employee.id === employeeId) await loadEmployeeDetail(employeeId);
  });
}

export async function loadEmployeeDetail(employeeId: number): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  await guarded(async () => {
    const detail = await call<NonNullable<DealerState['employeeDetail']>>('dealerEmployeeDetail', { dealerId: state.dealerId, employeeId });
    dealer.set({ employeeDetail: detail, section: 'employeeDetail' });
  });
}

export async function updateInventoryPrice(inventoryId: number, listedPrice: number, minPrice: number): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerUpdatePrice', { dealerId: state.dealerId, inventoryId, listedPrice, minPrice }), 'notify.price_updated', async () => {
    if (dealer.get().inventoryDetail?.id === inventoryId) await reloadInventoryDetail(inventoryId);
  });
}

export async function withdrawInventoryItem(inventoryId: number, reason?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerWithdrawInventory', { dealerId: state.dealerId, inventoryId, reason }), 'notify.inventory_withdrawn');
}

export async function reloadInventoryDetail(inventoryId: number): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  try {
    const detail = await call<InventoryItem>('dealerInventoryDetail', { dealerId: state.dealerId, inventoryId });
    dealer.set({ inventoryDetail: detail });
  } catch {
    /* item may be gone */
  }
}

export async function assignSlot(inventoryId: number, slotId: number | null): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerAssignSlot', { dealerId: state.dealerId, inventoryId, slotId: slotId || 0 }), 'notify.slot_assigned', async () => {
    if (dealer.get().inventoryDetail?.id === inventoryId) await reloadInventoryDetail(inventoryId);
  });
}

export async function addDealerSlot(payload: { code?: string; coords: { x: number; y: number; z: number; heading?: number }; heading?: number }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerAddSlot', { dealerId: state.dealerId, ...payload }), 'notify.slot_added');
}

export async function updateDealerSlot(slotId: number, payload: { code?: string; coords?: { x: number; y: number; z: number; heading?: number }; heading?: number }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerUpdateSlot', { dealerId: state.dealerId, slotId, ...payload }), 'notify.slot_updated');
}

export async function removeDealerSlot(slotId: number): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerRemoveSlot', { dealerId: state.dealerId, slotId }), 'notify.slot_removed');
}

export async function payCommissions(ids: number[]): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerPayCommissions', { dealerId: state.dealerId, ids }), 'notify.commissions_paid', async () => {
    await loadFinance();
  });
}

export async function withdrawFunds(amount: number, reason?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerWithdrawFunds', { dealerId: state.dealerId, amount, reason }), 'notify.funds_withdrawn', async () => {
    await loadFinance();
  });
}

export async function loadFinance(filters: { type?: string } = {}): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  await guarded(async () => {
    const payload: Record<string, unknown> = { dealerId: state.dealerId, limit: 120 };
    if (filters.type) payload.type = filters.type;
    const finance = await call<NonNullable<DealerState['finance']>>('dealerFinance', payload);
    dealer.set({ finance });
  });
}

export async function loadStats(): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  await guarded(async () => {
    const result = await call<{ report: StatsReport; employees: StatsEmployee[] }>('dealerStats', { dealerId: state.dealerId, ...periodRange(state) });
    dealer.set({ report: result.report, statsEmployees: result.employees });
  });
}

export async function setPeriod(period: string, from?: string, to?: string): Promise<void> {
  dealer.set((state) => ({ period, from: from ?? state.from, to: to ?? state.to }));
  await loadStats();
}

export async function updateSettings(settings: Partial<DealerSettings>, reason?: string): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerUpdateSettings', { dealerId: state.dealerId, settings, reason }), 'notify.settings_saved');
}

export async function updateProfile(payload: { name: string; description: string; logo?: string; accent?: string; attention?: { x: number; y: number; z: number; heading?: number } }): Promise<boolean> {
  const state = dealer.get();
  if (!state.dealerId) return false;
  return mutate(() => call('dealerUpdateProfile', { dealerId: state.dealerId, ...payload }), 'notify.profile_saved');
}

export async function signDealerContract(contractId: number): Promise<boolean> {
  const result = await guarded(async () => {
    const response = await call<{ completed: boolean; contract: Contract }>('signContract', { contractId });
    showKey(response.completed ? 'notify.contract_completed' : 'notify.signature_saved');
    await refreshDealer();
    const state = dealer.get();
    if (state.contract && state.contract.id === contractId && state.dealerId) {
      dealer.set({ contract: await call<Contract>('dealerContract', { dealerId: state.dealerId, contractId }) });
    }
    return true;
  });
  return result !== null;
}

export async function openDealerContract(contractId: number): Promise<void> {
  const state = dealer.get();
  if (!state.dealerId) return;
  await guarded(async () => {
    const contract = await call<Contract>('dealerContract', { dealerId: state.dealerId, contractId });
    dealer.set({ contract, section: 'contract' });
  });
}

export async function loadPlayerVehiclesForDealer(playerIdentifier: string): Promise<{ player: { identifier: string; name: string }; vehicles: Vehicle[]; settings: DealerSettings } | null> {
  const state = dealer.get();
  if (!state.dealerId) return null;
  return guarded(() => call('dealerPlayerVehicles', { dealerId: state.dealerId, playerIdentifier }));
}

export function resetDealer(): void {
  dealer.set({ dealerId: null, snapshot: null, section: 'overview', inventory: [], inventoryDetail: null, employeeDetail: null, report: null, contract: null, error: '' });
}

export type { DealerProfile };
