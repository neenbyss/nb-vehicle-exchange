import type { CSSProperties } from 'react';

const HEX = /^#[0-9a-f]{6}$/i;
const DEFAULT_PRIMARY = '#8b6cff';

const OVERRIDABLE_TOKENS: Record<string, string> = {
  bgMain: 'bg-main',
  bgCard: 'bg-card',
  bgCardHover: 'bg-card-hover',
  bgInput: 'bg-input',
  border: 'border',
  textPrimary: 'text-primary',
  textSecondary: 'text-secondary',
  textMuted: 'text-muted',
  success: 'success',
  danger: 'danger',
  warning: 'warning',
};

const validHex = (value: string | undefined, fallback: string): string =>
  HEX.test(value || '') ? (value as string) : fallback;

export function themeVars(brandColors?: Record<string, string>): CSSProperties {
  const colors = brandColors ?? {};
  const primary = validHex(colors.primary, DEFAULT_PRIMARY);
  const vars: Record<string, string> = {
    '--color-primary': primary,
    '--color-primary-hover': validHex(colors.primaryHover, primary),
    '--color-on-primary': validHex(colors.onPrimary, '#141415'),
    '--color-price-text': validHex(colors.priceText, primary),
  };
  for (const [key, token] of Object.entries(OVERRIDABLE_TOKENS)) {
    if (HEX.test(colors[key] || '')) vars[`--color-${token}`] = colors[key];
  }
  return vars as CSSProperties;
}
