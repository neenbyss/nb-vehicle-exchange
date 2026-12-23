import { createStore } from '@/stores/createStore';
import { call, showError, showKey } from '@/stores/session';
import type {
  AutoBuyQuote, CatalogItem, CatalogResponse, Contract, DealerSummary, HistoryData, Negotiation, PlayerSnapshot, Vehicle,
} from '@/types/api';

interface PlayerState {
  snapshot: PlayerSnapshot | null;
  loading: boolean;
  screen: string;
  selectedVehicle: Vehicle | null;
  history: HistoryData | null;
  negotiation: Negotiation | null;
  contract: Contract | null;
  catalog: CatalogResponse | null;
  catalogItem: CatalogItem | null;
  quote: AutoBuyQuote | null;
  busy: boolean;
}

export const player = createStore<PlayerState>({
  snapshot: null,
  loading: false,
  screen: 'home',
  selectedVehicle: null,
  history: null,
  negotiation: null,
  contract: null,
  catalog: null,
  catalogItem: null,
  quote: null,
  busy: false,
});

let chain: Promise<unknown> = Promise.resolve();

/** Runs work after any previous request finishes, so a read is never dropped while another call is in flight. */
async function guarded<T>(work: () => Promise<T>): Promise<T | null> {
  const run = chain.then(async () => {
    player.set({ busy: true });
    try {
      return await work();
    } catch (error) {
      showError(error);
      return null;
    } finally {
      player.set({ busy: false });
    }
  });
  chain = run.catch(() => null);
  return run;
}

export async function loadPlayerSnapshot(): Promise<void> {
  player.set({ loading: true });
  try {
    const snapshot = await call<PlayerSnapshot>('playerSnapshot');
    player.set({ snapshot, loading: false });
  } catch (error) {
    player.set({ loading: false });
    showError(error);
  }
}

export function setScreen(screen: string): void {
  player.set({ screen });
}

export async function openVehicle(vehicleId: number): Promise<void> {
  await guarded(async () => {
    const detail = await call<Vehicle>('getVehicle', { vehicleId });
    const history = await call<HistoryData>('getHistory', { vehicleId });
    player.set({ selectedVehicle: detail, history, screen: 'vehicle', quote: null });
  });
}

export async function openNegotiation(negotiationId: number): Promise<void> {
  await guarded(async () => {
    const negotiation = await call<Negotiation>('getNegotiation', { negotiationId });
    player.set({ negotiation, screen: 'negotiation' });
  });
}

export async function openContract(contractId: number): Promise<void> {
  await guarded(async () => {
    const contract = await call<Contract>('getContract', { contractId });
    player.set({ contract, screen: 'contract' });
  });
}

export interface CatalogFilters {
  search: string;
  sort: string;
  category: string;
  maxPrice: string;
}

export const DEFAULT_CATALOG_FILTERS: CatalogFilters = { search: '', sort: 'newest', category: '', maxPrice: '' };

export async function openCatalog(dealerId: number, filters: CatalogFilters = DEFAULT_CATALOG_FILTERS): Promise<void> {
  const maxPrice = Math.floor(Number(filters.maxPrice));
  const payload = {
    dealerId, search: filters.search.trim(), sort: filters.sort, category: filters.category,
    ...(maxPrice > 0 ? { maxPrice } : {}),
  };
  await guarded(async () => {
    const catalog = await call<CatalogResponse>('listDealerCatalog', payload);
    player.set({ catalog, screen: 'catalog', catalogItem: null });
  });
}

export async function openCatalogItem(dealerId: number, inventoryId: number): Promise<void> {
  await guarded(async () => {
    const item = await call<CatalogItem>('getDealerCatalogItem', { inventoryId });
    player.set({ catalogItem: item, screen: 'catalogItem', quote: null });
  });
}

export async function loadVehicleHistory(vehicleId: number): Promise<void> {
  await guarded(async () => {
    const history = await call<HistoryData>('getHistory', { vehicleId });
    player.set({ history });
  });
}

async function afterMutation(refresh?: () => Promise<void>): Promise<void> {
  await loadPlayerSnapshot();
  if (refresh) await refresh();
}

export async function createOffer(payload: { vehicleId: number; buyerIdentifier: string; price: number; note?: string; paymentMethod: string }): Promise<boolean> {
  const result = await guarded(async () => {
    const response = await call<{ negotiationId: number }>('createPlayerOffer', payload);
    showKey('notify.offer_sent');
    await afterMutation();
    return response;
  });
  return result !== null;
}

export async function counterOffer(negotiationId: number, amount: number, note?: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call<{ negotiation: Negotiation }>('counterOffer', { negotiationId, amount, note });
    showKey('notify.counter_sent');
    await afterMutation(async () => {
      const current = player.get();
      if (current.screen === 'negotiation' && current.negotiation?.id === negotiationId) {
        const fresh = await call<Negotiation>('getNegotiation', { negotiationId });
        player.set({ negotiation: fresh });
      }
    });
    return true;
  });
  return result !== null;
}

export async function acceptOffer(negotiationId: number): Promise<{ contractId?: number; needsApproval?: boolean } | null> {
  return guarded(async () => {
    const response = await call<{ contractId?: number; number?: string; needsApproval?: boolean }>('acceptOffer', { negotiationId });
    showKey(response.needsApproval ? 'notify.sent_to_approval' : 'notify.offer_accepted');
    await afterMutation(async () => {
      const current = player.get();
      if (current.screen === 'negotiation' && current.negotiation?.id === negotiationId) {
        const fresh = await call<Negotiation>('getNegotiation', { negotiationId });
        player.set({ negotiation: fresh });
      }
    });
    return response;
  });
}

export async function rejectOffer(negotiationId: number): Promise<void> {
  await guarded(async () => {
    await call('rejectOffer', { negotiationId });
    showKey('notify.offer_rejected', 'info');
    await afterMutation(async () => {
      const fresh = await call<Negotiation>('getNegotiation', { negotiationId });
      player.set({ negotiation: fresh });
    });
  });
}

export async function cancelNegotiation(negotiationId: number): Promise<void> {
  await guarded(async () => {
    await call('cancelNegotiation', { negotiationId });
    showKey('notify.negotiation_cancelled', 'info');
    await afterMutation(async () => {
      const fresh = await call<Negotiation>('getNegotiation', { negotiationId });
      player.set({ negotiation: fresh });
    });
  });
}

export async function approveNegotiation(negotiationId: number): Promise<void> {
  await guarded(async () => {
    await call('approveNegotiation', { negotiationId });
    showKey('notify.approved');
    await afterMutation(async () => {
      const fresh = await call<Negotiation>('getNegotiation', { negotiationId });
      player.set({ negotiation: fresh });
    });
  });
}

export async function signContract(contractId: number): Promise<void> {
  await guarded(async () => {
    const response = await call<{ completed: boolean; contract: Contract }>('signContract', { contractId });
    showKey(response.completed ? 'notify.contract_completed' : 'notify.signature_saved');
    await afterMutation(async () => {
      const fresh = await call<Contract>('getContract', { contractId });
      player.set({ contract: fresh });
    });
  });
}

export async function autoBuyQuote(vehicleId: number, dealerId: number): Promise<void> {
  await guarded(async () => {
    const quote = await call<AutoBuyQuote>('autoBuyQuote', { vehicleId, dealerId });
    player.set({ quote });
  });
}

export async function autoBuyVehicle(vehicleId: number, dealerId: number): Promise<void> {
  await guarded(async () => {
    await call('autoBuyVehicle', { vehicleId, dealerId });
    showKey('notify.auto_buy_done');
    // The vehicle now belongs to the dealership, so its private file is no longer available to this player.
    player.set({ quote: null, selectedVehicle: null, history: null });
    await afterMutation();
  });
}

export async function buyFromCatalog(dealerId: number, inventoryId: number): Promise<void> {
  await guarded(async () => {
    await call('autoSaleBuy', { dealerId, inventoryId });
    showKey('notify.auto_sale_done');
    await afterMutation(async () => {
      const current = player.get();
      if (current.catalog) {
        const catalog = await call<CatalogResponse>('listDealerCatalog', { dealerId });
        player.set({ catalog });
      }
      if (current.catalogItem && current.catalogItem.id === inventoryId) {
        const item = await call<CatalogItem>('getDealerCatalogItem', { inventoryId });
        player.set({ catalogItem: item });
      }
    });
  });
}

export async function requestAttention(dealerId: number): Promise<void> {
  await guarded(async () => {
    const result = await call<{ notified: number; noStaff: boolean; autoSale: boolean }>('requestAttention', { dealerId });
    if (result.noStaff) showKey(result.autoSale ? 'notify.attention_auto' : 'notify.attention_none', 'info');
    else showKey('notify.attention_sent_short');
  });
}

export async function requestConsignmentEnd(inventoryId: number, reason?: string): Promise<void> {
  await guarded(async () => {
    await call('requestConsignmentEnd', { inventoryId, reason });
    showKey('notify.consignment_end_requested');
    await loadPlayerSnapshot();
  });
}

export async function syncVehicles(): Promise<void> {
  await guarded(async () => {
    const result = await call<{ imported: number }>('syncVehicles');
    showKey(result.imported > 0 ? 'notify.vehicles_imported' : 'notify.vehicles_synced', 'info');
    await loadPlayerSnapshot();
  });
}

export async function refreshPlayer(): Promise<void> {
  await loadPlayerSnapshot();
  const current = player.get();
  if (current.screen === 'negotiation' && current.negotiation) {
    try {
      player.set({ negotiation: await call<Negotiation>('getNegotiation', { negotiationId: current.negotiation.id }) });
    } catch {
      /* negotiation may have been removed */
    }
  }
  if (current.screen === 'contract' && current.contract) {
    try {
      player.set({ contract: await call<Contract>('getContract', { contractId: current.contract.id }) });
    } catch {
      /* ignore */
    }
  }
}

export function resetPlayer(): void {
  player.set({ snapshot: null, screen: 'home', selectedVehicle: null, history: null, negotiation: null, contract: null, catalog: null, catalogItem: null, quote: null });
}

export type { DealerSummary };
