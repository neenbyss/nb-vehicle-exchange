import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, Kpi, StatusTag } from '@/components/Primitives';
import type { DealerSnapshot, Negotiation } from '@/types/api';

interface OverviewProps {
  snapshot: DealerSnapshot;
  onGo: (section: string) => void;
  onOpenNegotiation: (negotiation: Negotiation) => void;
  onOpenContract: (contractId: number) => void;
}

export function Overview({ snapshot, onGo, onOpenNegotiation, onOpenContract }: OverviewProps) {
  const dealer = snapshot.dealer;
  const report = snapshot.report;
  const pending = snapshot.negotiations.filter((item) => ['pending', 'negotiating', 'price_agreed'].includes(item.status));
  const recentSales = snapshot.contracts.filter((item) => item.type === 'dealer_sale' || item.type === 'dealer_purchase').slice(0, 6);
  const inventory = dealer.inventory || { active: 0, available: 0, consignment: 0, reserved: 0, negotiating: 0, sold: 0, withdrawn: 0 };

  return (
    <div className="vx-page">
      <div className="vx-kpi">
        <Kpi labelKey="dealer.kpi_balance" value={money(snapshot.finance?.balance ?? dealer.balance)} tone="price" />
        <Kpi labelKey="dealer.kpi_inventory" value={String(inventory.active)} hint={t('dealer.kpi_inventory_hint', { available: inventory.available, consignment: inventory.consignment, negotiating: inventory.negotiating })} />
        <Kpi labelKey="dealer.kpi_pending" value={String(pending.length)} tone={pending.length > 0 ? 'warning' : undefined} />
        <Kpi labelKey="dealer.kpi_sales_period" value={String(report?.summary.sales ?? 0)} hint={report ? t('dealer.kpi_margin_hint', { value: money(report.summary.margin) }) : undefined} />
      </div>

      <div className="ns-grid">
        <button type="button" className="ns-panel ns-card-interactive vx-quick-col" onClick={() => onGo('inventory')}>
          <strong>{t('dealer.quick_inventory')}</strong>
          <p>{t('dealer.quick_inventory_hint')}</p>
        </button>
        <button type="button" className="ns-panel ns-card-interactive vx-quick-col" onClick={() => onGo('purchases')}>
          <strong>{t('dealer.quick_purchase')}</strong>
          <p>{t('dealer.quick_purchase_hint')}</p>
        </button>
        <button type="button" className="ns-panel ns-card-interactive vx-quick-col" onClick={() => onGo('sales')}>
          <strong>{t('dealer.quick_sale')}</strong>
          <p>{t('dealer.quick_sale_hint')}</p>
        </button>
      </div>

      <section className="vx-split">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.pending_negotiations')}</h3>
            <span className="ns-meta">{t('dealer.pending_negotiations_hint')}</span>
          </div>
          {pending.length === 0 ? (
            <EmptyState titleKey="dealer.no_pending" bodyKey="dealer.no_pending_hint" />
          ) : (
            <div className="ns-stack-sm">
              {pending.slice(0, 6).map((item) => (
                <button key={item.id} type="button" className="vx-row vx-row-button" onClick={() => onOpenNegotiation(item)}>
                  <span className="vx-row-copy">
                    <strong>{t(`negotiation.type.${item.type}`)} · {item.vehicle?.modelLabel} <span className="vx-plate">{item.vehicle?.plate}</span></strong>
                    <span>{item.sellerName || item.buyerName} · {dateTime(item.updatedAt)}</span>
                  </span>
                  <span className="vx-inline-end">
                    <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(item.currentPrice)}</strong>
                    <StatusTag domain="negotiation" status={item.effectiveStatus || item.status} />
                  </span>
                </button>
              ))}
            </div>
          )}
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.recent_operations')}</h3>
            <span className="ns-meta">{t('dealer.recent_operations_hint')}</span>
          </div>
          {recentSales.length === 0 ? (
            <EmptyState titleKey="dealer.no_operations" bodyKey="dealer.no_operations_hint" />
          ) : (
            <div className="ns-stack-sm">
              {recentSales.map((contract) => (
                <button key={contract.id} type="button" className="vx-row vx-row-button" onClick={() => onOpenContract(contract.id)}>
                  <span className="vx-row-copy">
                    <strong>{contract.number} · {t(`contract.type.${contract.type}`)}</strong>
                    <span>{contract.modelLabel || contract.model} · {contract.employeeName || t('ui.system')} · {dateTime(contract.completedAt || contract.createdAt)}</span>
                  </span>
                  <span className="vx-inline-end">
                    <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(contract.price)}</strong>
                    <StatusTag domain="contract" status={contract.status} />
                  </span>
                </button>
              ))}
            </div>
          )}
        </div>
      </section>
    </div>
  );
}
