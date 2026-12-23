import { useState } from 'react';
import { Search } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { Timeline } from '@/components/Timeline';
import type { HistoryData } from '@/types/api';

interface HistoryProps {
  lookup: HistoryData | null;
  lookupError: string;
  busy: boolean;
  onLookup: (plate: string) => void;
}

/** Public record of any plate. The player's own purchases and sales are their completed documents. */
export function HistoryView({ lookup, lookupError, busy, onLookup }: HistoryProps) {
  const [plate, setPlate] = useState('');

  return (
    <div className="vx-page">
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('history.lookup_title')}</h3>
          <span className="ns-meta">{t('history.lookup_hint')}</span>
        </div>
        <form className="vx-inline" onSubmit={(event) => { event.preventDefault(); if (!busy && plate.trim().length >= 2) onLookup(plate); }}>
          <input className="ns-input vx-grow" type="text" maxLength={12} placeholder={t('history.plate_placeholder')} value={plate} onChange={(event) => setPlate(event.target.value)} aria-label={t('history.plate_placeholder')} />
          <button type="submit" className="ns-button" disabled={busy || plate.trim().length < 2}>
            <Search className="ns-icon" /> {t('history.lookup')}
          </button>
        </form>
        {lookupError && <div className="ns-notice" data-state="error">{t(`errors.${lookupError}`)}</div>}
        {lookup && (
          <div className="ns-stack-sm">
            <div>
              <strong className="vx-heading-sm">{lookup.modelLabel || lookup.model}</strong>
              <div className="vx-inline">
                <span className="vx-plate">{lookup.plate}</span>
                {lookup.transfers !== undefined && <span className="ns-meta">{t('history.transfers', { count: lookup.transfers })}</span>}
                {lookup.available && <span className="ns-status-tag" data-state="success">{t('history.for_sale', { price: money(lookup.listedPrice || 0) })}</span>}
              </div>
            </div>
            <Timeline events={lookup.events} />
          </div>
        )}
        {!lookup && !lookupError && <p className="vx-muted">{t('history.lookup_empty')}</p>}
        {lookup && <p className="ns-meta">{t('history.lookup_updated', { date: dateTime(Math.floor(Date.now() / 1000)) })}</p>}
      </div>
    </div>
  );
}
