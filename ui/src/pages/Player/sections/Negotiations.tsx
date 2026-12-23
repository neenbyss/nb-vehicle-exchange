import { useMemo, useState } from 'react';
import { ArrowLeft, Check, FileSignature, Handshake, MessageSquareReply, ShieldAlert, X } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, StatusTag } from '@/components/Primitives';
import { VehicleImage } from '@/components/VehicleImage';
import { NegotiationRow } from '@/pages/Player/sections/Home';
import type { Negotiation } from '@/types/api';
import { generateContractItem } from '@/stores/contractSign';

/** Each deal is in exactly one tab: your turn, still running, or closed. */
type Filter = 'awaiting' | 'active' | 'finished';

interface NegotiationsProps {
  negotiations: Negotiation[];
  onOpen: (id: number) => void;
}

const OPEN = ['pending', 'negotiating', 'price_agreed', 'pending_signature'];

export function Negotiations({ negotiations, onOpen }: NegotiationsProps) {
  const groups = useMemo(() => {
    const open = (item: Negotiation) => OPEN.includes(item.status);
    return {
      awaiting: negotiations.filter((item) => item.awaitingMe),
      active: negotiations.filter((item) => open(item) && !item.awaitingMe),
      finished: negotiations.filter((item) => !open(item)),
    } as Record<Filter, Negotiation[]>;
  }, [negotiations]);
  const [filter, setFilter] = useState<Filter>(groups.awaiting.length === 0 && groups.active.length > 0 ? 'active' : 'awaiting');
  const list = groups[filter];

  return (
    <div className="vx-page">
      <div className="ns-toolbar">
        <div className="vx-tabs" role="tablist">
          {(['awaiting', 'active', 'finished'] as Filter[]).map((key) => (
            <button key={key} role="tab" className="vx-tab" aria-selected={filter === key} onClick={() => setFilter(key)}>
              {t(`negotiation.tab.${key}`)} ({groups[key].length})
            </button>
          ))}
        </div>
      </div>

      {list.length === 0 ? (
        <EmptyState icon={<Handshake className="ns-icon" />} titleKey={`negotiation.empty.${filter}`} bodyKey="negotiation.empty_hint" />
      ) : (
        <div className="ns-stack-sm">
          {list.map((item) => (
            <NegotiationRow key={item.id} negotiation={item} onOpen={() => onOpen(item.id)} />
          ))}
        </div>
      )}
    </div>
  );
}

interface DetailProps {
  negotiation: Negotiation;
  busy: boolean;
  onBack: () => void;
  onCounter: (amount: number, note?: string) => void;
  onAccept: () => void;
  onReject: () => void;
  onCancel: () => void;
  onApprove: () => void;
  onOpenContract: (contractId: number) => void;
  onGenerate: () => void;
}

export function NegotiationDetail({ negotiation, busy, onBack, onCounter, onAccept, onReject, onCancel, onApprove, onOpenContract, onGenerate }: DetailProps) {
  const [amount, setAmount] = useState<string>('');
  const [note, setNote] = useState('');
  const vehicle = negotiation.vehicle;
  const approval = negotiation.approval;
  const isOpen = OPEN.includes(negotiation.status);
  const awaitingApproval = approval?.required === true && approval?.approved !== true;

  const submitCounter = () => {
    const value = Math.floor(Number(amount));
    if (!value || value <= 0) return;
    onCounter(value, note || undefined);
    setAmount('');
    setNote('');
  };

  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
      </div>

      <div className="vx-split">
        <div className="ns-stack">
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head">
              <h3>{t(`negotiation.type.${negotiation.type}`)}</h3>
              <StatusTag domain="negotiation" status={negotiation.effectiveStatus || negotiation.status} />
            </div>
            <div className="vx-inline">
              <div className="vx-thumb vx-thumb-lg">
                <VehicleImage src={vehicle?.photo} alt={vehicle?.modelLabel || vehicle?.model || ''} />
              </div>
              <div className="vx-row-copy">
                <strong className="vx-row-title">{vehicle?.modelLabel || vehicle?.model}</strong>
                <span><span className="vx-plate">{vehicle?.plate}</span>{vehicle?.mileage !== undefined && vehicle?.mileage !== null ? ` · ${vehicle.mileage} km` : ''}</span>
                <span>
                  {negotiation.dealerName ? `${negotiation.dealerName} · ` : ''}
                  {negotiation.mySide === 'seller' ? t('negotiation.with', { name: negotiation.buyerName || negotiation.dealerName || '—' }) : t('negotiation.with', { name: negotiation.sellerName || negotiation.dealerName || '—' })}
                </span>
              </div>
            </div>
            <dl className="vx-facts">
              {negotiation.type !== 'consignment_cancel' && (
                <>
                  <div className="vx-fact"><dt>{t('negotiation.initial_price')}</dt><dd>{money(negotiation.initialPrice)}</dd></div>
                  <div className="vx-fact"><dt>{t('negotiation.current_price')}</dt><dd className="vx-amount">{money(negotiation.currentPrice)}</dd></div>
                </>
              )}
              <div className="vx-fact"><dt>{t('negotiation.expires')}</dt><dd>{negotiation.expiresAt ? dateTime(negotiation.expiresAt) : '—'}</dd></div>
              <div className="vx-fact"><dt>{t('negotiation.your_side')}</dt><dd>{negotiation.mySide ? t(`negotiation.side.${negotiation.mySide}`) : '—'}</dd></div>
            </dl>
            {approval?.required === true && (
              <div className="ns-notice" data-state={approval.approved ? 'success' : 'info'}>
                {approval.approved ? t('negotiation.approval_given', { name: approval.approvedBy || '—' }) : t('negotiation.awaiting_approval')}
              </div>
            )}
            {negotiation.contractId && (
              <div className="vx-banner">
                <div>
                  <strong>{t('negotiation.contract_ready')}</strong>
                  <span>{t('negotiation.contract_ready_hint')}</span>
                </div>
                <button className="ns-button ns-button-primary" onClick={() => onOpenContract(negotiation.contractId!)}>
                  <FileSignature className="ns-icon" /> {t('negotiation.open_contract')}
                </button>
              </div>
            )}
          </div>

          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head">
              <h3>{t('negotiation.history_title')}</h3>
              <span className="ns-meta">{t('negotiation.history_hint')}</span>
            </div>
            <ol className="vx-offers">
              {negotiation.offers.map((offer) => (
                <li className="vx-offer" key={offer.id} data-action={offer.action}>
                  <div>
                    <strong>{t(`negotiation.action.${offer.action}`)}</strong>
                    <span>
                      {offer.actorName || t('ui.system')} · {t(`negotiation.side.${offer.side}`)} · {dateTime(offer.createdAt)}
                      {offer.note ? ` · ${offer.note}` : ''}
                    </span>
                  </div>
                  {offer.amount ? <span className="vx-offer-amount">{money(offer.amount)}</span> : <span />}
                </li>
              ))}
            </ol>
          </div>
        </div>

        <div className="ns-stack">
          {isOpen && (
            <div className="ns-panel ns-stack-sm">
              <div className="ns-panel-head">
                <h3>{t('negotiation.actions_title')}</h3>
              </div>
              {negotiation.canApprove && (
                <button className="ns-button ns-button-primary" disabled={busy} onClick={onApprove}>
                  <ShieldAlert className="ns-icon" /> {t('negotiation.approve')}
                </button>
              )}
              {negotiation.canAccept && !awaitingApproval && (
                <button className="ns-button ns-button-primary" disabled={busy} onClick={onAccept}>
                  <Check className="ns-icon" /> {t('negotiation.accept', { price: money(negotiation.currentPrice) })}
                </button>
              )}
              {negotiation.canCounter && negotiation.type !== 'consignment_cancel' && (
                <div className="ns-stack-sm">
                  <label className="ns-field">
                    {t('negotiation.counter_label')}
                    <input className="ns-input" type="number" min={1} step={1} value={amount} placeholder={String(negotiation.currentPrice)} onChange={(event) => setAmount(event.target.value)} />
                  </label>
                  <label className="ns-field">
                    {t('negotiation.note_label')}
                    <input className="ns-input" type="text" maxLength={160} value={note} placeholder={t('negotiation.note_placeholder')} onChange={(event) => setNote(event.target.value)} />
                  </label>
                  <button className="ns-button" disabled={busy || !amount} onClick={submitCounter}>
                    <MessageSquareReply className="ns-icon" /> {t('negotiation.counter')}
                  </button>
                </div>
              )}
              {negotiation.mySide === 'seller' && negotiation.status === 'pending_signature' && negotiation.type === 'player_sale' && !!negotiation.contractId && (
                <button className="ns-button ns-button-primary" disabled={busy} onClick={onGenerate}>
                  <FileSignature className="ns-icon" /> {t('negotiation.physical_generate')}
                </button>
              )}
              {!negotiation.canAct && negotiation.status !== 'pending_signature' && (
                <p className="vx-muted">{t('negotiation.waiting_other')}</p>
              )}
              <div className="vx-inline-end">
                {negotiation.canReject && (
                  <button className="ns-button ns-button-danger" disabled={busy} onClick={onReject}><X className="ns-icon" /> {t('negotiation.reject')}</button>
                )}
                {negotiation.canCancel && (
                  <button className="ns-button ns-button-danger" disabled={busy} onClick={onCancel}><X className="ns-icon" /> {t('negotiation.cancel')}</button>
                )}
              </div>
            </div>
          )}
          {negotiation.contractId && (
            <div className="ns-panel">
              <p className="vx-muted">{t('negotiation.sign_hint')}</p>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
