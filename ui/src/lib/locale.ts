// Active display locale for pure helpers. `services/i18n.ts` updates it from the handshake.
let locale = 'en';

export function getActiveLocale(): string {
  return locale;
}

export function setActiveLocale(next: string): void {
  if (next) locale = next;
}
