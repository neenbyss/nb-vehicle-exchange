import { useState } from 'react';
import { History as HistoryIcon, Search } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState } from '@/components/Primitives';
import { Timeline } from '@/components/Timeline';
import { ContractRow } from '@/pages/Player/sections/Home';
import type { Contract, HistoryData } from '@/types/api';

interface HistoryProps {
  contracts: Contract[];
  lookup: HistoryData | null;
  lookupError: string;
  busy: boolean;
  onLookup: (plate: string) => void;
  onOpenContract: (id: number) => void;
}

export function HistoryView({ contracts, lookup, lookupError, busy, onLookup, onOpenContract }: HistoryProps) {
  const [plate, setPlate] = useState('');
  const completed = contracts.filter((item) => item.status === 'completed');

  return (
    <div className="vx-page">
      <div className="vx-split">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3 className="vx-title-icon"><HistoryIcon className="ns-icon" />{t('history.title')}</h3>
            <span className="ns-meta">{t('history.count', { count: completed.length })}</span>
          </div>
          {completed.length === 0 ? (
            <EmptyState titleKey="history.empty" bodyKey="history.empty_hint" />
          ) : (
            <div className="ns-stack-sm">
              {completed.map((contract) => <ContractRow key={contract.id} contract={contract} onOpen={() => onOpenContract(contract.id)} />)}
            </div>
          )}
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('history.lookup_title')}</h3>
            <span className="ns-meta">{t('history.lookup_hint')}</span>
          </div>
          <div className="vx-inline">
            <input className="ns-input vx-grow" type="text" maxLength={12} placeholder={t('history.plate_placeholder')} value={plate} onChange={(event) => setPlate(event.target.value)} aria-label={t('history.plate_placeholder')} />
            <button className="ns-button" disabled={busy || plate.trim().length < 2} onClick={() => onLookup(plate)}>
              <Search className="ns-icon" /> {t('history.lookup')}
            </button>
          </div>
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
    </div>
  );
}
