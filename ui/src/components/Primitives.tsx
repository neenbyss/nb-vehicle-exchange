import { t } from '@/services/i18n';
import { statusTone } from '@/lib/format';

interface StatusTagProps {
  domain?: string;
  status: string;
  label?: string;
}

export function StatusTag({ domain, status, label }: StatusTagProps) {
  const key = domain ? `status.${domain}.${status}` : `status.generic.${status}`;
  const text = label ?? t(key);
  return (
    <span className="ns-status-tag" data-state={statusTone(status)}>
      {text}
    </span>
  );
}

interface EmptyStateProps {
  icon?: React.ReactNode;
  titleKey: string;
  bodyKey?: string;
  action?: React.ReactNode;
}

export function EmptyState({ icon, titleKey, bodyKey, action }: EmptyStateProps) {
  return (
    <div className="vx-empty">
      {icon}
      <strong>{t(titleKey)}</strong>
      {bodyKey && <p>{t(bodyKey)}</p>}
      {action}
    </div>
  );
}

interface KpiProps {
  labelKey: string;
  value: string;
  hint?: string;
  tone?: 'price' | 'warning' | 'danger' | 'primary';
}

export function Kpi({ labelKey, value, hint, tone }: KpiProps) {
  return (
    <div className="vx-kpi-card" data-tone={tone}>
      <span>{t(labelKey)}</span>
      <strong>{value}</strong>
      {hint && <small>{hint}</small>}
    </div>
  );
}

export function Loading({ labelKey }: { labelKey?: string }) {
  return (
    <div className="vx-loading" role="status">
      <span className="ns-spinner" aria-hidden="true" />
      <span>{t(labelKey || 'ui.loading')}</span>
    </div>
  );
}
