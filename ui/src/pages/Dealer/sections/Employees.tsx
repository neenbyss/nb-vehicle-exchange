import { useState } from 'react';
import { ArrowLeft, UserPlus } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, StatusTag } from '@/components/Primitives';
import type { DealerSnapshot, Employee, EmployeeEvent } from '@/types/api';

interface EmployeesProps {
  snapshot: DealerSnapshot;
  busy: boolean;
  onHire: (payload: { targetSrc?: number; identifier?: string; name?: string; role: string }) => void;
  onUpdate: (employeeId: number, payload: { role?: string; permissions?: Record<string, boolean> }) => void;
  onSuspend: (employeeId: number, suspended: boolean) => void;
  onFire: (employeeId: number, reason?: string) => void;
  onOpenDetail: (employeeId: number) => void;
}

const EDITABLE_PERMISSIONS = [
  'view_inventory', 'buy_vehicles', 'sell_vehicles', 'edit_prices', 'apply_discount', 'approve_discounts',
  'approve_purchases', 'hire_employees', 'fire_employees', 'view_finance', 'withdraw_funds', 'configure_commissions',
  'view_stats', 'edit_slots', 'manage_consignment', 'view_contracts', 'open_requests', 'edit_settings', 'pay_commissions',
];

export function Employees({ snapshot, busy, onHire, onUpdate, onSuspend, onFire, onOpenDetail }: EmployeesProps) {
  const [targetSrc, setTargetSrc] = useState<number | null>(null);
  const [role, setRole] = useState('seller');
  const [editing, setEditing] = useState<Employee | null>(null);
  const [editRole, setEditRole] = useState('seller');
  const [editPermissions, setEditPermissions] = useState<Record<string, boolean>>({});
  const canHire = snapshot.permissions.hire_employees;
  const canFire = snapshot.permissions.fire_employees;
  const canSeeFinance = snapshot.permissions.view_finance;

  const openEditor = (employee: Employee) => {
    setEditing(employee);
    setEditRole(employee.role);
    setEditPermissions(employee.permissions ? { ...employee.permissions } : {});
  };

  const togglePermission = (permission: string) => {
    setEditPermissions((current) => ({ ...current, [permission]: !current[permission] }));
  };

  const saveEditor = () => {
    if (!editing) return;
    onUpdate(editing.id, { role: editRole, permissions: editPermissions });
    setEditing(null);
  };

  return (
    <div className="vx-page">
      {canHire && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.hire_title')}</h3>
            <span className="ns-meta">{t('dealer.hire_hint')}</span>
          </div>
          <div className="vx-inline">
            {snapshot.nearby.length === 0 && <span className="vx-muted">{t('dealer.no_nearby_players')}</span>}
            {snapshot.nearby.map((player) => (
              <button key={player.src} type="button" className="vx-chip" aria-pressed={targetSrc === player.src} onClick={() => setTargetSrc(player.src)}>
                {player.name} · {player.distance}m
              </button>
            ))}
          </div>
          <div className="vx-form-grid">
            <label className="ns-field">
              {t('dealer.hire_role')}
              <select className="ns-input" value={role} onChange={(event) => setRole(event.target.value)}>
                {snapshot.config.roles.filter((item) => item !== 'owner').map((item) => <option key={item} value={item}>{t(`role.${item}`)}</option>)}
              </select>
            </label>
            <button className="ns-button ns-button-primary" disabled={busy || targetSrc === null} onClick={() => { if (targetSrc !== null) { onHire({ targetSrc, role }); setTargetSrc(null); } }}>
              <UserPlus className="ns-icon" /> {t('dealer.hire_action')}
            </button>
          </div>
        </div>
      )}

      {editing && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.edit_employee', { name: editing.name })}</h3>
            <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => setEditing(null)}>{t('ui.cancel')}</button>
          </div>
          <div className="vx-form-grid">
            <label className="ns-field">
              {t('dealer.hire_role')}
              <select className="ns-input" value={editRole} onChange={(event) => setEditRole(event.target.value)}>
                {snapshot.config.roles.filter((item) => item !== 'owner').map((item) => <option key={item} value={item}>{t(`role.${item}`)}</option>)}
              </select>
            </label>
            <button className="ns-button ns-button-primary" disabled={busy} onClick={saveEditor}>{t('ui.save')}</button>
          </div>
          <span className="ns-meta">{t('dealer.permissions_hint')}</span>
          <div className="vx-check-grid">
            {EDITABLE_PERMISSIONS.map((permission) => {
              const value = editPermissions[permission];
              return (
                <label key={permission} className="vx-check" data-on={value === true}>
                  <input type="checkbox" checked={value === true} onChange={() => togglePermission(permission)} />
                  <span>{t(`dealer.perm.${permission}`)}</span>
                  <StatusTag domain="perm" status={value === undefined ? 'default' : value ? 'on' : 'off'} />
                </label>
              );
            })}
          </div>
        </div>
      )}

      {snapshot.employees.length === 0 ? (
        <EmptyState titleKey="dealer.no_employees" bodyKey="dealer.no_employees_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('dealer.col_employee')}</th>
                <th>{t('dealer.col_role')}</th>
                <th>{t('dealer.col_status')}</th>
                <th>{t('dealer.col_hired')}</th>
                <th className="ns-num">{t('dealer.col_sales')}</th>
                <th className="ns-num">{t('dealer.col_purchases')}</th>
                {canSeeFinance && <th className="ns-num">{t('dealer.col_commissions')}</th>}
                <th />
              </tr>
            </thead>
            <tbody>
              {snapshot.employees.map((employee) => (
                <tr key={employee.id}>
                  <td>
                    <strong>{employee.name}</strong>
                    <small>{employee.identifier}</small>
                  </td>
                  <td>{t(`role.${employee.role}`)}</td>
                  <td><StatusTag domain="employee" status={employee.status} /></td>
                  <td>{dateTime(employee.hiredAt)}</td>
                  <td className="ns-num">{employee.stats?.sales ?? 0}<small>{money(employee.stats?.soldAmount ?? 0)}</small></td>
                  <td className="ns-num">{employee.stats?.purchases ?? 0}</td>
                  {canSeeFinance && (
                    <td className="ns-num">
                      {money(employee.stats?.commissions.generated ?? 0)}
                      <small>{t('dealer.commission_paid_pending', { paid: money(employee.stats?.commissions.paid ?? 0), pending: money(employee.stats?.commissions.pending ?? 0) })}</small>
                    </td>
                  )}
                  <td className="ns-num">
                    <div className="ns-actions ns-actions-nowrap">
                      <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onOpenDetail(employee.id)}>{t('ui.details')}</button>
                      {canHire && employee.role !== 'owner' && (
                        <button className="ns-button ns-button-sm" disabled={busy} onClick={() => openEditor(employee)}>{t('ui.edit')}</button>
                      )}
                      {canHire && employee.role !== 'owner' && employee.status !== 'fired' && (
                        <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onSuspend(employee.id, employee.status !== 'suspended')}>
                          {employee.status === 'suspended' ? t('dealer.reactivate') : t('dealer.suspend')}
                        </button>
                      )}
                      {canFire && employee.role !== 'owner' && employee.status !== 'fired' && (
                        <button className="ns-button ns-button-sm ns-button-danger" disabled={busy} onClick={() => onFire(employee.id, 'dismissed_by_manager')}>{t('dealer.fire')}</button>
                      )}
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

interface DetailProps {
  detail: { employee: Employee; events: EmployeeEvent[]; contracts: DealerSnapshot['contracts']; commissions: NonNullable<DealerSnapshot['finance']>['commissions'] };
  busy: boolean;
  canPay: boolean;
  onBack: () => void;
  onPay: (ids: number[]) => void;
}

export function EmployeeDetail({ detail, busy, canPay, onBack, onPay }: DetailProps) {
  const employee = detail.employee;
  const pending = detail.commissions.filter((commission) => commission.status === 'pending');
  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
      </div>
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{employee.name}</h3>
          <div className="vx-inline">
            <StatusTag domain="employee" status={employee.status} />
            <span className="ns-meta">{t(`role.${employee.role}`)}</span>
          </div>
        </div>
        <dl className="vx-facts">
          <div className="vx-fact"><dt>{t('dealer.col_hired')}</dt><dd>{dateTime(employee.hiredAt)}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_fired')}</dt><dd>{employee.firedAt ? dateTime(employee.firedAt) : '—'}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_sales')}</dt><dd>{employee.stats?.sales ?? 0}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_purchases')}</dt><dd>{employee.stats?.purchases ?? 0}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_sold_amount')}</dt><dd>{money(employee.stats?.soldAmount ?? 0)}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_margin')}</dt><dd>{money(employee.stats?.margin ?? 0)}</dd></div>
          <div className="vx-fact"><dt>{t('dealer.col_commissions')}</dt><dd>{money(employee.stats?.commissions.generated ?? 0)}<small>{t('dealer.commission_paid_pending', { paid: money(employee.stats?.commissions.paid ?? 0), pending: money(employee.stats?.commissions.pending ?? 0) })}</small></dd></div>
        </dl>
      </div>

      <div className="vx-split vx-split-even">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.commissions_title')}</h3><span className="ns-meta">{t('dealer.commissions_count', { count: detail.commissions.length })}</span></div>
          {detail.commissions.length === 0 ? (
            <p className="vx-muted">{t('dealer.no_commissions')}</p>
          ) : (
            <div className="ns-table-pane">
              <table className="ns-table">
                <thead><tr><th>{t('dealer.col_operation')}</th><th className="ns-num">{t('dealer.col_amount')}</th><th>{t('dealer.col_status')}</th></tr></thead>
                <tbody>
                  {detail.commissions.map((commission) => (
                    <tr key={commission.id}>
                      <td><strong>#{commission.contractId}</strong><small>{t(`commission.type.${commission.ruleType}`)} · {dateTime(commission.createdAt)}</small></td>
                      <td className="ns-num">{money(commission.amount)}</td>
                      <td><StatusTag domain="commission" status={commission.status} /></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
          {canPay && pending.length > 0 && (
            <div className="vx-inline-end">
              <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onPay(pending.map((commission) => commission.id))}>
                {t('dealer.pay_all_pending', { count: pending.length })}
              </button>
            </div>
          )}
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.employment_history')}</h3></div>
          {detail.events.length === 0 ? (
            <p className="vx-muted">{t('dealer.no_events')}</p>
          ) : (
            <ol className="vx-timeline">
              {detail.events.map((event) => (
                <li className="vx-timeline-item" key={event.id}>
                  <span className="vx-timeline-dot" aria-hidden="true">•</span>
                  <div className="vx-timeline-body">
                    <strong>{t(`employee.event.${event.event}`)}</strong>
                    <span>{dateTime(event.createdAt)}{event.actorName ? ` · ${event.actorName}` : ''}</span>
                  </div>
                </li>
              ))}
            </ol>
          )}
          <div className="vx-section-title"><h3>{t('dealer.employee_operations')}</h3></div>
          {detail.contracts.length === 0 ? (
            <p className="vx-muted">{t('dealer.no_operations')}</p>
          ) : (
            <div className="ns-stack-sm">
              {detail.contracts.map((contract) => (
                <div className="vx-row" key={contract.id}>
                  <span className="vx-row-copy">
                    <strong>{contract.number} · {t(`contract.type.${contract.type}`)}</strong>
                    <span>{contract.modelLabel} · {dateTime(contract.completedAt || contract.createdAt)}</span>
                  </span>
                  <span className="vx-inline-end"><strong>{money(contract.price)}</strong><StatusTag domain="contract" status={contract.status} /></span>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
