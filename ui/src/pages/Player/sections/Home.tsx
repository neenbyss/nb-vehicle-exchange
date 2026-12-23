import { ArrowRight, CarFront, Check, FileText } from 'lucide-react';
import { t } from '@/services/i18n';
import { money, dateTime } from '@/lib/format';
import { EmptyState, StatusTag } from '@/components/Primitives';
import { VehicleCard } from '@/components/VehicleCard';
import type { Contract, Negotiation, PlayerSnapshot, Vehicle } from '@/types/api';

/** Documents still waiting for this player's own confirmation. */
export function contractsToSign(contracts: Contract[], identifier: string): Contract[] {
  return contracts.filter((contract) => contract.status === 'pending_signature'
    && !Object.values(contract.signatures || {}).some((signature) => signature?.identifier === identifier));
}

interface HomeProps {
  snapshot: PlayerSnapshot;
  onOpenVehicle: (vehicleId: number) => void;
  onOpenNegotiation: (id: number) => void;
  onOpenContract: (id: number) => void;
  onNav: (screen: string) => void;
}

/** What needs the player now, then their vehicles. Everything else lives in its own section. */
export function Home({ snapshot, onOpenVehicle, onOpenNegotiation, onOpenContract, onNav }: HomeProps) {
  const awaiting = snapshot.negotiations.filter((item) => item.awaitingMe);
  const toSign = contractsToSign(snapshot.contracts, snapshot.profile.identifier);

  return (
    <div className="vx-page">
      <div className="ns-panel ns-stack-sm vx-todo">
        <div className="ns-panel-head">
          <h3>{t('player.todo_title')}</h3>
        </div>
        {awaiting.length + toSign.length === 0 ? (
          <EmptyState icon={<Check className="ns-icon" />} titleKey="player.todo_empty" bodyKey="player.todo_empty_hint" />
        ) : (
          <>
            {toSign.length > 0 && (
              <div className="ns-stack-sm">
                <span className="ns-meta">{t('player.todo_sign')}</span>
                {toSign.map((contract) => <ContractRow key={contract.id} contract={contract} onOpen={() => onOpenContract(contract.id)} />)}
              </div>
            )}
            {awaiting.length > 0 && (
              <div className="ns-stack-sm">
                <span className="ns-meta">{t('player.todo_answer')}</span>
                {awaiting.map((item) => <NegotiationRow key={item.id} negotiation={item} onOpen={() => onOpenNegotiation(item.id)} />)}
              </div>
            )}
          </>
        )}
      </div>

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
        {negotiation.type !== 'consignment_cancel' && <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(negotiation.currentPrice)}</strong>}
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
