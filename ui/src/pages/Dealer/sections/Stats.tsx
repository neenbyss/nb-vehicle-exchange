import { useState } from 'react';
import { t } from '@/services/i18n';
import { dateTime, money, shortDate } from '@/lib/format';
import { BarChart, BarRows } from '@/components/Charts';
import { EmptyState, Kpi, StatusTag } from '@/components/Primitives';
import type { StatsEmployee, StatsReport } from '@/types/api';

interface StatsProps {
  report: StatsReport | null;
  employees: StatsEmployee[];
  period: string;
  from: string;
  to: string;
  busy: boolean;
  onPeriod: (period: string, from?: string, to?: string) => void;
}

const PERIODS = ['today', '7d', 'month', 'prev_month', 'custom'];

export function Stats({ report, employees, period, from, to, busy, onPeriod }: StatsProps) {
  const [customFrom, setCustomFrom] = useState(from);
  const [customTo, setCustomTo] = useState(to);
  const [chart, setChart] = useState<'sales' | 'revenue' | 'margin'>('sales');

  if (!report) return <EmptyState titleKey="stats.forbidden" bodyKey="stats.forbidden_hint" />;
  const summary = report.summary;

  return (
    <div className="vx-page">
      <div className="ns-toolbar">
        <div className="vx-tabs" role="tablist">
          {PERIODS.map((key) => (
            <button key={key} role="tab" className="vx-tab" aria-selected={period === key} onClick={() => onPeriod(key)}>{t(`stats.period.${key}`)}</button>
          ))}
        </div>
        {period === 'custom' && (
          <div className="vx-inline">
            <input className="ns-input" type="date" value={customFrom} onChange={(event) => setCustomFrom(event.target.value)} aria-label={t('stats.from')} />
            <input className="ns-input" type="date" value={customTo} onChange={(event) => setCustomTo(event.target.value)} aria-label={t('stats.to')} />
            <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onPeriod('custom', customFrom, customTo)}>{t('ui.apply')}</button>
          </div>
        )}
      </div>

      <div className="vx-kpi vx-kpi-4">
        <Kpi labelKey="stats.sales" value={String(summary.sales)} hint={t('stats.revenue_hint', { value: money(summary.revenue) })} />
        <Kpi labelKey="stats.purchases" value={String(summary.purchases)} />
        <Kpi labelKey="stats.revenue" value={money(summary.revenue)} />
        <Kpi labelKey="stats.cost" value={money(summary.cost)} />
        <Kpi labelKey="stats.margin" value={money(summary.margin)} tone={summary.margin >= 0 ? 'price' : 'danger'} />
        <Kpi labelKey="stats.commissions" value={money(summary.commissions)} />
        <Kpi labelKey="stats.inventory_available" value={String(summary.inventory.available ?? 0)} hint={t('stats.inventory_hint', { consignment: summary.inventory.consignment ?? 0, negotiating: summary.inventory.negotiating ?? 0 })} />
        <Kpi labelKey="stats.pending_negotiations" value={String(summary.pendingNegotiations)} tone={summary.pendingNegotiations > 0 ? 'warning' : undefined} />
      </div>

      <div className="vx-split">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('stats.chart_title')}</h3>
            <div className="vx-tabs" role="tablist">
              {(['sales', 'revenue', 'margin'] as const).map((key) => (
                <button key={key} role="tab" className="vx-tab" aria-selected={chart === key} onClick={() => setChart(key)}>{t(`stats.chart.${key}`)}</button>
              ))}
            </div>
          </div>
          <BarChart series={report.series} kind={chart} />
          <span className="ns-meta">{t('stats.range', { from: shortDate(report.from), to: shortDate(report.to) })}</span>
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('stats.by_category')}</h3></div>
          {report.byCategory.length === 0 ? (
            <p className="vx-muted">{t('stats.no_data')}</p>
          ) : (
            <BarRows rows={report.byCategory.map((row) => ({ key: row.category, label: t(`category.${row.category}`), value: row.count, display: String(row.count) }))} />
          )}
          <div className="ns-panel-head vx-gap-top"><h3>{t('stats.by_employee_sales')}</h3></div>
          {report.byEmployee.length === 0 ? (
            <p className="vx-muted">{t('stats.no_data')}</p>
          ) : (
            <BarRows rows={report.byEmployee.map((row) => ({ key: row.identifier, label: row.name, value: row.soldAmount, display: money(row.soldAmount) }))} />
          )}
        </div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('stats.employees_title')}</h3>
          <span className="ns-meta">{t('stats.employees_hint')}</span>
        </div>
        {employees.length === 0 ? (
          <EmptyState titleKey="stats.no_employees" bodyKey="stats.no_employees_hint" />
        ) : (
          <div className="ns-table-pane">
            <table className="ns-table">
              <thead>
                <tr>
                  <th>{t('dealer.col_employee')}</th>
                  <th>{t('dealer.col_role')}</th>
                  <th>{t('dealer.col_status')}</th>
                  <th className="ns-num">{t('stats.sales')}</th>
                  <th className="ns-num">{t('stats.purchases')}</th>
                  <th className="ns-num">{t('stats.sold_amount')}</th>
                  <th className="ns-num">{t('stats.margin')}</th>
                  <th className="ns-num">{t('stats.commissions_generated')}</th>
                  <th className="ns-num">{t('stats.commissions_paid')}</th>
                  <th className="ns-num">{t('stats.commissions_pending')}</th>
                </tr>
              </thead>
              <tbody>
                {employees.map((employee) => (
                  <tr key={`${employee.identifier}-${employee.id ?? 0}`}>
                    <td><strong>{employee.name}</strong><small>{employee.identifier}</small></td>
                    <td>{employee.role ? t(`role.${employee.role}`) : '—'}</td>
                    <td>{employee.status ? <StatusTag domain="employee" status={employee.status} /> : '—'}</td>
                    <td className="ns-num">{employee.sales}</td>
                    <td className="ns-num">{employee.purchases}</td>
                    <td className="ns-num">{money(employee.soldAmount)}</td>
                    <td className="ns-num">{money(employee.margin)}</td>
                    <td className="ns-num">{money(employee.commissionsGenerated ?? employee.commissions ?? 0)}</td>
                    <td className="ns-num">{money(employee.commissionsPaid ?? 0)}</td>
                    <td className="ns-num">{money(employee.commissionsPending ?? 0)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
      <p className="ns-meta">{t('stats.margin_note')}</p>
    </div>
  );
}
