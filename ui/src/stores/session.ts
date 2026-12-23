import { createStore } from '@/stores/createStore';
import { inGame, request } from '@/services/transport';
import { setMessages } from '@/services/i18n';
import { setCurrency } from '@/lib/format';
import type { Handshake, OpenContext, PublicConfig, View } from '@/types/api';

export type ModalName = 'help' | 'confirm' | null;

interface SessionState {
  config: PublicConfig | null;
  view: View;
  context: OpenContext | null;
  open: boolean;
  loading: boolean;
  message: string;
  messageTone: 'error' | 'success' | 'info';
  modal: ModalName;
  modalPayload: Record<string, unknown> | null;
  localeVersion: number;
  version: number;
}

export const session = createStore<SessionState>({
  config: null,
  view: 'player',
  context: null,
  open: false,
  loading: false,
  message: '',
  messageTone: 'info',
  modal: null,
  modalPayload: null,
  localeVersion: 0,
  version: 0,
});

const errorKey = (error: unknown): string => {
  const code = (error as Error)?.message || 'unknown';
  return code.startsWith('errors.') ? code : 'errors.' + code;
};

/** Calls one server operation through the NUI bridge and returns its data or throws Error(code). */
export async function call<T>(operation: string, payload: unknown = {}): Promise<T> {
  return request<T>(operation, payload);
}

export function notify(key: string, tone: 'error' | 'success' | 'info' = 'info'): void {
  session.set({ message: key, messageTone: tone });
}

export function clearMessage(): void {
  if (session.get().message) session.set({ message: '' });
}

export function showError(error: unknown): void {
  session.set({ message: errorKey(error), messageTone: 'error' });
}

export function showKey(key: string, tone: 'error' | 'success' | 'info' = 'success'): void {
  session.set({ message: key, messageTone: tone });
}

export async function initialize(): Promise<void> {
  try {
    const handshake = await request<Handshake>('initialized');
    setMessages(handshake.locale, handshake.messages);
    setCurrency(handshake.config.currency || '$');
    session.set({ config: handshake.config });
    if (import.meta.env.DEV && !inGame) {
      const { previewView } = await import('@/dev/mock');
      openView(previewView());
    }
  } catch {
    session.set({ message: 'errors.unknown', messageTone: 'error' });
  }
}

export function applyLocale(locale: string, messages: Record<string, string>): void {
  setMessages(locale, messages);
  session.set((state) => ({ localeVersion: state.localeVersion + 1 }));
}

export function openView(view: View, context: OpenContext | null = null): void {
  session.set((state) => ({ view, context, open: true, version: state.version + 1, message: '' }));
}

export function closeSession(): void {
  session.set({ open: false, modal: null, modalPayload: null, context: null });
}

export function closeTop(): void {
  if (session.get().modal) {
    session.set({ modal: null, modalPayload: null });
    return;
  }
  closeSession();
  void request('close').catch(() => {});
}

export function openHelp(): void {
  session.set({ modal: 'help', modalPayload: null });
}

export function askConfirm(payload: { titleKey: string; bodyKey: string; confirmKey: string; danger?: boolean; action: string; args?: Record<string, unknown> }): void {
  session.set({ modal: 'confirm', modalPayload: payload });
}

export function dismissModal(): void {
  session.set({ modal: null, modalPayload: null });
}
