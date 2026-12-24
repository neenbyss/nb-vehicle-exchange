import { useEffect, useState, type CSSProperties } from 'react';
import { ArrowLeft, BadgeDollarSign, Bell, CarFront, Check, Store, X } from 'lucide-react';
import { t } from '@/services/i18n';
import { km, money, percent } from '@/lib/format';
import { EmptyState, StatusTag } from '@/components/Primitives';
import { VehicleCard } from '@/components/VehicleCard';
import { VehicleImage } from '@/components/VehicleImage';
import { ConditionMeter, ModsList } from '@/components/VehicleSpecs';
import { CATEGORIES } from '@/lib/categories';
import { DEFAULT_CATALOG_FILTERS, type CatalogFilters } from '@/stores/player';
import type { AutoBuyQuote, CatalogItem, CatalogResponse, DealerSummary } from '@/types/api';

export function Dealers({ dealers, onOpen }: { dealers: DealerSummary[]; onOpen: (dealerId: number) => void }) {
  if (dealers.length === 0) {
    return <EmptyState icon={<Store className="ns-icon" />} titleKey="dealers.empty" bodyKey="dealers.empty_hint" />;
  }
  return (
    <div className="vx-page">
      <div className="vx-section-title">
        <h3>{t('nav.dealers')}</h3>
        <span>{t('dealers.count', { count: dealers.length })}</span>
      </div>
      <div className="ns-grid ns-grid-dealers">
        {dealers.map((dealer) => (
          <article className="vx-dealer-card" key={dealer.id} style={{ '--dealer-accent': dealer.accent || undefined } as CSSProperties}>
            <div className="vx-dealer-cover">
              <span className="vx-dealer-logo">
                {dealer.logo ? <img src={dealer.logo} alt="" /> : (dealer.name || '?').slice(0, 1).toUpperCase()}
              </span>
            </div>
            <div className="vx-dealer-body">
              <div className="vx-inline vx-split-between">
                <h3>{dealer.name}</h3>
                <StatusTag domain="schedule" status={dealer.open === false ? 'closed' : 'open'} />
              </div>
              <p>{dealer.description || t('dealers.no_description')}</p>
              <div className="vx-chips">
                <span className="vx-chip">{t('dealers.available_count', { count: dealer.available ?? 0 })}</span>
                {dealer.autoSaleEnabled && <span className="vx-chip">{t('dealers.auto_sale')}</span>}
                {dealer.autoBuyEnabled && <span className="vx-chip">{t('dealers.auto_buy')}</span>}
                {dealer.consignmentEnabled && <span className="vx-chip">{t('dealers.consignment')}</span>}
              </div>
            </div>
            <div className="vx-dealer-foot">
              <button className="ns-button ns-button-primary" onClick={() => onOpen(dealer.id)}>
                <CarFront className="ns-icon" /> {t('dealers.view_catalog')}
              </button>
            </div>
          </article>
        ))}
      </div>
    </div>
  );
}

interface CatalogProps {
  catalog: CatalogResponse;
  filters: CatalogFilters;
  onFilters: (filters: Partial<CatalogFilters>) => void;
  onBack: () => void;
  onOpenItem: (dealerId: number, inventoryId: number) => void;
  onAttention: (dealerId: number) => void;
  onAutoBuy: (dealerId: number) => void;
  busy: boolean;
}

export function Catalog({ catalog, filters, onFilters, onBack, onOpenItem, onAttention, onAutoBuy, busy }: CatalogProps) {
  const dealer = catalog.dealer;
  const [search, setSearch] = useState(filters.search);
  const [maxPrice, setMaxPrice] = useState(filters.maxPrice);
  const filtered = search !== '' || maxPrice !== '' || filters.category !== '';

  // Typed filters wait for a pause so the server gets one request, not one per key.
  useEffect(() => {
    if (search === filters.search && maxPrice === filters.maxPrice) return undefined;
    const id = setTimeout(() => onFilters({ search, maxPrice }), 300);
    return () => clearTimeout(id);
  }, [search, maxPrice, filters.search, filters.maxPrice, filters.category, filters.sort]);

  const clearFilters = () => {
    setSearch('');
    setMaxPrice('');
    onFilters({ ...DEFAULT_CATALOG_FILTERS, sort: filters.sort });
  };

  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
      </div>
      <div className="vx-banner vx-banner-bar" style={{ '--dealer-accent': dealer.accent || undefined } as CSSProperties}>
        <div>
          <strong className="vx-heading-sm">{dealer.name}</strong>
          <span>{dealer.description || t('dealers.no_description')}</span>
        </div>
        <div className="ns-actions">
          <StatusTag domain="schedule" status={catalog.open ? 'open' : 'closed'} />
          {catalog.autoBuyEnabled && (
            <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onAutoBuy(dealer.id)}>
              <BadgeDollarSign className="ns-icon" /> {t('dealers.sell_auto')}
            </button>
          )}
          <button className="ns-button ns-button-sm ns-button-primary" disabled={busy} onClick={() => onAttention(dealer.id)}>
            <Bell className="ns-icon" /> {t('dealers.request_attention')}
          </button>
        </div>
      </div>

      {catalog.autoSaleEnabled && (
        <div className="ns-notice" data-state="info">
          {t('dealers.auto_sale_hint', { discount: catalog.autoSale?.discountPercent || 0 })}
        </div>
      )}

      <div className="ns-toolbar">
        <input className="ns-input ns-search" type="search" maxLength={64} placeholder={t('dealers.search_placeholder')} value={search} onChange={(event) => setSearch(event.target.value)} aria-label={t('dealers.search_placeholder')} />
        <div className="vx-inline">
          <input className="ns-input vx-input-price" type="number" min={1} step={1000} placeholder={t('dealers.max_price')} value={maxPrice} onChange={(event) => setMaxPrice(event.target.value)} aria-label={t('dealers.max_price')} />
          <select className="ns-input vx-select-md" value={filters.category} onChange={(event) => onFilters({ category: event.target.value, search, maxPrice })} aria-label={t('dealers.filter_category')}>
            <option value="">{t('dealers.all_categories')}</option>
            {CATEGORIES.map((category) => (
              <option key={category} value={category}>{t(`category.${category}`)}</option>
            ))}
          </select>
          <select className="ns-input vx-select-md" value={filters.sort} onChange={(event) => onFilters({ sort: event.target.value, search, maxPrice })} aria-label={t('dealers.sort')}>
            <option value="newest">{t('dealers.sort_newest')}</option>
            <option value="price_asc">{t('dealers.sort_price_asc')}</option>
            <option value="price_desc">{t('dealers.sort_price_desc')}</option>
            <option value="oldest">{t('dealers.sort_oldest')}</option>
          </select>
        </div>
      </div>

      <div className="vx-result-bar" role="status">
        <span>{t('dealers.results', { count: catalog.items.length })}</span>
        {filtered && (
          <button className="ns-button ns-button-sm ns-button-ghost" onClick={clearFilters}><X className="ns-icon" /> {t('dealers.clear_filters')}</button>
        )}
      </div>

      {catalog.items.length === 0 ? (
        <EmptyState icon={<CarFront className="ns-icon" />} titleKey="dealers.catalog_empty" bodyKey="dealers.catalog_empty_hint" />
      ) : (
        <div className="ns-grid">
          {catalog.items.map((item) => (
            <VehicleCard
              key={item.id}
              vehicle={item.vehicle}
              price={item.listedPrice}
              status={{ domain: 'inventory', status: item.status }}
              meta={`${t('dealers.age_days', { days: item.ageDays ?? 0 })}${item.source === 'consignment' ? ` · ${t('dealers.consignment')}` : ''}`}
              actions={<button className="ns-button ns-button-sm" onClick={() => onOpenItem(dealer.id, item.id)}>{t('ui.details')}</button>}
              onOpen={() => onOpenItem(dealer.id, item.id)}
            />
          ))}
        </div>
      )}
    </div>
  );
}

interface CatalogItemProps {
  item: CatalogItem;
  wallet: { bank: number; cash: number };
  busy: boolean;
  onBack: () => void;
  onBuy: (dealerId: number, inventoryId: number) => void;
  onAttention: (dealerId: number) => void;
}

export function CatalogItemView({ item, wallet, busy, onBack, onBuy, onAttention }: CatalogItemProps) {
  const [confirming, setConfirming] = useState(false);
  const vehicle = item.vehicle;
  const valuation = item.valuation;
  const canBuy = !item.ownedByViewer && item.autoSale && item.open && (item.status === 'available' || item.status === 'consignment');
  // The server decides what is charged; the sheet only shows it.
  const charge = canBuy ? item.autoSalePrice ?? item.listedPrice : item.listedPrice;
  const account = item.autoSaleMethod === 'cash' ? 'cash' : 'bank';
  const shortfall = canBuy ? Math.max(0, charge - wallet[account]) : 0;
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
            {item.source === 'consignment' && item.status !== 'consignment' && <StatusTag domain="inventory" status="consignment" />}
          </div>
        </div>
        <div className="vx-hero-body">
          <div>
            <h2>{vehicle.modelLabel || vehicle.model}</h2>
            <div className="vx-hero-plate">
              <span className="vx-plate">{vehicle.plate}</span>
              <span>{t(`category.${vehicle.category || 'other'}`)}</span>
              <span>· {item.dealer.name}</span>
            </div>
          </div>
          <div className="vx-price-row">
            <div className="vx-price">
              <small>{t('dealers.sale_price')}</small>
              {money(charge)}
              {charge < item.listedPrice && <s className="vx-price-was">{money(item.listedPrice)}</s>}
            </div>
            <div className="vx-align-end">
              <StatusTag domain="schedule" status={item.open ? 'open' : 'closed'} />
              <p className="ns-meta">{t('dealers.age_days', { days: item.ageDays })}</p>
            </div>
          </div>

          {item.status === 'sold' ? null : item.ownedByViewer ? (
            <div className="vx-banner">
              <div>
                <strong>{t('dealers.own_title')}</strong>
                <span>{t('dealers.own_body')}</span>
              </div>
            </div>
          ) : canBuy ? (
            <div className="vx-banner">
              <div>
                <strong>{t('dealers.auto_sale_title')}</strong>
                <span>{t('dealers.auto_sale_body')}</span>
                <span className="vx-balance" data-short={shortfall > 0 || undefined}>
                  {shortfall > 0
                    ? t('dealers.shortfall', { amount: money(shortfall), account: t(`payment.${account}`) })
                    : t('dealers.balance_after', { amount: money(wallet[account] - charge), account: t(`payment.${account}`) })}
                </span>
              </div>
              {confirming ? (
                <div className="ns-actions">
                  <button className="ns-button ns-button-sm" disabled={busy} onClick={() => setConfirming(false)}>{t('ui.cancel')}</button>
                  <button className="ns-button ns-button-sm ns-button-primary" disabled={busy || shortfall > 0} onClick={() => { setConfirming(false); onBuy(item.dealerId, item.id); }}>
                    <Check className="ns-icon" /> {t('dealers.confirm_buy', { price: money(charge) })}
                  </button>
                </div>
              ) : (
                <button className="ns-button ns-button-primary" disabled={busy || shortfall > 0} onClick={() => setConfirming(true)}>
                  <BadgeDollarSign className="ns-icon" /> {t('dealers.buy_now')}
                </button>
              )}
            </div>
          ) : (
            <div className="vx-banner">
              <div>
                <strong>{item.open ? t('dealers.attention_title') : t('dealers.closed_title')}</strong>
                <span>{item.open ? t('dealers.attention_body') : t('dealers.closed_body')}</span>
              </div>
              <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onAttention(item.dealerId)}>
                <Bell className="ns-icon" /> {t('dealers.request_attention')}
              </button>
            </div>
          )}
        </div>
      </section>

      <dl className="vx-facts">
        <div className="vx-fact"><dt>{t('vehicle.color')}</dt><dd>{vehicle.color || t('ui.not_available')}</dd></div>
        <div className="vx-fact"><dt>{t('vehicle.mileage')}</dt><dd>{vehicle.mileage !== undefined && vehicle.mileage !== null ? km(vehicle.mileage) : t('ui.not_available')}</dd></div>
        <div className="vx-fact"><dt>{t('vehicle.category')}</dt><dd>{t(`category.${vehicle.category || 'other'}`)}</dd></div>
        <div className="vx-fact"><dt>{t('vehicle.registration')}</dt><dd>{t(`status.registration.${vehicle.registrationStatus || 'active'}`)}</dd></div>
      </dl>

      <div className="vx-split vx-split-even">
        <div className="vx-stack">
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('vehicle.condition_title')}</h3></div>
            <ConditionMeter value={vehicle.engineHealth} label={t('vehicle.engine')} />
            <ConditionMeter value={vehicle.bodyHealth} label={t('vehicle.body')} />
          </div>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('vehicle.mods_title')}</h3></div>
            <ModsList mods={vehicle.mods} />
          </div>
        </div>
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('vehicle.valuation_title')}</h3>
            <span className="ns-meta">{t('valuation.confidence', { value: percent(valuation.confidence * 100) })}</span>
          </div>
          <div className="vx-price vx-price-md">{money(valuation.value)}</div>
          <p className="ns-meta">{t('valuation.public_hint')}</p>
          {valuation.limitations.length > 0 && (
            <p className="ns-meta">{t('valuation.limitations')}: {valuation.limitations.map((limit) => t(`valuation.limit.${limit}`)).join(' · ')}</p>
          )}
        </div>
      </div>
    </div>
  );
}

interface SellProps {
  dealers: DealerSummary[];
  vehicles: { id: number; label: string; plate: string; photo?: string; canSell: boolean; blocked?: string; estimate?: number }[];
  nearby: { src: number; identifier?: string; name?: string; distance: number }[];
  selectedVehicleId: number | null;
  targetSrc?: number;
  targetName?: string;
  autoBuyDealerId: number | null;
  quote: AutoBuyQuote | null;
  paymentMethods: string[];
  busy: boolean;
  onSelectVehicle: (id: number) => void;
  onCreateOffer: (payload: { vehicleId: number; buyerIdentifier: string; price: number; note?: string; paymentMethod: string }) => void;
  onSelectDealer: (dealerId: number | null) => void;
  onQuote: (vehicleId: number, dealerId: number) => void;
  onAutoBuy: (vehicleId: number, dealerId: number) => void;
}

export function Sell({ dealers, vehicles, nearby, selectedVehicleId, targetSrc, targetName, autoBuyDealerId, quote, paymentMethods, busy, onSelectVehicle, onCreateOffer, onSelectDealer, onQuote, onAutoBuy }: SellProps) {
  const [mode, setMode] = useState<'player' | 'dealer'>(autoBuyDealerId ? 'dealer' : 'player');
  const [buyerSrc, setBuyerSrc] = useState<number | null>(targetSrc ?? null);
  const [price, setPrice] = useState('');
  const [note, setNote] = useState('');
  const [method, setMethod] = useState(paymentMethods[0] || 'bank');
  const sellable = vehicles.filter((vehicle) => vehicle.canSell);
  const selected = sellable.find((vehicle) => vehicle.id === selectedVehicleId) || null;
  const buyer = nearby.find((player) => player.src === buyerSrc) || null;
  const autoDealers = dealers.filter((dealer) => dealer.autoBuyEnabled);
  const autoDealer = autoDealers.find((dealer) => dealer.id === autoBuyDealerId) || null;

  const submit = () => {
    if (!selected || !buyer?.identifier) return;
    const value = Math.floor(Number(price));
    if (!value || value <= 0) return;
    onCreateOffer({ vehicleId: selected.id, buyerIdentifier: buyer.identifier, price: value, note: note || undefined, paymentMethod: method });
  };

  return (
    <div className="vx-page">
      <div className="vx-tabs" role="tablist">
        <button role="tab" className="vx-tab" aria-selected={mode === 'player'} onClick={() => setMode('player')}>{t('sell.mode_player')}</button>
        <button role="tab" className="vx-tab" aria-selected={mode === 'dealer'} onClick={() => setMode('dealer')}>{t('sell.mode_dealer')}</button>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('sell.step_vehicle')}</h3>
          <span className="ns-meta">{t('sell.step_vehicle_hint')}</span>
        </div>
        {sellable.length === 0 ? (
          <EmptyState icon={<CarFront className="ns-icon" />} titleKey="sell.no_vehicles" bodyKey="sell.no_vehicles_hint" />
        ) : (
          <div className="ns-grid ns-grid-pick">
            {sellable.map((vehicle) => (
              <button key={vehicle.id} type="button" className="ns-card ns-card-interactive vx-card-pick" aria-pressed={selectedVehicleId === vehicle.id} onClick={() => onSelectVehicle(vehicle.id)}>
                <div className="ns-card-image vx-card-image-sm">
                  <VehicleImage src={vehicle.photo} alt={vehicle.label} />
                </div>
                <div className="ns-card-copy">
                  <h3>{vehicle.label}</h3>
                  <p><span className="vx-plate">{vehicle.plate}</span></p>
                  {vehicle.estimate !== undefined && <p>{t('vehicle.estimate_value', { value: money(vehicle.estimate) })}</p>}
                </div>
              </button>
            ))}
          </div>
        )}
      </div>

      {mode === 'player' ? (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('sell.step_buyer')}</h3>
            <span className="ns-meta">{t('sell.step_buyer_hint')}</span>
          </div>
          {nearby.length === 0 ? (
            <EmptyState icon={<Store className="ns-icon" />} titleKey="sell.no_buyer_nearby" bodyKey="sell.no_buyer_nearby_hint" />
          ) : (
            <div className="vx-chips">
              {nearby.map((player) => (
                <button key={player.src} type="button" className="vx-chip" aria-pressed={buyerSrc === player.src} onClick={() => setBuyerSrc(player.src)}>
                  {player.name || player.identifier} · {player.distance}m{targetSrc === player.src && targetName ? '' : ''}
                </button>
              ))}
            </div>
          )}
          <div className="vx-form-grid">
            <label className="ns-field">
              {t('sell.price_label')}
              <input className="ns-input" type="number" min={1} step={1} value={price} placeholder={selected?.estimate ? String(selected.estimate) : '0'} onChange={(event) => setPrice(event.target.value)} />
            </label>
            <label className="ns-field">
              {t('sell.payment_label')}
              <select className="ns-input" value={method} onChange={(event) => setMethod(event.target.value)}>
                {paymentMethods.map((option) => <option key={option} value={option}>{t(`payment.${option}`)}</option>)}
              </select>
            </label>
            <label className="ns-field">
              {t('sell.note_label')}
              <input className="ns-input" type="text" maxLength={160} value={note} onChange={(event) => setNote(event.target.value)} placeholder={t('negotiation.note_placeholder')} />
            </label>
            <button className="ns-button ns-button-primary" disabled={busy || !selected || !buyer?.identifier || !price} onClick={submit}>
              {t('sell.send_offer')}
            </button>
          </div>
          {selected && selected.estimate !== undefined && (
            <p className="vx-muted">{t('sell.estimate_hint', { value: money(selected.estimate) })}</p>
          )}
        </div>
      ) : (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('sell.step_dealer')}</h3>
            <span className="ns-meta">{t('sell.step_dealer_hint')}</span>
          </div>
          {autoDealers.length === 0 ? (
            <EmptyState icon={<Store className="ns-icon" />} titleKey="sell.no_auto_dealers" bodyKey="sell.no_auto_dealers_hint" />
          ) : (
            <div className="vx-chips">
              {autoDealers.map((dealer) => (
                <button key={dealer.id} type="button" className="vx-chip" aria-pressed={autoBuyDealerId === dealer.id} onClick={() => onSelectDealer(dealer.id)}>
                  {dealer.name}
                </button>
              ))}
            </div>
          )}
          {autoDealer && (
            <div className="vx-inline">
              <button className="ns-button" disabled={busy || !selected || !autoDealer} onClick={() => selected && onQuote(selected.id, autoDealer.id)}>
                {t('sell.get_quote')}
              </button>
              {quote && (
                <span className="vx-muted">
                  {t('sell.quote_result', { dealer: quote.dealerName, offer: money(quote.offer) })}
                </span>
              )}
            </div>
          )}
          {quote && autoDealer && selected && (
            <div className="vx-banner">
              <div>
                <strong>{t('sell.auto_buy_title', { dealer: quote.dealerName })}</strong>
                <span>{t('sell.auto_buy_body', { offer: money(quote.offer), estimate: money(quote.estimate.value) })}</span>
              </div>
              <button className="ns-button ns-button-primary" disabled={busy || !quote.accepted} onClick={() => onAutoBuy(selected.id, autoDealer.id)}>
                <Check className="ns-icon" /> {t('sell.auto_buy_confirm')}
              </button>
            </div>
          )}
        </div>
      )}
    </div>
  );
}
