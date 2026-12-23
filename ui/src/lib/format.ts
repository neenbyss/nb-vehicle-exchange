import { getActiveLocale } from '@/lib/locale';

let currencySymbol = '$';

export function setCurrency(symbol: string): void {
  if (symbol) currencySymbol = symbol;
}

function formatNumber(value: number, options?: Intl.NumberFormatOptions): string {
  return new Intl.NumberFormat(getActiveLocale(), options).format(value);
}

export function money(value: number | undefined | null): string {
  const amount = Math.round(Number(value) || 0);
  const sign = amount < 0 ? '-' : '';
  return `${sign}${currencySymbol}${formatNumber(Math.abs(amount))}`;
}

export function compactMoney(value: number | undefined | null): string {
  const amount = Number(value) || 0;
  if (Math.abs(amount) >= 1_000_000) return `${currencySymbol}${(amount / 1_000_000).toFixed(1)}M`;
  if (Math.abs(amount) >= 1_000) return `${currencySymbol}${(amount / 1_000).toFixed(1)}K`;
  return money(amount);
}

export function km(value: number | undefined | null): string {
  if (value === undefined || value === null) return '—';
  return `${formatNumber(value)} km`;
}

export function health(value: number | undefined | null): string {
  if (value === undefined || value === null) return '—';
  return `${Math.round(value)}%`;
}

export function percent(value: number | undefined | null): string {
  if (value === undefined || value === null) return '—';
  return `${Math.round(value * 10) / 10}%`;
}

export function dateTime(epoch: number | undefined | null): string {
  if (!epoch) return '—';
  return new Date(epoch * 1000).toLocaleString(getActiveLocale(), {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  });
}

export function shortDate(epoch: number | undefined | null): string {
  if (!epoch) return '—';
  return new Date(epoch * 1000).toLocaleDateString(getActiveLocale(), { day: '2-digit', month: '2-digit', year: 'numeric' });
}

export function dayLabel(iso: string): string {
  const [, month, day] = iso.split('-');
  return `${day}/${month}`;
}

export function ageLabel(days: number | undefined | null): string {
  const value = Number(days) || 0;
  return `${value}d`;
}

export function toEpoch(dateInput: string): number | undefined {
  if (!dateInput) return undefined;
  const time = new Date(`${dateInput}T00:00:00`).getTime();
  if (Number.isNaN(time)) return undefined;
  return Math.floor(time / 1000);
}

export function toEpochEnd(dateInput: string): number | undefined {
  if (!dateInput) return undefined;
  const time = new Date(`${dateInput}T23:59:59`).getTime();
  if (Number.isNaN(time)) return undefined;
  return Math.floor(time / 1000);
}

export function initials(name: string | undefined | null): string {
  if (!name) return '?';
  const parts = name.trim().split(/\s+/).slice(0, 2);
  return parts.map((part) => part[0]?.toUpperCase() || '').join('') || '?';
}

export function modCount(mods: Record<string, unknown> | undefined | null): number {
  if (!mods) return 0;
  return Object.values(mods).filter((value) => (typeof value === 'number' && value > 0) || value === true).length;
}

export function statusTone(status: string): 'success' | 'warning' | 'error' | 'primary' | 'neutral' {
  switch (status) {
    case 'completed':
    case 'available':
    case 'active':
    case 'published':
    case 'paid':
    case 'accepted':
    case 'open':
      return 'success';
    case 'pending':
    case 'negotiating':
    case 'price_agreed':
    case 'pending_signature':
    case 'reserved':
    case 'draft':
    case 'suspended':
    case 'negotiating_inventory':
      return 'warning';
    case 'rejected':
    case 'cancelled':
    case 'expired':
    case 'failed':
    case 'fired':
    case 'disabled':
    case 'withdrawn':
    case 'superseded':
      return 'error';
    case 'consignment':
    case 'sold':
    case 'locked':
      return 'primary';
    default:
      return 'neutral';
  }
}
