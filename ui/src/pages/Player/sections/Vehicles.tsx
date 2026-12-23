import { ArrowLeft, BadgeCheck, CarFront, History, Tag } from 'lucide-react';
import { t } from '@/services/i18n';
import { ConditionMeter, ModsList, installedCount } from '@/components/VehicleSpecs';
import { dateTime, km, money, percent } from '@/lib/format';
import { EmptyState, Loading, StatusTag } from '@/components/Primitives';
import { Timeline } from '@/components/Timeline';
import { VehicleCard } from '@/components/VehicleCard';
import { VehicleImage } from '@/components/VehicleImage';
import type { HistoryData, Vehicle } from '@/types/api';

export function Vehicles({ vehicles, onOpen, onSell, onSync, busy }: { vehicles: Vehicle[]; onOpen: (id: number) => void; onSell: (vehicle: Vehicle) => void; onSync: () => void; busy: boolean }) {
  return (
    <div className="vx-page">
      <div className="vx-section-title">
        <h3>{t('player.my_vehicles')}</h3>
        <button className="ns-button ns-button-sm" disabled={busy} onClick={onSync}>
          {t('player.sync_vehicles')}
        </button>
      </div>
      {vehicles.length === 0 ? (
        <EmptyState icon={<CarFront className="ns-icon" />} titleKey="player.no_vehicles" bodyKey="player.no_vehicles_hint" />
      ) : (
        <div className="ns-grid">
          {vehicles.map((vehicle) => (
            <VehicleCard
              key={vehicle.id}
              vehicle={vehicle}
              status={{ domain: 'vehicle', status: vehicle.transferStatus || 'available' }}
              meta={vehicle.canSell === false && vehicle.sellBlockedReason ? t(`errors.${vehicle.sellBlockedReason}`) : undefined}
              actions={
                vehicle.canSell !== false ? (
                  <button className="ns-button ns-button-sm ns-button-primary" onClick={() => onSell(vehicle)}>
                    <Tag className="ns-icon" /> {t('vehicle.sell')}
                  </button>
                ) : (
                  <StatusTag domain="vehicle" status={vehicle.transferStatus || 'available'} />
                )
              }
              onOpen={() => onOpen(vehicle.id)}
            />
          ))}
        </div>
      )}
    </div>
  );
}

interface VehicleDetailProps {
  vehicle: Vehicle | null;
  history: HistoryData | null;
  loading: boolean;
  onBack: () => void;
  onSell: (vehicle: Vehicle) => void;
  onEndConsignment: (inventoryId: number) => void;
  onRefreshHistory: (vehicleId: number) => void;
  busy: boolean;
}

export function VehicleDetail({ vehicle, history, loading, onBack, onSell, onEndConsignment, onRefreshHistory, busy }: VehicleDetailProps) {
  if (loading || !vehicle) {
    return (
      <div className="vx-page">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
        <Loading />
      </div>
    );
  }
  const mods = vehicle.mods || {};
  const valuation = vehicle.valuation;
  const listing = vehicle.listing;
  const negotiation = vehicle.negotiation;
  const isConsignedByMe = listing?.source === 'consignment' && listing.consignment?.ownerIdentifier === vehicle.ownerRef;

  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
      </div>

      <section className="vx-hero">
        <div className="vx-hero-media">
          <VehicleImage src={vehicle.photo} alt={vehicle.modelLabel || vehicle.model} />
          <div className="vx-hero-media-tags">
            <StatusTag domain="vehicle" status={vehicle.transferStatus || 'available'} />
            {vehicle.registrationStatus && vehicle.registrationStatus !== 'active' && <StatusTag domain="registration" status={vehicle.registrationStatus} />}
          </div>
        </div>
        <div className="vx-hero-body">
          <div>
            <h2>{vehicle.modelLabel || vehicle.model}</h2>
            <div className="vx-hero-plate">
              <span className="vx-plate">{vehicle.plate}</span>
              <span>{t(`category.${vehicle.category || 'other'}`)}</span>
            </div>
          </div>

          {valuation && (
            <div className="vx-price-row">
              <div className="vx-price">
                <small>{t('vehicle.estimate_label')}</small>
                {money(valuation.value)}
              </div>
              <div className="vx-align-end">
                <StatusTag domain="valuation" status={valuation.confidence >= 0.85 ? 'high' : valuation.confidence >= 0.6 ? 'medium' : 'low'} label={t('valuation.confidence', { value: percent(valuation.confidence * 100) })} />
              </div>
            </div>
          )}
          {valuation && (
            <p className="ns-meta">
              {t('valuation.public_hint')}
              {valuation.limitations.length > 0 && ` ${t('valuation.limitations')}: ${valuation.limitations.map((limit) => t(`valuation.limit.${limit}`)).join(' · ')}`}
            </p>
          )}

          <div className="vx-inline ns-actions-start">
            {vehicle.canSell && (
              <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onSell(vehicle)}>
                <Tag className="ns-icon" /> {t('vehicle.sell')}
              </button>
            )}
            {vehicle.canSell === false && vehicle.sellBlockedReason && (
              <span className="ns-notice" data-state="info">{t(`errors.${vehicle.sellBlockedReason}`)}</span>
            )}
          </div>

          {listing && (
            <div className="vx-banner">
              <div>
                <strong>{t('vehicle.in_dealer', { dealer: listing.dealerName || '' })}</strong>
                <span>
                  {t(`status.inventory.${listing.status}`)} · {money(listing.listedPrice)}
                  {listing.consignment && listing.consignment.ownerIdentifier === vehicle.ownerRef ? ` · ${t('vehicle.consignment_commission', { percent: listing.consignment.commissionPercent || 0 })}` : ''}
                </span>
              </div>
              {isConsignedByMe && listing.status !== 'sold' && listing.status !== 'withdrawn' && (
                <button className="ns-button ns-button-sm" disabled={busy} onClick={() => onEndConsignment(listing.id)}>
                  {t('vehicle.request_consignment_end')}
                </button>
              )}
            </div>
          )}

          {negotiation && (
            <div className="vx-banner">
              <div>
                <strong>{t('vehicle.open_negotiation')}</strong>
                <span>{money(negotiation.currentPrice)} · {t(`status.negotiation.${negotiation.status}`)}</span>
              </div>
              <StatusTag domain="negotiation" status={negotiation.status} />
            </div>
          )}
        </div>
      </section>

      <div className="vx-section-title">
        <h3>{t('vehicle.data_title')}</h3>
        <span>{t('vehicle.data_hint')}</span>
      </div>
      <dl className="vx-facts">
        <div className="vx-fact">
          <dt>{t('vehicle.color')}</dt>
          <dd>{vehicle.color || t('ui.not_available')}</dd>
        </div>
        <div className="vx-fact">
          <dt>{t('vehicle.mileage')}</dt>
          <dd>{vehicle.mileage !== undefined && vehicle.mileage !== null ? km(vehicle.mileage) : t('ui.not_available')}</dd>
        </div>
        <div className="vx-fact">
          <dt>{t('vehicle.acquired')}</dt>
          <dd>{vehicle.acquiredAt ? dateTime(vehicle.acquiredAt) : t('ui.not_available')}</dd>
        </div>
        <div className="vx-fact">
          <dt>{t('vehicle.registration')}</dt>
          <dd>{t(`status.registration.${vehicle.registrationStatus || 'active'}`)}</dd>
        </div>
        <div className="vx-fact">
          <dt>{t('vehicle.transfers')}</dt>
          <dd>{vehicle.transferCount ?? 0}</dd>
        </div>
      </dl>

      <div className="vx-split vx-split-even">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('vehicle.condition_title')}</h3>
          </div>
          <ConditionMeter value={vehicle.engineHealth} label={t('vehicle.engine')} />
          <ConditionMeter value={vehicle.bodyHealth} label={t('vehicle.body')} />
          <p className="ns-meta">{t('vehicle.condition_missing_hint')}</p>
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('vehicle.mods_title')}</h3>
            <span className="ns-meta">{t('vehicle.mods_count', { count: installedCount(mods) })}</span>
          </div>
          <ModsList mods={mods} />
        </div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3 className="vx-title-icon"><History className="ns-icon" />{t('vehicle.history_title')}</h3>
          <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => onRefreshHistory(vehicle.id)}>{t('ui.refresh')}</button>
        </div>
        {history ? <Timeline events={history.events} showActor /> : <Loading />}
        {history && history.plates && history.plates.length > 1 && (
          <div className="vx-block">
            <span className="ns-meta">{t('vehicle.previous_plates')}</span>
            <div className="vx-chips">
              {history.plates.map((entry) => (
                <span className="vx-chip" key={entry.id}>
                  {entry.plate}{entry.active ? ` · ${t('vehicle.current_plate')}` : ''}
                </span>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

export { BadgeCheck };
