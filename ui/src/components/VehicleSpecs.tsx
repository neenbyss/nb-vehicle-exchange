import { t } from '@/services/i18n';
import { health } from '@/lib/format';

type Mods = Record<string, unknown> | null | undefined;

const installed = (mods: Mods) => Object.entries(mods || {}).filter(([, value]) => value === true || (typeof value === 'number' && value > 0));

export const installedCount = (mods: Mods): number => installed(mods).length;

/** Installed upgrades with their level. The server already reduced garage properties to upgrade names. */
export function ModsList({ mods }: { mods: Mods }) {
  const entries = installed(mods);
  if (entries.length === 0) return <p className="vx-muted">{t('vehicle.no_mods')}</p>;
  return (
    <div className="vx-chips">
      {entries.map(([name, level]) => (
        <span className="vx-chip" key={name}>
          {t(`mods.${name}`)}
          {typeof level === 'number' ? <b className="vx-chip-level">{t('mods.level', { level })}</b> : null}
        </span>
      ))}
    </div>
  );
}

/** Engine or body condition as a labelled bar; unknown values say so instead of showing an empty bar. */
export function ConditionMeter({ value, label }: { value: number | undefined | null; label: string }) {
  const known = value !== undefined && value !== null;
  const amount = Math.max(0, Math.min(100, Number(value) || 0));
  const tone = amount >= 65 ? 'success' : amount >= 40 ? 'warning' : 'danger';
  return (
    <div>
      <div className="vx-inline vx-meter-row">
        <span className="ns-meta">{label}</span>
        <strong className="vx-meter-value">{known ? health(value) : t('ui.not_available')}</strong>
      </div>
      <div className="vx-meter" data-tone={tone} role="meter" aria-label={label} aria-valuemin={0} aria-valuemax={100} aria-valuenow={known ? Math.round(amount) : undefined}>
        <span style={{ width: `${amount}%` }} />
      </div>
    </div>
  );
}
