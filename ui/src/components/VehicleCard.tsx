import { t } from '@/services/i18n';
import { money, km, health } from '@/lib/format';
import { StatusTag } from '@/components/Primitives';
import { VehicleImage } from '@/components/VehicleImage';
import type { Vehicle } from '@/types/api';

interface VehicleCardProps {
  vehicle: Vehicle;
  price?: number;
  priceLabelKey?: string;
  status?: { domain: string; status: string };
  meta?: string;
  actions?: React.ReactNode;
  onOpen?: () => void;
}

export function VehicleCard({ vehicle, price, priceLabelKey, status, meta, actions, onOpen }: VehicleCardProps) {
  const content = (
    <>
      <div className="ns-card-image">
        <VehicleImage src={vehicle.photo} alt={vehicle.modelLabel || vehicle.model} />
        {status && (
          <span className="ns-card-image-tag">
            <StatusTag domain={status.domain} status={status.status} />
          </span>
        )}
      </div>
      <div className="ns-card-copy">
        <h3>{vehicle.modelLabel || vehicle.model}</h3>
        <p>
          <span className="vx-plate">{vehicle.plate}</span>
        </p>
        <p>
          {[vehicle.color, vehicle.mileage !== undefined && vehicle.mileage !== null ? km(vehicle.mileage) : null,
            vehicle.engineHealth !== undefined && vehicle.engineHealth !== null ? `${t('vehicle.engine')} ${health(vehicle.engineHealth)}` : null]
            .filter(Boolean)
            .join(' · ')}
        </p>
        {meta && <p>{meta}</p>}
      </div>
    </>
  );

  return (
    <article className={`ns-card${onOpen ? ' ns-card-interactive' : ''}`}>
      {onOpen ? (
        <button type="button" className="vx-card-open" onClick={onOpen}>
          {content}
        </button>
      ) : (
        <div className="vx-card-open">{content}</div>
      )}
      {(price !== undefined || actions) && (
        <div className="ns-card-action">
          {price !== undefined ? (
            <span>
              {priceLabelKey && <small className="ns-meta">{t(priceLabelKey)} </small>}
              <strong className="vx-price vx-price-sm">{money(price)}</strong>
            </span>
          ) : (
            <span />
          )}
          {actions}
        </div>
      )}
    </article>
  );
}
