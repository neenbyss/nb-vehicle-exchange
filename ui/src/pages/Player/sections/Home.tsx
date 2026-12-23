import { ArrowRight, BellRing, CarFront, FileText, Handshake, Store } from 'lucide-react';
import { t } from '@/services/i18n';
import { money, dateTime } from '@/lib/format';
import { EmptyState, Kpi, StatusTag } from '@/components/Primitives';
import { VehicleCard } from '@/components/VehicleCard';
import type { Contract, Negotiation, PlayerSnapshot, Vehicle } from '@/types/api';

interface HomeProps {
  snapshot: PlayerSnapshot;
  onOpenVehicle: (vehicleId: number) => void;
  onOpenNegotiation: (id: number) => void;
  onOpenContract: (id: number) => void;
  onNav: (screen: string) => void;
  onOpenDealerPanel: (dealerId: number) => void;
}

export function Home({ snapshot, onOpenVehicle, onOpenNegotiation, onOpenContract, onNav, onOpenDealerPanel }: HomeProps) {
  const awaiting = snapshot.negotiations.filter((item) => item.awaitingMe);
  const active = snapshot.negotiations.filter((item) => ['pending', 'negotiating', 'price_agreed', 'pending_signature'].includes(item.status));
  const pendingContracts = snapshot.contracts.filter((item) => item.status === 'pending_signature');
  const recentContracts = snapshot.contracts.slice(0, 4);
  const dealerMembership = snapshot.memberships.find((item) => item.employeeStatus === 'active');

  return (
    <div className="vx-page">
      {dealerMembership && (
        <div className="vx-banner">
          <div>
            <strong>{t('player.membership_title', { dealer: dealerMembership.dealerName })}</strong>
            <span>{t('player.membership_role', { role: t(`role.${dealerMembership.role}`) })}</span>
          </div>
          <button className="ns-button ns-button-primary" onClick={() => onOpenDealerPanel(dealerMembership.dealerId)}>
            <Store className="ns-icon" />
            {t('player.open_dealer_panel')}
          </button>
        </div>
      )}

      <div className="vx-kpi">
        <Kpi labelKey="player.kpi_vehicles" value={String(snapshot.vehicles.length)} />
        <Kpi labelKey="player.kpi_offers" value={String(awaiting.length)} tone={awaiting.length > 0 ? 'warning' : undefined} hint={t('player.kpi_offers_hint')} />
        <Kpi labelKey="player.kpi_negotiations" value={String(active.length)} />
        <Kpi labelKey="player.kpi_contracts" value={String(pendingContracts.length)} tone={pendingContracts.length > 0 ? 'primary' : undefined} hint={t('player.kpi_contracts_hint')} />
      </div>

      <div className="ns-grid">
        <button type="button" className="ns-panel ns-card-interactive vx-quick" onClick={() => onNav('sell')}>
          <span className="vx-quick-icon"><Handshake className="ns-icon" /></span>
          <div>
            <strong>{t('player.quick_sell')}</strong>
            <p>{t('player.quick_sell_hint')}</p>
          </div>
        </button>
        <button type="button" className="ns-panel ns-card-interactive vx-quick" onClick={() => onNav('dealers')}>
          <span className="vx-quick-icon"><Store className="ns-icon" /></span>
          <div>
            <strong>{t('player.quick_dealers')}</strong>
            <p>{t('player.quick_dealers_hint')}</p>
          </div>
        </button>
        <button type="button" className="ns-panel ns-card-interactive vx-quick" onClick={() => onNav('negotiations')}>
          <span className="vx-quick-icon"><BellRing className="ns-icon" /></span>
          <div>
            <strong>{t('player.quick_negotiations')}</strong>
            <p>{t('player.quick_negotiations_hint')}</p>
          </div>
        </button>
      </div>

      <section className="vx-split">
        <div className="ns-panel">
          <div className="ns-panel-head">
            <h3>{t('player.pending_offers')}</h3>
            <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => onNav('negotiations')}>
              {t('ui.see_all')} <ArrowRight className="ns-icon" />
            </button>
          </div>
          {awaiting.length === 0 ? (
            <EmptyState icon={<Handshake className="ns-icon" />} titleKey="player.no_pending_offers" bodyKey="player.no_pending_offers_hint" />
          ) : (
            <div className="ns-stack-sm">
              {awaiting.map((item) => (
                <NegotiationRow key={item.id} negotiation={item} onOpen={() => onOpenNegotiation(item.id)} />
              ))}
            </div>
          )}
        </div>

        <div className="ns-panel">
          <div className="ns-panel-head">
            <h3>{t('player.recent_contracts')}</h3>
            <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => onNav('contracts')}>
              {t('ui.see_all')} <ArrowRight className="ns-icon" />
            </button>
          </div>
          {recentContracts.length === 0 ? (
            <EmptyState icon={<FileText className="ns-icon" />} titleKey="player.no_contracts" bodyKey="player.no_contracts_hint" />
          ) : (
            <div className="ns-stack-sm">
              {recentContracts.map((contract) => (
                <ContractRow key={contract.id} contract={contract} onOpen={() => onOpenContract(contract.id)} />
              ))}
            </div>
          )}
        </div>
      </section>

      <div className="vx-section-title">
        <h3>{t('player.my_vehicles')}</h3>
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => onNav('vehicles')}>
          {t('ui.see_all')} <ArrowRight className="ns-icon" />
        </button>
      </div>
      {snapshot.vehicles.length === 0 ? (
        <EmptyState icon={<CarFront className="ns-icon" />} titleKey="player.no_vehicles" bodyKey="player.no_vehicles_hint" />
      ) : (
        <div className="ns-grid">
          {snapshot.vehicles.slice(0, 4).map((vehicle) => (
            <VehicleCard
              key={vehicle.id}
              vehicle={vehicle}
              status={{ domain: 'vehicle', status: vehicle.transferStatus || 'available' }}
              actions={<span className="ns-meta">{vehicle.valuation ? t('vehicle.estimate_value', { value: money(vehicle.valuation.value) }) : ''}</span>}
              onOpen={() => onOpenVehicle(vehicle.id)}
            />
          ))}
        </div>
      )}
    </div>
  );
}

export function NegotiationRow({ negotiation, onOpen }: { negotiation: Negotiation; onOpen: () => void }) {
  const otherName = negotiation.mySide === 'seller'
    ? (negotiation.buyerName || negotiation.dealerName || t('negotiation.dealer'))
    : negotiation.mySide === 'dealer'
      ? negotiation.sellerName
      : (negotiation.sellerName || negotiation.dealerName);
  return (
    <button type="button" className="vx-row vx-row-button" onClick={onOpen}>
      <span className="vx-row-main">
        <span className="vx-avatar"><CarFront className="ns-icon" /></span>
        <span className="vx-row-copy">
          <strong>{negotiation.vehicle?.modelLabel || negotiation.vehicle?.model} · <span className="vx-plate">{negotiation.vehicle?.plate}</span></strong>
          <span>{t(`negotiation.type.${negotiation.type}`)} · {t('negotiation.with', { name: otherName || '—' })} · {dateTime(negotiation.updatedAt)}</span>
        </span>
      </span>
      <span className="vx-inline-end">
        <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(negotiation.currentPrice)}</strong>
        <StatusTag domain="negotiation" status={negotiation.effectiveStatus || negotiation.status} />
      </span>
    </button>
  );
}

export function ContractRow({ contract, onOpen }: { contract: Contract; onOpen: () => void }) {
  return (
    <button type="button" className="vx-row vx-row-button" onClick={onOpen}>
      <span className="vx-row-main">
        <span className="vx-avatar"><FileText className="ns-icon" /></span>
        <span className="vx-row-copy">
          <strong>{contract.number} · {t(`contract.type.${contract.type}`)}</strong>
          <span>{contract.modelLabel || contract.model} · <span className="vx-plate">{contract.plate}</span> · {dateTime(contract.completedAt || contract.createdAt)}</span>
        </span>
      </span>
      <span className="vx-inline-end">
        <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(contract.price)}</strong>
        <StatusTag domain="contract" status={contract.status} />
      </span>
    </button>
  );
}

export type { Vehicle };
