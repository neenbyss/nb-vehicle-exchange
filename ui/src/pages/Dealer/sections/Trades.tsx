import { useState } from 'react';
import { Check, FileSignature, Handshake, MessageSquareReply, ShieldAlert, X } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { EmptyState, StatusTag } from '@/components/Primitives';
import { VehicleImage } from '@/components/VehicleImage';
import { createConsignment, dealer, dealerCounter, dealerNegotiationAction, dealerPurchaseOffer, dealerSaleOffer, loadPlayerVehiclesForDealer } from '@/stores/dealer';
import type { DealerSnapshot, InventoryItem, Negotiation, NearbyPlayer, Vehicle } from '@/types/api';

/** Vehicles coming into the dealership: bought outright, taken on consignment or given back. */
export const isAcquisition = (type: string) => type !== 'dealer_sale';

interface TradeProps {
  snapshot: DealerSnapshot;
  busy: boolean;
  onOpenContract: (contractId: number) => void;
  onOpenInventory: (inventoryId: number) => void;
}

function useTradeState() {
  const [selectedId, setSelectedId] = useState<number | null>(null);
  const [amount, setAmount] = useState('');
  const [note, setNote] = useState('');
  return { selectedId, setSelectedId, amount, setAmount, note, setNote };
}

function NegotiationList({ negotiations, selectedId, onSelect }: { negotiations: Negotiation[]; selectedId: number | null; onSelect: (id: number) => void }) {
  if (negotiations.length === 0) return <EmptyState icon={<Handshake className="ns-icon" />} titleKey="dealer.trades_empty" bodyKey="dealer.trades_empty_hint" />;
  return (
    <div className="ns-stack-sm">
      {negotiations.map((item) => (
        <button key={item.id} type="button" className="vx-row vx-row-button" aria-pressed={selectedId === item.id} onClick={() => onSelect(item.id)}>
          <span className="vx-row-copy">
            <strong>{item.vehicle?.modelLabel || item.vehicle?.model} · <span className="vx-plate">{item.vehicle?.plate}</span></strong>
            <span>{t(`negotiation.type.${item.type}`)} · {item.type === 'dealer_sale' ? item.buyerName : item.sellerName} · {item.employeeName || t('ui.system')} · {dateTime(item.updatedAt)}</span>
          </span>
          <span className="vx-inline-end">
            {item.type !== 'consignment_cancel' && <strong style={{ fontVariantNumeric: 'tabular-nums' }}>{money(item.currentPrice)}</strong>}
            <StatusTag domain="negotiation" status={item.effectiveStatus || item.status} />
          </span>
        </button>
      ))}
    </div>
  );
}

interface DetailPanelProps {
  negotiation: Negotiation | undefined;
  busy: boolean;
  amount: string;
  note: string;
  onAmount: (value: string) => void;
  onNote: (value: string) => void;
  onAction: (action: 'accept' | 'reject' | 'cancel' | 'approve') => void;
  onCounter: (amount: number, note?: string) => void;
  onOpenContract: (contractId: number) => void;
}

function NegotiationPanel({ negotiation, busy, amount, note, onAmount, onNote, onAction, onCounter, onOpenContract }: DetailPanelProps) {
  if (!negotiation) return <div className="ns-panel"><p className="vx-muted">{t('dealer.select_negotiation')}</p></div>;
  const open = ['pending', 'negotiating', 'price_agreed'].includes(negotiation.status);
  const approval = negotiation.approval;
  const awaitingApproval = approval?.required === true && approval.approved !== true;
  // Ending a consignment has no price: it is confirmed on its document or rejected.
  const canCounter = open && negotiation.lastActorSide !== 'dealer' && negotiation.type !== 'consignment_cancel';
  return (
    <div className="ns-panel ns-stack-sm">
      <div className="ns-panel-head">
        <h3>{t(`negotiation.type.${negotiation.type}`)}</h3>
        <StatusTag domain="negotiation" status={negotiation.effectiveStatus || negotiation.status} />
      </div>
      <div className="vx-inline">
        <div className="vx-thumb">
          <VehicleImage src={negotiation.vehicle?.photo} alt={negotiation.vehicle?.modelLabel || ''} />
        </div>
        <div className="vx-row-copy">
          <strong>{negotiation.vehicle?.modelLabel || negotiation.vehicle?.model}</strong>
          <span><span className="vx-plate">{negotiation.vehicle?.plate}</span> · {negotiation.sellerName || negotiation.buyerName}</span>
          <span>{t('negotiation.expires')}: {negotiation.expiresAt ? dateTime(negotiation.expiresAt) : '—'}</span>
        </div>
      </div>
      <dl className="vx-facts">
        {negotiation.type !== 'consignment_cancel' && (
          <>
            <div className="vx-fact"><dt>{t('negotiation.initial_price')}</dt><dd>{money(negotiation.initialPrice)}</dd></div>
            <div className="vx-fact"><dt>{t('negotiation.current_price')}</dt><dd className="vx-amount">{money(negotiation.currentPrice)}</dd></div>
          </>
        )}
        <div className="vx-fact"><dt>{t('dealer.trades_last_actor')}</dt><dd>{negotiation.lastActorSide ? t(`negotiation.side.${negotiation.lastActorSide}`) : '—'}</dd></div>
        <div className="vx-fact"><dt>{t('dealer.trades_employee')}</dt><dd>{negotiation.employeeName || t('ui.system')}</dd></div>
      </dl>
      {approval?.required === true && (
        <div className="ns-notice" data-state={approval.approved ? 'success' : 'info'}>
          {approval.approved ? t('negotiation.approval_given', { name: approval.approvedBy || '—' }) : t('negotiation.awaiting_approval')}
        </div>
      )}
      <ol className="vx-offers">
        {negotiation.offers.map((offer) => (
          <li className="vx-offer" key={offer.id} data-action={offer.action}>
            <div>
              <strong>{t(`negotiation.action.${offer.action}`)}</strong>
              <span>{offer.actorName || t('ui.system')} · {t(`negotiation.side.${offer.side}`)} · {dateTime(offer.createdAt)}</span>
            </div>
            {offer.amount ? <span className="vx-offer-amount">{money(offer.amount)}</span> : <span />}
          </li>
        ))}
      </ol>
      {negotiation.contractId && (
        <button className="ns-button ns-button-primary" onClick={() => onOpenContract(negotiation.contractId!)}>
          <FileSignature className="ns-icon" /> {t('negotiation.open_contract')}
        </button>
      )}
      {open && (
        <div className="ns-stack-sm">
          {negotiation.canApprove && (
            <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onAction('approve')}>
              <ShieldAlert className="ns-icon" /> {t('negotiation.approve')}
            </button>
          )}
          {canCounter && (
            <div className="ns-stack-sm">
              <label className="ns-field">
                {t('negotiation.counter_label')}
                <input className="ns-input" type="number" min={1} value={amount} placeholder={String(negotiation.currentPrice)} onChange={(event) => onAmount(event.target.value)} />
              </label>
              <label className="ns-field">
                {t('negotiation.note_label')}
                <input className="ns-input" type="text" maxLength={160} value={note} onChange={(event) => onNote(event.target.value)} />
              </label>
              <button className="ns-button" disabled={busy || !amount} onClick={() => { onCounter(Math.floor(Number(amount)), note || undefined); onAmount(''); onNote(''); }}>
                <MessageSquareReply className="ns-icon" /> {t('negotiation.counter')}
              </button>
            </div>
          )}
          {canCounter && negotiation.currentPrice > 0 && !awaitingApproval && (
            <button className="ns-button ns-button-primary" disabled={busy} onClick={() => onAction('accept')}>
              <Check className="ns-icon" /> {t('negotiation.accept', { price: money(negotiation.currentPrice) })}
            </button>
          )}
          <div className="vx-inline-end">
            <button className="ns-button ns-button-danger" disabled={busy} onClick={() => onAction('reject')}><X className="ns-icon" /> {t('negotiation.reject')}</button>
            <button className="ns-button ns-button-danger" disabled={busy} onClick={() => onAction('cancel')}><X className="ns-icon" /> {t('negotiation.cancel')}</button>
          </div>
        </div>
      )}
    </div>
  );
}

export function Purchases({ snapshot, busy, onOpenContract }: TradeProps) {
  const state = useTradeState();
  const [playerSrc, setPlayerSrc] = useState<number | null>(null);
  const [vehicleId, setVehicleId] = useState<number | null>(null);
  const [price, setPrice] = useState('');
  const [formNote, setFormNote] = useState('');
  const [customer, setCustomer] = useState<{ player: { identifier: string; name: string }; vehicles: Vehicle[] } | null>(null);
  const [loadingVehicles, setLoadingVehicles] = useState(false);
  const [formError, setFormError] = useState('');

  const purchases = snapshot.negotiations.filter((item) => isAcquisition(item.type));
  const selected = purchases.find((item) => item.id === state.selectedId);
  const canBuy = snapshot.permissions.buy_vehicles;
  const canConsign = snapshot.permissions.manage_consignment && snapshot.dealer.settings?.consignmentEnabled === true;
  const [mode, setMode] = useState<'buy' | 'consign'>('buy');
  const consigning = canConsign && (mode === 'consign' || !canBuy);
  const [consignment, setConsignment] = useState({ listedPrice: '', minPrice: '', commissionPercent: '10', durationDays: '30' });
  const consignmentField = (key: keyof typeof consignment, labelKey: string, max?: number) => (
    <label className="ns-field">
      {t(labelKey)}
      <input className="ns-input" type="number" min={key === 'commissionPercent' ? 0 : 1} max={max} value={consignment[key]} onChange={(event) => setConsignment({ ...consignment, [key]: event.target.value })} />
    </label>
  );

  const pickPlayer = async (player: NearbyPlayer) => {
    setPlayerSrc(player.src);
    setCustomer(null);
    setVehicleId(null);
    setFormError('');
    if (!player.identifier) return;
    setLoadingVehicles(true);
    try {
      const result = await loadPlayerVehiclesForDealer(player.identifier);
      if (result) setCustomer({ player: result.player, vehicles: result.vehicles });
      else setFormError('forbidden');
    } catch (error) {
      setFormError((error as Error).message || 'unknown');
    } finally {
      setLoadingVehicles(false);
    }
  };

  const submit = async () => {
    if (!customer || !vehicleId) return;
    const value = Math.floor(Number(price));
    if (!value) return;
    const ok = await dealerPurchaseOffer({ vehicleId, playerIdentifier: customer.player.identifier, price: value, note: formNote || undefined });
    if (ok) {
      setPrice('');
      setFormNote('');
      setVehicleId(null);
    }
  };

  const submitConsignment = async () => {
    if (!vehicleId) return;
    const contractId = await createConsignment({
      vehicleId,
      listedPrice: Math.floor(Number(consignment.listedPrice)),
      minPrice: Math.floor(Number(consignment.minPrice)),
      commissionPercent: Number(consignment.commissionPercent),
      durationDays: Math.floor(Number(consignment.durationDays)),
    });
    if (contractId) onOpenContract(contractId);
  };

  return (
    <div className="vx-page">
      {(canBuy || canConsign) && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t(canConsign ? 'dealer.acquire_new' : 'dealer.purchase_new')}</h3>
            {!consigning && <span className="ns-meta">{t('dealer.purchase_new_hint')}</span>}
          </div>
          {canBuy && canConsign && (
            <div className="vx-chips">
              <button type="button" className="vx-chip" aria-pressed={!consigning} onClick={() => setMode('buy')}>{t('dealer.mode_buy')}</button>
              <button type="button" className="vx-chip" aria-pressed={consigning} onClick={() => setMode('consign')}>{t('dealer.mode_consign')}</button>
            </div>
          )}
          <div className="vx-inline">
            {snapshot.nearby.length === 0 && <span className="vx-muted">{t('dealer.no_nearby_players')}</span>}
            {snapshot.nearby.map((player) => (
              <button key={player.src} type="button" className="vx-chip" aria-pressed={playerSrc === player.src} onClick={() => void pickPlayer(player)}>
                {player.name} · {player.distance}m
              </button>
            ))}
          </div>
          {loadingVehicles && <p className="vx-muted">{t('ui.loading')}</p>}
          {formError && <div className="ns-notice" data-state="error">{t(`errors.${formError}`)}</div>}
          {customer && (
            <>
              {customer.vehicles.length === 0 ? (
                <p className="vx-muted">{t('dealer.customer_no_vehicles')}</p>
              ) : (
                <div className="vx-chips">
                  {customer.vehicles.map((vehicle) => (
                    <button key={vehicle.id} type="button" className="vx-chip" aria-pressed={vehicleId === vehicle.id} disabled={vehicle.canSell === false} onClick={() => setVehicleId(vehicle.id)}>
                      {vehicle.modelLabel || vehicle.model} · {vehicle.plate}{vehicle.canSell === false ? ` · ${t(`errors.${vehicle.sellBlockedReason || 'vehicle_in_deal'}`)}` : vehicle.estimate ? ` · ${t('vehicle.estimate_value', { value: money(vehicle.estimate.value) })}` : ''}
                    </button>
                  ))}
                </div>
              )}
              {consigning ? (
                <div className="vx-form-grid">
                  {consignmentField('listedPrice', 'dealer.sale_price')}
                  {consignmentField('minPrice', 'dealer.consign_min')}
                  {consignmentField('commissionPercent', 'dealer.consign_commission', 100)}
                  {consignmentField('durationDays', 'dealer.consign_days', 365)}
                  <button className="ns-button ns-button-primary" disabled={busy || !vehicleId || !consignment.listedPrice || !consignment.minPrice} onClick={() => void submitConsignment()}>{t('dealer.consign_action')}</button>
                </div>
              ) : (
              <div className="vx-form-grid">
                <label className="ns-field">
                  {t('dealer.purchase_offer_price')}
                  <input className="ns-input" type="number" min={1} value={price} onChange={(event) => setPrice(event.target.value)} placeholder={String(snapshot.dealer.settings?.minPurchasePrice || 0)} />
                </label>
                <label className="ns-field">
                  {t('negotiation.note_label')}
                  <input className="ns-input" type="text" maxLength={160} value={formNote} onChange={(event) => setFormNote(event.target.value)} />
                </label>
                <button className="ns-button ns-button-primary" disabled={busy || !vehicleId || !price} onClick={() => void submit()}>{t('dealer.send_purchase_offer')}</button>
              </div>
              )}
            </>
          )}
        </div>
      )}

      <div className="vx-split">
        <div className="ns-stack-sm">
          <div className="vx-section-title"><h3>{t('dealer.purchases_title')}</h3><span>{t('dealer.purchases_count', { count: purchases.length })}</span></div>
          <NegotiationList negotiations={purchases} selectedId={state.selectedId} onSelect={state.setSelectedId} />
        </div>
        <NegotiationPanel
          negotiation={selected}
          busy={busy}
          amount={state.amount}
          note={state.note}
          onAmount={state.setAmount}
          onNote={state.setNote}
          onAction={(action) => selected && void dealerNegotiationAction(selected.id, action)}
          onCounter={(value, text) => selected && void dealerCounter(selected.id, value, text)}
          onOpenContract={onOpenContract}
        />
      </div>
    </div>
  );
}

export function Sales({ snapshot, busy, onOpenContract }: TradeProps) {
  const state = useTradeState();
  const [inventoryId, setInventoryId] = useState<number | null>(null);
  const [buyerSrc, setBuyerSrc] = useState<number | null>(null);
  const [price, setPrice] = useState('');
  const [method, setMethod] = useState('bank');
  const [formNote, setFormNote] = useState('');
  const [formError, setFormError] = useState('');
  const available = snapshot.inventory.items.filter((item: InventoryItem) => item.status === 'available' || item.status === 'consignment');
  const selectedItem = available.find((item) => item.id === inventoryId);
  const sales = snapshot.negotiations.filter((item) => item.type === 'dealer_sale');
  const selected = sales.find((item) => item.id === state.selectedId);
  const canSell = snapshot.permissions.sell_vehicles;

  const submit = async () => {
    const buyer = snapshot.nearby.find((player) => player.src === buyerSrc);
    const value = Math.floor(Number(price));
    if (!selectedItem || !buyer?.identifier || !value) return;
    setFormError('');
    const ok = await dealerSaleOffer({ inventoryId: selectedItem.id, buyerIdentifier: buyer.identifier, price: value, note: formNote || undefined, paymentMethod: method });
    if (ok) {
      setPrice('');
      setFormNote('');
      setInventoryId(null);
    } else {
      setFormError('needs_approval');
    }
  };

  return (
    <div className="vx-page">
      {canSell && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head">
            <h3>{t('dealer.sale_new')}</h3>
            <span className="ns-meta">{t('dealer.sale_new_hint')}</span>
          </div>
          {available.length === 0 ? (
            <p className="vx-muted">{t('dealer.no_available_inventory')}</p>
          ) : (
            <div className="vx-chips">
              {available.map((item) => (
                <button key={item.id} type="button" className="vx-chip" data-sale-item={item.id} aria-pressed={inventoryId === item.id} onClick={() => { setInventoryId(item.id); setPrice(String(item.listedPrice)); }}>
                  {item.vehicle.modelLabel || item.vehicle.model} · {item.vehicle.plate} · {money(item.listedPrice)}
                </button>
              ))}
            </div>
          )}
          <div className="vx-inline">
            {snapshot.nearby.length === 0 && <span className="vx-muted">{t('dealer.no_nearby_players')}</span>}
            {snapshot.nearby.map((player) => (
              <button key={player.src} type="button" className="vx-chip" aria-pressed={buyerSrc === player.src} onClick={() => setBuyerSrc(player.src)}>
                {player.name} · {player.distance}m
              </button>
            ))}
          </div>
          {formError && <div className="ns-notice" data-state="error">{t(`errors.${formError}`)}</div>}
          <div className="vx-form-grid">
            <label className="ns-field">
              {t('dealer.sale_price')}
              <input className="ns-input" type="number" min={1} value={price} onChange={(event) => setPrice(event.target.value)} />
            </label>
            <label className="ns-field">
              {t('sell.payment_label')}
              <select className="ns-input" value={method} onChange={(event) => setMethod(event.target.value)}>
                {snapshot.config.paymentMethods.map((option) => <option key={option} value={option}>{t(`payment.${option}`)}</option>)}
              </select>
            </label>
            <label className="ns-field">
              {t('negotiation.note_label')}
              <input className="ns-input" type="text" maxLength={160} value={formNote} onChange={(event) => setFormNote(event.target.value)} />
            </label>
            <button className="ns-button ns-button-primary" disabled={busy || !inventoryId || !buyerSrc || !price} onClick={() => void submit()}>{t('dealer.send_sale_offer')}</button>
          </div>
          {selectedItem && <p className="vx-muted">{t('dealer.min_price_hint', { min: money(selectedItem.minPrice) })}</p>}
        </div>
      )}

      <div className="vx-split">
        <div className="ns-stack-sm">
          <div className="vx-section-title"><h3>{t('dealer.sales_title')}</h3><span>{t('dealer.sales_count', { count: sales.length })}</span></div>
          <NegotiationList negotiations={sales} selectedId={state.selectedId} onSelect={state.setSelectedId} />
        </div>
        <NegotiationPanel
          negotiation={selected}
          busy={busy}
          amount={state.amount}
          note={state.note}
          onAmount={state.setAmount}
          onNote={state.setNote}
          onAction={(action) => selected && void dealerNegotiationAction(selected.id, action)}
          onCounter={(value, text) => selected && void dealerCounter(selected.id, value, text)}
          onOpenContract={onOpenContract}
        />
      </div>
    </div>
  );
}

export { loadPlayerVehiclesForDealer };
