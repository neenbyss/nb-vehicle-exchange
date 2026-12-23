import { useMemo, useState } from 'react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, Kpi, StatusTag } from '@/components/Primitives';
import type { DealerSnapshot } from '@/types/api';

interface FinanceProps {
  snapshot: DealerSnapshot;
  busy: boolean;
  onPay: (ids: number[]) => void;
  onWithdraw: (amount: number, reason?: string) => void;
  onFilter: (type: string) => void;
}

export function Finance({ snapshot, busy, onPay, onWithdraw, onFilter }: FinanceProps) {
  const finance = snapshot.finance;
  const [selected, setSelected] = useState<number[]>([]);
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');
  const [typeFilter, setTypeFilter] = useState('');
  const permissions = snapshot.permissions;

  const pending = useMemo(() => (finance?.commissions || []).filter((commission) => commission.status === 'pending'), [finance]);
  const allPendingSelected = pending.length > 0 && pending.every((commission) => selected.includes(commission.id));

  const toggle = (id: number) => setSelected((current) => (current.includes(id) ? current.filter((value) => value !== id) : [...current, id]));
  const toggleAll = () => setSelected(allPendingSelected ? [] : pending.map((commission) => commission.id));

  const pay = () => {
    if (selected.length === 0) return;
    onPay(selected);
    setSelected([]);
  };

  const withdraw = () => {
    const value = Math.floor(Number(amount));
    if (!value || value <= 0) return;
    onWithdraw(value, reason || undefined);
    setAmount('');
    setReason('');
  };

  if (!finance) {
    return <EmptyState titleKey="dealer.finance_forbidden" bodyKey="dealer.finance_forbidden_hint" />;
  }

  return (
    <div className="vx-page">
      <div className="vx-kpi">
        <Kpi labelKey="dealer.kpi_balance" value={money(finance.balance)} tone="price" />
        <Kpi labelKey="dealer.kpi_commissions_pending" value={money(finance.totals.pending?.total ?? 0)} tone="warning" hint={t('dealer.commissions_count', { count: finance.totals.pending?.count ?? 0 })} />
        <Kpi labelKey="dealer.kpi_commissions_paid" value={money(finance.totals.paid?.total ?? 0)} hint={t('dealer.commissions_count', { count: finance.totals.paid?.count ?? 0 })} />
      </div>

      {permissions.withdraw_funds && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.withdraw_title')}</h3>
            <span className="ns-meta">{t('dealer.withdraw_hint')}</span>
          </div>
          <div className="vx-form-grid">
            <label className="ns-field">
              {t('dealer.withdraw_amount')}
              <input className="ns-input" type="number" min={1} value={amount} onChange={(event) => setAmount(event.target.value)} />
            </label>
            <label className="ns-field">
              {t('dealer.withdraw_reason')}
              <input className="ns-input" type="text" maxLength={240} value={reason} onChange={(event) => setReason(event.target.value)} />
            </label>
            <button className="ns-button ns-button-primary" disabled={busy || !amount} onClick={withdraw}>{t('dealer.withdraw_action')}</button>
          </div>
        </div>
      )}

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('dealer.commissions_title')}</h3>
          <div className="vx-inline">
            {permissions.pay_commissions && pending.length > 0 && (
              <>
                <button className="ns-button ns-button-sm" onClick={toggleAll}>{allPendingSelected ? t('ui.none') : t('dealer.select_all_pending')}</button>
                <button className="ns-button ns-button-sm ns-button-primary" disabled={busy || selected.length === 0} onClick={pay}>
                  {t('dealer.pay_selected', { count: selected.length })}
                </button>
              </>
            )}
          </div>
        </div>
        {finance.commissions.length === 0 ? (
          <EmptyState titleKey="dealer.no_commissions" bodyKey="dealer.no_commissions_hint" />
        ) : (
          <div className="ns-table-pane">
            <table className="ns-table">
              <thead>
                <tr>
                  <th />
                  <th>{t('dealer.col_employee')}</th>
                  <th>{t('dealer.col_operation')}</th>
                  <th>{t('dealer.col_rule')}</th>
                  <th className="ns-num">{t('dealer.col_base')}</th>
                  <th className="ns-num">{t('dealer.col_amount')}</th>
                  <th>{t('dealer.col_status')}</th>
                  <th>{t('dealer.col_date')}</th>
                </tr>
              </thead>
              <tbody>
                {finance.commissions.map((commission) => (
                  <tr key={commission.id}>
                    <td>
                      {commission.status === 'pending' && permissions.pay_commissions && (
                        <input type="checkbox" checked={selected.includes(commission.id)} onChange={() => toggle(commission.id)} aria-label={t('dealer.pay_selected', { count: 1 })} />
                      )}
                    </td>
                    <td><strong>{commission.employeeName || '—'}</strong><small>{t(`commission.kind.${commission.kind}`)}</small></td>
                    <td>#{commission.contractId ?? '—'}</td>
                    <td>{t(`commission.type.${commission.ruleType}`)}{commission.ruleType !== 'fixed' && commission.ruleType !== 'none' ? ` ${commission.rate}%` : ''}</td>
                    <td className="ns-num">{money(commission.baseAmount)}</td>
                    <td className="ns-num"><strong>{money(commission.amount)}</strong></td>
                    <td><StatusTag domain="commission" status={commission.status} /></td>
                    <td>{dateTime(commission.createdAt)}{commission.paidAt ? <small>{t('dealer.paid_at', { date: dateTime(commission.paidAt) })}</small> : null}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('dealer.movements_title')}</h3>
          <select className="ns-input vx-select-md" value={typeFilter} onChange={(event) => { setTypeFilter(event.target.value); onFilter(event.target.value); }} aria-label={t('dealer.col_type')}>
            <option value="">{t('dealer.all_types')}</option>
            {['vehicle_purchase', 'vehicle_sale', 'commission_generated', 'commission_paid', 'consignment_income', 'consignment_payout', 'adjustment', 'reversal', 'withdrawal'].map((type) => (
              <option key={type} value={type}>{t(`movement.type.${type}`)}</option>
            ))}
          </select>
        </div>
        {finance.movements.length === 0 ? (
          <EmptyState titleKey="dealer.no_movements" bodyKey="dealer.no_movements_hint" />
        ) : (
          <div className="ns-table-pane">
            <table className="ns-table">
              <thead>
                <tr>
                  <th>{t('dealer.col_date')}</th>
                  <th>{t('dealer.col_type')}</th>
                  <th>{t('dealer.col_operation')}</th>
                  <th className="ns-num">{t('dealer.col_amount')}</th>
                  <th className="ns-num">{t('dealer.col_balance')}</th>
                </tr>
              </thead>
              <tbody>
                {finance.movements.map((movement) => (
                  <tr key={movement.id}>
                    <td>{dateTime(movement.createdAt)}</td>
                    <td>{t(`movement.type.${movement.type}`)}{movement.description ? <small>{movement.description}</small> : null}</td>
                    <td>{movement.contractId ? `#${movement.contractId}` : movement.referenceId ? `${movement.referenceType || ''} #${movement.referenceId}` : '—'}</td>
                    <td className={movement.amount >= 0 ? 'ns-num vx-num-positive' : 'ns-num vx-num-negative'}>{money(movement.amount)}</td>
                    <td className="ns-num">{movement.balanceAfter !== undefined ? money(movement.balanceAfter) : '—'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
