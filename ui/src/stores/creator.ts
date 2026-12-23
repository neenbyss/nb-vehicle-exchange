import { createStore } from '@/stores/createStore';
import { call, showError, showKey } from '@/stores/session';
import { request } from '@/services/transport';
import type { CommissionRule, CreatorDealer, CreatorState, DealerProfile, DealerSettings, Slot } from '@/types/api';

interface CreatorStoreState {
  data: CreatorState | null;
  loading: boolean;
  error: string;
  selectedId: number | null;
  editing: DealerProfile | null;
  slots: { id?: number; code?: string; coords: { x: number; y: number; z: number; heading?: number }; heading?: number }[];
  dirty: boolean;
  placing: boolean;
  placementError: string;
  tab: string;
  busy: boolean;
}

export const creator = createStore<CreatorStoreState>({
  data: null,
  loading: false,
  error: '',
  selectedId: null,
  editing: null,
  slots: [],
  dirty: false,
  placing: false,
  placementError: '',
  tab: 'general',
  busy: false,
});

let chain: Promise<unknown> = Promise.resolve();

async function guarded<T>(work: () => Promise<T>): Promise<T | null> {
  const run = chain.then(async () => {
    creator.set({ busy: true });
    try {
      return await work();
    } catch (error) {
      showError(error);
      return null;
    } finally {
      creator.set({ busy: false });
    }
  });
  chain = run.catch(() => null);
  return run;
}

function clone<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

export async function loadCreator(): Promise<void> {
  creator.set({ loading: true, error: '' });
  try {
    const data = await call<CreatorState>('creatorState');
    creator.set({ data, loading: false });
  } catch (error) {
    creator.set({ loading: false, error: (error as Error).message });
  }
}

function editingFrom(dealer: CreatorDealer): { editing: DealerProfile; slots: CreatorStoreState['slots'] } {
  const profile = clone(dealer.draft);
  const slots = (profile.slots && profile.slots.length > 0 ? profile.slots : dealer.slots.map((slot: Slot) => ({ id: slot.id, code: slot.code, coords: slot.coords!, heading: slot.heading }))).map((slot) => ({
    id: slot.id, code: slot.code, coords: { ...slot.coords }, heading: slot.heading ?? slot.coords.heading ?? 0,
  }));
  return { editing: profile, slots };
}

export function selectDealer(dealerId: number | null): void {
  const data = creator.get().data;
  if (!dealerId || !data) {
    creator.set({ selectedId: null, editing: null, slots: [], dirty: false, tab: 'general', placementError: '' });
    return;
  }
  const dealer = data.dealers.find((entry) => entry.summary.id === dealerId);
  if (!dealer) return;
  const { editing, slots } = editingFrom(dealer);
  creator.set({ selectedId: dealerId, editing, slots, dirty: false, tab: 'general', placementError: '' });
}

export function setTab(tab: string): void {
  creator.set({ tab });
}

export function patchEditing(patch: Partial<DealerProfile>): void {
  const current = creator.get().editing;
  if (!current) return;
  creator.set({ editing: { ...current, ...patch }, dirty: true });
}

export function patchSettings(patch: Partial<DealerSettings>): void {
  const current = creator.get().editing;
  if (!current) return;
  creator.set({ editing: { ...current, settings: { ...current.settings, ...patch } }, dirty: true });
}

export function patchCommission(patch: Partial<CommissionRule>): void {
  const current = creator.get().editing;
  if (!current) return;
  creator.set({ editing: { ...current, settings: { ...current.settings, commission: { ...current.settings.commission, ...patch } } }, dirty: true });
}

export async function createDealer(name: string, description: string): Promise<boolean> {
  const result = await guarded(async () => {
    const response = await call<{ dealer: { id: number } }>('creatorCreate', { name, description });
    showKey('notify.dealer_created');
    await loadCreator();
    selectDealer(response.dealer.id);
    return true;
  });
  return result !== null;
}

export async function saveDraft(): Promise<boolean> {
  const state = creator.get();
  if (!state.selectedId || !state.editing) return false;
  const result = await guarded(async () => {
    await call('creatorSaveDraft', { dealerId: state.selectedId, profile: { ...state.editing, slots: state.slots } });
    showKey('notify.draft_saved');
    creator.set({ dirty: false });
    await loadCreator();
    return true;
  });
  return result !== null;
}

export async function publishDealer(): Promise<boolean> {
  const state = creator.get();
  if (!state.selectedId || !state.editing) return false;
  const result = await guarded(async () => {
    await call('creatorPublish', { dealerId: state.selectedId, profile: { ...state.editing, slots: state.slots } });
    showKey('notify.dealer_published');
    creator.set({ dirty: false });
    await loadCreator();
    selectDealer(state.selectedId);
    return true;
  });
  return result !== null;
}

export async function disableDealer(dealerId: number): Promise<boolean> {
  const result = await guarded(async () => {
    await call('creatorDisable', { dealerId });
    showKey('notify.dealer_disabled');
    await loadCreator();
    return true;
  });
  return result !== null;
}

export async function enableDealer(dealerId: number): Promise<boolean> {
  const result = await guarded(async () => {
    await call('creatorEnable', { dealerId });
    showKey('notify.dealer_enabled');
    await loadCreator();
    return true;
  });
  return result !== null;
}

export async function duplicateDealer(dealerId: number): Promise<boolean> {
  const result = await guarded(async () => {
    const response = await call<{ dealer: { id: number } }>('creatorDuplicate', { dealerId });
    showKey('notify.dealer_duplicated');
    await loadCreator();
    selectDealer(response.dealer.id);
    return true;
  });
  return result !== null;
}

export function updateSlot(index: number, patch: Partial<CreatorStoreState['slots'][number]>): void {
  const slots = creator.get().slots.map((slot, i) => (i === index ? { ...slot, ...patch } : slot));
  creator.set({ slots, dirty: true });
}

export function removeSlot(index: number): void {
  const slots = creator.get().slots.filter((_, i) => i !== index);
  creator.set({ slots, dirty: true });
}

export function addSlotManual(coords: { x: number; y: number; z: number; heading?: number }, code?: string): void {
  const slots = [...creator.get().slots, { code: code || `S${String(creator.get().slots.length + 1).padStart(2, '0')}`, coords, heading: coords.heading ?? 0 }];
  creator.set({ slots, dirty: true });
}

export async function startPlacement(model: string): Promise<void> {
  if (creator.get().placing) return;
  // Set before asking: the model can take seconds to load and a second click must not start another placement.
  creator.set({ placing: true, placementError: '' });
  try {
    await request('placementStart', { model });
  } catch (error) {
    const code = (error as Error).message || 'unknown';
    creator.set({ placing: false, placementError: code === 'placement_cancelled' ? '' : code });
  }
}

export function onPlacementResult(result: { ok: boolean; coords?: { x: number; y: number; z: number; heading?: number }; model?: string; error?: string }): void {
  if (!result || !result.ok || !result.coords) {
    creator.set({ placing: false, placementError: result?.error || '' });
    return;
  }
  const slots = [...creator.get().slots, {
    code: `S${String(creator.get().slots.length + 1).padStart(2, '0')}`,
    coords: { ...result.coords, heading: result.coords.heading ?? 0 },
    heading: result.coords.heading ?? 0,
  }];
  creator.set({ placing: false, slots, dirty: true });
  showKey('notify.slot_placed');
}

export function resetCreator(): void {
  creator.set({ data: null, selectedId: null, editing: null, slots: [], dirty: false, placing: false, tab: 'general', error: '' });
}

export { showError };
