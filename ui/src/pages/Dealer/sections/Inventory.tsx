import { useEffect, useState } from 'react';
import { ArrowLeft, CarFront, Tag } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, Loading, StatusTag } from '@/components/Primitives';
import { Timeline } from '@/components/Timeline';
import { VehicleImage } from '@/components/VehicleImage';
import type { InventoryItem, Slot } from '@/types/api';

interface InventoryProps {
  items: InventoryItem[];
  total: number;
  filters: { status: string; search: string; category: string; sort: string };
  slots: Slot[];
  busy: boolean;
  canEditPrices: boolean;
  onFilters: (patch: Partial<InventoryProps['filters']>) => void;
  onOpen: (id: number) => void;
}

const STATUSES = ['', 'available', 'consignment', 'negotiating', 'reserved', 'sold', 'withdrawn', 'pending_receipt'];

export function Inventory({ items, total, filters, busy, onFilters, onOpen }: InventoryProps) {
  const showCost = items.some((item) => item.acquisitionPrice !== undefined);
  const [search, setSearch] = useState(filters.search);
  useEffect(() => {
    const id = setTimeout(() => {
      if (search !== filters.search) onFilters({ search });
    }, 300);
    return () => clearTimeout(id);
  }, [search]);

  return (
    <div className="vx-page">
      <div className="ns-toolbar">
        <input className="ns-input ns-search" type="search" placeholder={t('dealer.inventory_search')} value={search} onChange={(event) => setSearch(event.target.value)} aria-label={t('dealer.inventory_search')} />
        <div className="vx-inline vx-filters">
          <select className="ns-input vx-select-md" value={filters.status} onChange={(event) => onFilters({ status: event.target.value })} aria-label={t('dealer.filter_status')}>
            {STATUSES.map((status) => <option key={status} value={status}>{status === '' ? t('dealer.all_statuses') : t(`status.inventory.${status}`)}</option>)}
          </select>
          <select className="ns-input vx-select-md" value={filters.category} onChange={(event) => onFilters({ category: event.target.value })} aria-label={t('dealer.filter_category')}>
            <option value="">{t('dealers.all_categories')}</option>
            {['compact', 'sedan', 'suv', 'coupe', 'muscle', 'sports', 'super', 'motorcycle', 'offroad', 'van', 'other'].map((category) => (
              <option key={category} value={category}>{t(`category.${category}`)}</option>
            ))}
          </select>
          <select className="ns-input vx-select-md" value={filters.sort} onChange={(event) => onFilters({ sort: event.target.value })} aria-label={t('dealers.sort')}>
            <option value="newest">{t('dealers.sort_newest')}</option>
            <option value="age">{t('dealer.sort_oldest_stock')}</option>
            <option value="price_asc">{t('dealers.sort_price_asc')}</option>
            <option value="price_desc">{t('dealers.sort_price_desc')}</option>
          </select>
        </div>
      </div>
      <span className="ns-meta">{t('dealer.inventory_count', { count: total })}</span>

      {items.length === 0 ? (
        <EmptyState icon={<CarFront className="ns-icon" />} titleKey="dealer.inventory_empty" bodyKey="dealer.inventory_empty_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('dealer.col_vehicle')}</th>
                <th>{t('dealer.col_status')}</th>
                <th>{t('dealer.col_source')}</th>
                {showCost && <th className="ns-num">{t('dealer.col_cost')}</th>}
                <th className="ns-num">{t('dealer.col_listed')}</th>
                <th className="ns-num">{t('dealer.col_min')}</th>
                <th className="ns-num">{t('dealer.col_age')}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {items.map((item) => (
                <tr key={item.id}>
                  <td>
                    <strong>{item.vehicle.modelLabel || item.vehicle.model}</strong>
                    <small><span className="vx-plate">{item.vehicle.plate}</span> · {t(`category.${item.vehicle.category || 'other'}`)}</small>
                  </td>
                  <td><StatusTag domain="inventory" status={item.status} /></td>
                  <td>{t(`dealer.source.${item.source}`)}{item.acquiredFrom ? <small>{item.acquiredFrom}</small> : null}</td>
                  {showCost && <td className="ns-num">{item.source === 'consignment' ? '—' : money(item.acquisitionPrice)}</td>}
                  <td className="ns-num"><strong>{money(item.listedPrice)}</strong></td>
                  <td className="ns-num">{money(item.minPrice)}</td>
                  <td className="ns-num">{t('dealer.age_days', { days: item.ageDays ?? 0 })}</td>
                  <td className="ns-num">
                    <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onOpen(item.id)}>{t('ui.details')}</button>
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
  item: InventoryItem | null;
  slots: Slot[];
  busy: boolean;
  permissions: Record<string, boolean>;
  onBack: () => void;
  onPrice: (listedPrice: number, minPrice: number) => void;
  onWithdraw: (reason?: string) => void;
  onAssignSlot: (slotId: number | null) => void;
  onSell: () => void;
}

export function InventoryDetail({ item, slots, busy, permissions, onBack, onPrice, onWithdraw, onAssignSlot, onSell }: DetailProps) {
  const [listed, setListed] = useState('');
  const [min, setMin] = useState('');
  const [slotId, setSlotId] = useState<string>('');

  useEffect(() => {
    if (item) {
      setListed(String(item.listedPrice));
      setMin(String(item.minPrice));
      setSlotId(item.slotId ? String(item.slotId) : '');
    }
  }, [item?.id, item?.listedPrice, item?.minPrice, item?.slotId]);

  if (!item) return <Loading />;
  const vehicle = item.vehicle;
  const closed = item.status === 'sold' || item.status === 'withdrawn';
  const occupiedByOther = slots.filter((slot) => slot.vehicleId && slot.vehicleId !== item.vehicleId);

  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
      </div>

      <section className="vx-hero">
        <div className="vx-hero-media">
          <VehicleImage src={vehicle.photo} alt={vehicle.modelLabel || vehicle.model} />
          <div className="vx-hero-media-tags">
            <StatusTag domain="inventory" status={item.status} />
            <StatusTag domain="source" status={item.source} />
          </div>
        </div>
        <div className="vx-hero-body">
          <div>
            <h2>{vehicle.modelLabel || vehicle.model}</h2>
            <div className="vx-hero-plate">
              <span className="vx-plate">{vehicle.plate}</span>
              <span>{t(`category.${vehicle.category || 'other'}`)}</span>
              <span>· {t('dealer.age_days', { days: item.ageDays ?? 0 })}</span>
            </div>
          </div>
          <div className="vx-price-row">
            <div className="vx-price"><small>{t('dealer.col_listed')}</small>{money(item.listedPrice)}</div>
            <div className="vx-align-end">
              <span className="ns-meta">{t('dealer.col_min')}</span>
              <p className="vx-amount">{money(item.minPrice)}</p>
              {item.acquisitionPrice !== undefined && <span className="ns-meta">{t('dealer.col_cost')}: {item.source === 'consignment' ? '—' : money(item.acquisitionPrice)}</span>}
            </div>
          </div>
          {item.valuation && (
            <p className="ns-meta">{t('dealer.estimate_hint', { value: money(item.valuation.value), confidence: Math.round(item.valuation.confidence * 100) })}</p>
          )}
          {!closed && permissions.sell_vehicles && (item.status === 'available' || item.status === 'consignment') && (
            <div className="vx-inline ns-actions-start">
              <button className="ns-button ns-button-primary" disabled={busy} onClick={onSell}><Tag className="ns-icon" /> {t('dealers.sell_this')}</button>
            </div>
          )}
        </div>
      </section>

      {item.source === 'consignment' && item.consignment && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.consignment_title')}</h3><StatusTag domain="inventory" status="consignment" /></div>
          <dl className="vx-facts">
            <div className="vx-fact"><dt>{t('dealer.consignment_owner')}</dt><dd>{item.consignment.ownerName || '—'}</dd></div>
            <div className="vx-fact"><dt>{t('contract.field.consignment_commission')}</dt><dd>{item.consignment.commissionPercent}%</dd></div>
            <div className="vx-fact"><dt>{t('contract.field.duration')}</dt><dd>{item.consignment.expiresAt ? dateTime(item.consignment.expiresAt) : '—'}</dd></div>
            <div className="vx-fact"><dt>{t('contract.field.allow_discount')}</dt><dd>{item.consignment.allowDiscount ? `${item.consignment.discountMaxPercent}%` : t('ui.no')}</dd></div>
          </dl>
        </div>
      )}

      {!closed && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.inventory_actions')}</h3></div>
          {permissions.edit_prices && (
            <div className="vx-form-grid">
              <label className="ns-field">
                {t('dealer.col_listed')}
                <input className="ns-input" type="number" min={1} value={listed} onChange={(event) => setListed(event.target.value)} />
              </label>
              <label className="ns-field">
                {t('dealer.col_min')}
                <input className="ns-input" type="number" min={0} value={min} onChange={(event) => setMin(event.target.value)} />
              </label>
              <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onPrice(Math.floor(Number(listed)), Math.floor(Number(min)))}>{t('dealer.save_price')}</button>
            </div>
          )}
          {permissions.edit_slots && (
            <div className="vx-form-grid">
              <label className="ns-field">
                {t('dealer.slot_select')}
                <select className="ns-input" value={slotId} onChange={(event) => setSlotId(event.target.value)}>
                  <option value="">{t('dealer.no_slot')}</option>
                  {slots.filter((slot) => !occupiedByOther.some((other) => other.id === slot.id)).map((slot) => (
                    <option key={slot.id} value={String(slot.id)}>{slot.code}{slot.vehicleId && slot.vehicleId !== item.vehicleId ? ` · ${t('dealer.slot_occupied')}` : ''}</option>
                  ))}
                </select>
              </label>
              <button className="ns-button" disabled={busy} onClick={() => onAssignSlot(slotId ? Number(slotId) : null)}>{t('dealer.assign_slot')}</button>
            </div>
          )}
          <div className="vx-inline-end">
            {permissions.edit_prices && item.source !== 'consignment' && (
              <button className="ns-button ns-button-danger" disabled={busy} onClick={() => onWithdraw('withdrawn_by_staff')}>{t('dealer.withdraw_item')}</button>
            )}
            {permissions.manage_consignment && item.source === 'consignment' && (
              <button className="ns-button ns-button-danger" disabled={busy} onClick={() => onWithdraw('dealer_end_consignment')}>{t('vehicle.request_consignment_end')}</button>
            )}
          </div>
        </div>
      )}

      {item.events && item.events.length > 0 && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('vehicle.history_title')}</h3></div>
          <Timeline events={item.events} showActor />
        </div>
      )}
    </div>
  );
}
