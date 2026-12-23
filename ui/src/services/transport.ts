import type { Envelope } from '@/types/api';

interface NuiWindow extends Window {
  GetParentResourceName?: () => string;
  invokeNative?: (name: string, value: string) => void;
}

const nui = window as NuiWindow;
const REQUEST_TIMEOUT_MS = 6000;
// Callbacks registered directly on the client; every other operation goes through the single `rpc` bridge.
const CLIENT_CALLBACKS = new Set(['initialized', 'close', 'placementStart', 'placementCancel']);

export const inGame = typeof nui.GetParentResourceName === 'function';

export const openExternal = inGame
  ? (url: string): void => nui.invokeNative?.('openUrl', url)
  : undefined;

export async function request<T>(operation: string, payload: unknown = {}): Promise<T> {
  if (!nui.GetParentResourceName) {
    if (!import.meta.env.DEV) throw Error('unknown');
    const { mockRequest } = await import('@/dev/mock');
    return mockRequest<T>(operation, payload);
  }

  const resource = nui.GetParentResourceName();
  const local = CLIENT_CALLBACKS.has(operation);
  const url = local ? `https://${resource}/${operation}` : `https://${resource}/rpc`;
  const body = local ? payload : { operation, payload };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body ?? {}),
      signal: controller.signal,
    });
    if (!response.ok) throw Error('unknown');
    const envelope: Envelope<T> = await response.json();
    if (!envelope.success) throw Error(envelope.error || 'unknown');
    return envelope.data as T;
  } catch (error) {
    if (controller.signal.aborted) throw Error('timeout');
    throw error;
  } finally {
    clearTimeout(timer);
  }
}
