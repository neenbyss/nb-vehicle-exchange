import type { ComponentType } from 'react';
import {
  ArrowDownLeft, ArrowLeftRight, ArrowUpRight, BadgeCheck, CarFront, Handshake, Plug, Settings, Tag,
} from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import type { VehicleEvent } from '@/types/api';

const ICONS: Record<string, ComponentType<{ className?: string }>> = {
  registered: BadgeCheck,
  imported: CarFront,
  purchase: ArrowDownLeft,
  sale: ArrowUpRight,
  transfer: ArrowLeftRight,
  dealer_intake: ArrowDownLeft,
  dealer_out: ArrowUpRight,
  consignment_start: Handshake,
  consignment_end: Handshake,
  plate_change: Tag,
  admin_correction: Settings,
  integration: Plug,
};

interface TimelineProps {
  events: VehicleEvent[];
  showActor?: boolean;
}

export function Timeline({ events, showActor }: TimelineProps) {
  if (events.length === 0) return <p className="vx-muted">{t('vehicle.no_events')}</p>;
  return (
    <ol className="vx-timeline">
      {events.map((event) => {
        const Icon = ICONS[event.type] || CarFront;
        return (
          <li className="vx-timeline-item" key={event.id}>
            <span className="vx-timeline-dot" aria-hidden="true"><Icon className="ns-icon" /></span>
            <div className="vx-timeline-body">
              <strong>{t(`vehicle.event.${event.type}`)}</strong>
              <span>
                {dateTime(event.createdAt)}
                {event.origin ? ` · ${t(`vehicle.origin.${event.origin}`)}` : ''}
                {showActor && event.actorName ? ` · ${event.actorName}` : ''}
              </span>
              {event.details && <EventDetails details={event.details} />}
            </div>
          </li>
        );
      })}
    </ol>
  );
}

function EventDetails({ details }: { details: Record<string, unknown> }) {
  const parts: string[] = [];
  if (typeof details.from === 'string') parts.push(`${t('vehicle.detail.from')}: ${details.from}`);
  if (typeof details.to === 'string') parts.push(`${t('vehicle.detail.to')}: ${details.to}`);
  if (typeof details.dealerName === 'string') parts.push(details.dealerName);
  if (typeof details.price === 'number') parts.push(money(details.price));
  if (typeof details.from === 'string' && typeof details.to === 'string' && details.from === details.to) parts.length = 0;
  if (typeof details.reason === 'string') parts.push(details.reason);
  if (typeof details.ownerPayout === 'number') parts.push(`${t('contract.field.owner_payout')}: ${money(details.ownerPayout)}`);
  if (parts.length === 0) return null;
  return <p>{parts.join(' · ')}</p>;
}
