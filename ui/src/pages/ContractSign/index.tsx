import { useCallback, useEffect } from 'react';
import { t } from '@/services/i18n';
import { money, dateTime } from '@/lib/format';
import { contractSign, openSign, setContract, signContract } from '@/stores/contractSign';
import { closeTop, session } from '@/stores/session';
import type { PageProps } from '@/types/page';

interface ContractSignProps extends PageProps {}

export function ContractSignPage({ config }: ContractSignProps) {
  const contract = contractSign.use((s) => s.contract);
  const busy = contractSign.use((s) => s.busy);
  const signed = contractSign.use((s) => s.signed);
  const open = session.use((s) => s.open);

  useEffect(() => {
    if (!open) return;
    // The client opens this view when a physical contract item is used.
    // The store should already have the contract loaded.
  }, [open]);

  const handleSign = useCallback(() => {
    if (!busy && contract) signContract();
  }, [busy, contract]);

  const handleBack = useCallback(() => {
    setContract(null);
    closeTop();
  }, []);

  if (!contract) return null;

  const sellerSigned = contract.signatures?.seller != null;
  const buyerSigned = contract.signatures?.buyer != null;
  const mySign = contract.myRole === 'buyer' ? buyerSigned : false;

  return (
    <div className="vx-page">
      <div className="vx-inline">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={handleBack}>
          ← {t('ui.back')}
        </button>
      </div>

      <div className="vx-split">
        <div className="ns-stack">
          <div className="ns-panel">
            <div className="ns-panel-head">
              <h3>{t('contract.sign_title')}</h3>
              <span className="ns-meta">{contract.number}</span>
            </div>

            <div className="vx-inline" style={{ gap: 16 }}>
              <div className="vx-thumb">
                <div style={{ width: 48, height: 48, background: '#2a3040', borderRadius: 8, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <span style={{ fontSize: 20 }}>🚗</span>
                </div>
              </div>
              <div className="vx-row-copy">
                <strong className="vx-row-title">{contract.modelLabel || contract.model}</strong>
                <span>
                  {contract.plate && <span className="vx-plate">{contract.plate}</span>}
                  {contract.plate && contract.modelLabel ? ' · ' : ''}
                  {contract.modelLabel}
                </span>
                <span>{t('contract.sign_price')} {money(contract.price || 0)}</span>
              </div>
            </div>

            <dl className="vx-facts">
              <div className="vx-fact">
                <dt>{t('contract.sign_type')}</dt>
                <dd>{t(`negotiation.type.${contract.type}`)}</dd>
              </div>
              <div className="vx-fact">
                <dt>{t('contract.sign_payment')}</dt>
                <dd>{t(`contract.payment_method.${contract.paymentMethod}`)}</dd>
              </div>
              <div className="vx-fact">
                <dt>{t('contract.sign_seller')}</dt>
                <dd>{contract.sellerName || contract.sellerIdentifier || '—'}</dd>
              </div>
              <div className="vx-fact">
                <dt>{t('contract.sign_buyer')}</dt>
                <dd>{contract.buyerName || contract.buyerIdentifier || '—'}</dd>
              </div>
              <div className="vx-fact">
                <dt>{t('contract.sign_created')}</dt>
                <dd>{contract.createdAt ? dateTime(contract.createdAt) : '—'}</dd>
              </div>
              {sellerSigned && contract.signatures.seller.signedAt && (
                <div className="vx-fact">
                  <dt>{t('contract.sign_seller_signed')}</dt>
                  <dd>{dateTime(contract.signatures.seller.signedAt)}</dd>
                </div>
              )}
              {buyerSigned && contract.signatures.buyer.signedAt && (
                <div className="vx-fact">
                  <dt>{t('contract.sign_buyer_signed')}</dt>
                  <dd>{dateTime(contract.signatures.buyer.signedAt)}</dd>
                </div>
              )}
            </dl>
          </div>

          {sellerSigned && !buyerSigned && !mySign && (
            <div className="ns-panel">
              <p className="vx-muted">{t('contract.sign_wait_buyer')}</p>
            </div>
          )}
          {signed && (
            <div className="ns-panel" style={{ borderLeft: '3px solid #3fe96f' }}>
              <p style={{ color: '#3fe96f' }}>{t('contract.sign_success')}</p>
            </div>
          )}
        </div>

        <div className="ns-stack">
          {sellerSigned && buyerSigned && !signed && (
            <div className="ns-panel" style={{ borderLeft: '3px solid #3fe96f' }}>
              <p style={{ color: '#3fe96f' }}>{t('contract.sign_completed')}</p>
            </div>
          )}
          {buyerSigned && !sellerSigned && (
            <div className="ns-panel" style={{ borderLeft: '3px solid #3fe96f' }}>
              <p style={{ color: '#3fe96f' }}>{t('contract.sign_already_signed')}</p>
            </div>
          )}
          {!signed && !mySign && (
            <button className="ns-button ns-button-primary" disabled={busy} onClick={handleSign}>
              {busy ? '...' : t('contract.sign_action')}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}