import { useCallback } from 'react';
import { Check, Clock, FileSignature, X } from 'lucide-react';
import { t } from '@/services/i18n';
import { money, dateTime } from '@/lib/format';
import { contractSign, setContract, signContract } from '@/stores/contractSign';
import { closeTop } from '@/stores/session';
import type { PageProps } from '@/types/page';

interface ContractSignProps extends PageProps {}

interface PartyProps {
  roleKey: string;
  name: string;
  signedAt?: number;
}

/** One side of the contract with its confirmation state. */
function Party({ roleKey, name, signedAt }: PartyProps) {
  const done = signedAt !== undefined;
  return (
    <div className="vx-sign-party" data-done={done}>
      <span className="vx-sign-party-role">{t(roleKey)}</span>
      <strong className="vx-sign-party-name">{name}</strong>
      <span className="vx-sign-badge" data-done={done}>
        {done ? <Check className="ns-icon" /> : <Clock className="ns-icon" />}
        {done ? t('contract.sign_status_signed') : t('contract.sign_status_pending')}
      </span>
      {done && signedAt ? <small className="vx-sign-party-date">{dateTime(signedAt)}</small> : null}
    </div>
  );
}

/** Standalone sheet opened when the buyer uses the physical contract item. */
export function ContractSignPage(_props: ContractSignProps) {
  const contract = contractSign.use((s) => s.contract);
  const busy = contractSign.use((s) => s.busy);
  const signed = contractSign.use((s) => s.signed);
  const completed = contractSign.use((s) => s.completed);

  const handleClose = useCallback(() => {
    setContract(null);
    closeTop();
  }, []);

  const handleSign = useCallback(() => {
    if (!busy && contract) signContract();
  }, [busy, contract]);

  if (!contract) {
    return (
      <div className="vx-sign-backdrop">
        <div className="vx-sign-sheet vx-sign-loading">{t('ui.loading')}</div>
      </div>
    );
  }

  const sellerSig = contract.signatures?.seller;
  const buyerSig = contract.signatures?.buyer;
  const mine = contract.myRole === 'buyer' ? buyerSig : contract.myRole === 'seller' ? sellerSig : undefined;
  const alreadySigned = signed || mine !== undefined;

  let notice: { tone: 'ok' | 'wait'; text: string } | null = null;
  if (completed) notice = { tone: 'ok', text: t('contract.sign_completed') };
  else if (alreadySigned) notice = { tone: 'wait', text: t('contract.sign_wait_other') };

  return (
    <div className="vx-sign-backdrop" role="dialog" aria-modal="true" aria-label={t('contract.sign_title')}>
      <div className="vx-sign-sheet">
        <header className="vx-sign-head">
          <span className="vx-sign-icon"><FileSignature className="ns-icon" /></span>
          <div className="vx-sign-title">
            <h2>{t('contract.sign_title')}</h2>
            <span>{t('contract.sign_physical_hint')}</span>
          </div>
          <button className="vx-sign-close" onClick={handleClose} aria-label={t('ui.close')}>
            <X className="ns-icon" />
          </button>
        </header>

        <section className="vx-sign-vehicle">
          <div>
            <span className="vx-sign-label">{t('contract.party.vehicle')}</span>
            <strong className="vx-sign-model">{contract.modelLabel || contract.model || '—'}</strong>
            {contract.plate && <span className="vx-sign-plate">{contract.plate}</span>}
          </div>
          <div className="vx-sign-price">
            <span className="vx-sign-label">{t('contract.sign_price')}</span>
            <strong>{money(contract.price || 0)}</strong>
          </div>
        </section>

        <section className="vx-sign-parties">
          <Party roleKey="contract.sign_seller" name={contract.sellerName || contract.sellerIdentifier || '—'} signedAt={sellerSig?.signedAt} />
          <Party roleKey="contract.sign_buyer" name={contract.buyerName || contract.buyerIdentifier || '—'} signedAt={buyerSig?.signedAt} />
        </section>

        <dl className="vx-sign-facts">
          <div><dt>{t('contract.number')}</dt><dd>{contract.number || '—'}</dd></div>
          <div><dt>{t('contract.sign_payment')}</dt><dd>{t(`payment.${contract.paymentMethod}`)}</dd></div>
          <div><dt>{t('contract.sign_created')}</dt><dd>{contract.createdAt ? dateTime(contract.createdAt) : '—'}</dd></div>
        </dl>

        {notice && (
          <p className="vx-sign-notice" data-tone={notice.tone}>
            {notice.tone === 'ok' ? <Check className="ns-icon" /> : <Clock className="ns-icon" />}
            {notice.text}
          </p>
        )}

        <footer className="vx-sign-actions">
          {!alreadySigned && (
            <button className="ns-button ns-button-primary vx-sign-main" disabled={busy} onClick={handleSign}>
              <FileSignature className="ns-icon" /> {busy ? t('ui.loading') : t('contract.sign_action')}
            </button>
          )}
          <button className="ns-button vx-sign-secondary" onClick={handleClose}>{t('ui.close')}</button>
        </footer>
      </div>
    </div>
  );
}
