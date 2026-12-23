import { createStore } from '@/stores/createStore';
import { call, showError, showKey } from '@/stores/session';
import type { AdminSearchResults, AdminSnapshot, AuditEntry, Contract, Movement, Operation, Vehicle } from '@/types/api';

interface AdminState {
  snapshot: AdminSnapshot | null;
  loading: boolean;
  error: string;
  section: string;
  query: string;
  searching: boolean;
  results: AdminSearchResults | null;
  vehicles: Vehicle[];
  vehicleTotal: number;
  vehicleSearch: string;
  vehicleDetail: Vehicle | null;
  contracts: Contract[];
  contractTotal: number;
  contractFilters: Record<string, string>;
  contractDetail: Contract | null;
  audit: AuditEntry[];
  operations: Operation[];
  movements: Movement[];
  movementDealerId: number | null;
  busy: boolean;
}

export const admin = createStore<AdminState>({
  snapshot: null,
  loading: false,
  error: '',
  section: 'overview',
  query: '',
  searching: false,
  results: null,
  vehicles: [],
  vehicleTotal: 0,
  vehicleSearch: '',
  vehicleDetail: null,
  contracts: [],
  contractTotal: 0,
  contractFilters: {},
  contractDetail: null,
  audit: [],
  operations: [],
  movements: [],
  movementDealerId: null,
  busy: false,
});

let chain: Promise<unknown> = Promise.resolve();

async function guarded<T>(work: () => Promise<T>): Promise<T | null> {
  const run = chain.then(async () => {
    admin.set({ busy: true });
    try {
      return await work();
    } catch (error) {
      showError(error);
      return null;
    } finally {
      admin.set({ busy: false });
    }
  });
  chain = run.catch(() => null);
  return run;
}

export async function loadAdmin(section?: string): Promise<void> {
  admin.set({ loading: true, error: '', ...(section ? { section } : {}) });
  try {
    const snapshot = await call<AdminSnapshot>('adminSnapshot');
    admin.set({ snapshot, loading: false, vehicles: snapshot.vehicles, vehicleTotal: snapshot.vehicleTotal, contracts: snapshot.contracts, contractTotal: snapshot.contractTotal, audit: snapshot.audit, operations: snapshot.operations });
  } catch (error) {
    admin.set({ loading: false, error: (error as Error).message });
  }
}

export function setAdminSection(section: string): void {
  admin.set({ section });
}

let searchRequest = 0;

export async function runSearch(query: string): Promise<void> {
  const request = ++searchRequest;
  admin.set({ query });
  if (query.trim().length < 2) {
    admin.set({ results: null, searching: false });
    return;
  }
  admin.set({ searching: true });
  await guarded(async () => {
    // Keys typed while another call was in flight queue up here; only the latest text is worth sending.
    if (request !== searchRequest) return;
    try {
      const results = await call<AdminSearchResults>('adminSearch', { query });
      if (request === searchRequest) admin.set({ results });
    } finally {
      if (request === searchRequest) admin.set({ searching: false });
    }
  });
}

export async function loadAdminVehicles(search?: string): Promise<void> {
  const term = search ?? admin.get().vehicleSearch;
  admin.set({ vehicleSearch: term });
  await guarded(async () => {
    const result = await call<{ vehicles: Vehicle[]; total: number }>('adminVehicles', { search: term || undefined, limit: 60 });
    admin.set({ vehicles: result.vehicles, vehicleTotal: result.total });
  });
}

export async function openAdminVehicle(vehicleId: number): Promise<void> {
  await guarded(async () => {
    const detail = await call<Vehicle>('adminVehicleDetail', { vehicleId });
    admin.set({ vehicleDetail: detail, section: 'vehicleDetail' });
  });
}

async function refreshVehicle(vehicleId: number): Promise<void> {
  const state = admin.get();
  if (state.vehicleDetail?.id === vehicleId) {
    try {
      admin.set({ vehicleDetail: await call<Vehicle>('adminVehicleDetail', { vehicleId }) });
    } catch {
      /* ignore */
    }
  }
  await loadAdminVehicles();
}

export async function plateChange(vehicleId: number, plate: string, reason: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminPlateChange', { vehicleId, plate, reason });
    showKey('notify.plate_changed');
    return true;
  });
  if (result === null) return false;
  await refreshVehicle(vehicleId);
  return true;
}

export async function correctVehicle(vehicleId: number, fields: Record<string, unknown>, reason: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminVehicleCorrect', { vehicleId, reason, ...fields });
    showKey('notify.vehicle_corrected');
    return true;
  });
  if (result === null) return false;
  await refreshVehicle(vehicleId);
  return true;
}

export async function importVehicle(plate: string, ownerIdentifier: string, ownerName: string): Promise<boolean> {
  const vehicleId = await guarded(async () => {
    const response = await call<{ vehicleId: number }>('adminVehicleImport', { plate, ownerIdentifier, ownerName });
    showKey('notify.vehicle_imported');
    return response.vehicleId;
  });
  if (vehicleId === null) return false;
  await loadAdminVehicles();
  await openAdminVehicle(vehicleId);
  return true;
}

export async function setVehiclePhoto(vehicleId: number, url: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminVehiclePhoto', { vehicleId, url });
    showKey('notify.photo_saved');
    return true;
  });
  if (result === null) return false;
  await refreshVehicle(vehicleId);
  return true;
}

export async function loadAdminContracts(filters?: Record<string, string>): Promise<void> {
  const next = filters ?? admin.get().contractFilters;
  admin.set({ contractFilters: next });
  await guarded(async () => {
    const payload: Record<string, unknown> = { limit: 60 };
    for (const [key, value] of Object.entries(next)) if (value) payload[key] = value;
    const result = await call<{ contracts: Contract[]; total: number }>('adminContracts', payload);
    admin.set({ contracts: result.contracts, contractTotal: result.total });
  });
}

export async function openAdminContract(contractId: number): Promise<void> {
  await guarded(async () => {
    const contract = await call<Contract>('adminContractDetail', { contractId });
    admin.set({ contractDetail: contract, section: 'contractDetail' });
  });
}

export async function correctContract(contractId: number, changes: { notes?: string; paymentMethod?: string }, reason: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminContractCorrect', { contractId, reason, ...changes });
    showKey('notify.contract_corrected');
    const detail = await call<Contract>('adminContractDetail', { contractId });
    admin.set({ contractDetail: detail });
    return true;
  });
  if (result === null) return false;
  await loadAdminContracts();
  return true;
}

export async function loadAudit(filters: Record<string, string> = {}): Promise<void> {
  await guarded(async () => {
    const payload: Record<string, unknown> = { limit: 80 };
    for (const [key, value] of Object.entries(filters)) if (value) payload[key] = value;
    const result = await call<{ entries: AuditEntry[]; total: number }>('adminAudit', payload);
    admin.set({ audit: result.entries });
  });
}

export async function loadOperations(): Promise<void> {
  await guarded(async () => {
    const result = await call<{ operations: Operation[] }>('adminOperations');
    admin.set({ operations: result.operations });
  });
}

export async function retryOperation(key: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminRetryOperation', { key });
    showKey('notify.operation_retried');
    return true;
  });
  if (result === null) return false;
  await loadOperations();
  await loadAdmin();
  return true;
}

export async function adjustFunds(dealerId: number, amount: number, reason: string): Promise<boolean> {
  const result = await guarded(async () => {
    await call('adminAdjustFunds', { dealerId, amount, reason });
    showKey('notify.funds_adjusted');
    return true;
  });
  if (result === null) return false;
  await loadAdmin();
  await loadMovements(dealerId);
  return true;
}

export async function loadMovements(dealerId: number, filters: Record<string, string> = {}): Promise<void> {
  admin.set({ movementDealerId: dealerId });
  await guarded(async () => {
    const payload: Record<string, unknown> = { dealerId, limit: 100 };
    for (const [key, value] of Object.entries(filters)) if (value) payload[key] = value;
    const result = await call<{ movements: Movement[]; total: number }>('adminMovements', payload);
    admin.set({ movements: result.movements, section: 'movements' });
  });
}

export async function reverseMovement(movementId: number, reason: string): Promise<boolean> {
  const state = admin.get();
  const result = await guarded(async () => {
    await call('adminReverseMovement', { movementId, reason });
    showKey('notify.movement_reversed');
    return true;
  });
  if (result === null) return false;
  if (state.movementDealerId) await loadMovements(state.movementDealerId);
  return true;
}

export function resetAdmin(): void {
  admin.set({ snapshot: null, section: 'overview', results: null, vehicleDetail: null, contractDetail: null, error: '' });
}
