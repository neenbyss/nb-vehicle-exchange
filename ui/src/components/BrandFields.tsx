import { useId, useState } from 'react';
import { X } from 'lucide-react';
import { t } from '@/services/i18n';

const HEX = /^#[0-9a-f]{6}$/i;
const FALLBACK_ACCENT = '#8b6cff';

/** Expands #rgb to #rrggbb so the native picker, which only speaks six digits, can show it. */
function toPickerValue(value: string): string {
  if (HEX.test(value)) return value.toLowerCase();
  const short = /^#([0-9a-f])([0-9a-f])([0-9a-f])$/i.exec(value);
  return short ? `#${short[1]}${short[1]}${short[2]}${short[2]}${short[3]}${short[3]}`.toLowerCase() : FALLBACK_ACCENT;
}

function isValidAccent(value: string): boolean {
  return value === '' || /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.test(value.trim());
}

interface AccentFieldProps {
  value: string;
  onChange: (value: string) => void;
  disabled?: boolean;
}

/** Brand color: native picker, hex text and clear button sharing one value. The server re-validates it. */
export function AccentField({ value, onChange, disabled }: AccentFieldProps) {
  const id = useId();
  const invalid = !isValidAccent(value);
  return (
    <div className="ns-field">
      <label htmlFor={id}>{t('dealer.field_accent')}</label>
      <div className="vx-accent-row" data-invalid={invalid || undefined}>
        <input
          className="vx-accent-picker"
          type="color"
          disabled={disabled}
          value={toPickerValue(value)}
          onChange={(event) => onChange(event.target.value)}
          aria-label={t('dealer.field_accent')}
        />
        <input
          id={id}
          className="ns-input vx-accent-hex"
          type="text"
          maxLength={7}
          spellCheck={false}
          disabled={disabled}
          placeholder={t('placeholder.color')}
          value={value}
          aria-invalid={invalid}
          onChange={(event) => onChange(event.target.value.trim())}
        />
        {value !== '' && !disabled ? (
          <button type="button" className="ns-button vx-accent-clear" onClick={() => onChange('')} aria-label={t('dealer.accent_reset')} title={t('dealer.accent_reset')}>
            <X className="ns-icon" />
          </button>
        ) : null}
      </div>
      <span className="ns-meta">{invalid ? t('errors.invalid_color') : t('dealer.accent_hint')}</span>
    </div>
  );
}

interface LogoFieldProps {
  value: string;
  onChange: (value: string) => void;
  disabled?: boolean;
}

/** Logo address with a live thumbnail. A failed load falls back to the hint, not a broken image. */
export function LogoField({ value, onChange, disabled }: LogoFieldProps) {
  const id = useId();
  const [failed, setFailed] = useState<string | null>(null);
  const trimmed = value.trim();
  const valid = trimmed === '' || /^(https:\/\/|nui:\/\/)[^\s"'<>`\\]+$/i.test(trimmed);
  const showPreview = trimmed !== '' && valid && failed !== trimmed;
  return (
    <div className="ns-field">
      <label htmlFor={id}>{t('dealer.field_logo')}</label>
      <div className="vx-logo-row">
        <span className="vx-logo-preview" aria-hidden="true">
          {showPreview ? <img src={trimmed} alt="" onError={() => setFailed(trimmed)} /> : null}
        </span>
        <input
          id={id}
          className="ns-input"
          type="text"
          maxLength={255}
          spellCheck={false}
          disabled={disabled}
          placeholder={t('placeholder.url')}
          value={value}
          aria-invalid={!valid}
          onChange={(event) => onChange(event.target.value)}
        />
      </div>
      <span className="ns-meta">{valid ? t('dealer.logo_hint') : t('errors.invalid_logo')}</span>
    </div>
  );
}
