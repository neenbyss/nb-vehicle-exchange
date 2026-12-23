// ui/src/services/i18n.ts - the only text source in the NUI. Messages arrive from Lua in the `initialized` handshake.
import { setActiveLocale } from '@/lib/locale';

type Messages = Record<string, string>;
type Params = Record<string, string | number>;

let locale = 'en';
let messages: Messages = {};
const warned = new Set<string>();

export function setMessages(nextLocale: string, nextMessages: Messages): void {
  locale = nextLocale;
  messages = nextMessages;
  warned.clear();
  setActiveLocale(nextLocale);
}

export function getLocale(): string {
  return locale;
}

export function t(key: string, params?: Params): string {
  // A count of one uses the `<key>_one` wording when the locale has it.
  const singular = params && String(params.count) === '1' ? messages[`${key}_one`] : undefined;
  const text = singular ?? messages[key];
  if (text === undefined) {
    if (!warned.has(key)) {
      warned.add(key);
      console.warn(`missing locale key "${key}" (${locale})`);
    }
    return `[${key}]`;
  }
  if (!params) return text;
  return text.replace(/\{(\w+)\}/g, (match, name: string) =>
    params[name] === undefined ? match : String(params[name]),
  );
}

export const formatDate = (value: Date | number, options?: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat(locale, options).format(value);

export const formatNumber = (value: number, options?: Intl.NumberFormatOptions) =>
  new Intl.NumberFormat(locale, options).format(value);
