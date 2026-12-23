import { useState } from 'react';
import { ArrowLeft, FileSignature, ShieldCheck } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime } from '@/lib/format';
import { ContractDocument } from '@/components/ContractDocument';
import { EmptyState, StatusTag } from '@/components/Primitives';
import { ContractRow } from '@/pages/Player/sections/Home';
import type { Contract } from '@/types/api';

type Tab = 'pending' | 'completed' | 'all';

export function Contracts({ contracts, onOpen }: { contracts: Contract[]; onOpen: (id: number) => void }) {
  const [tab, setTab] = useState<Tab>('pending');
  const pending = contracts.filter((item) => item.status === 'pending_signature');
  const completed = contracts.filter((item) => item.status === 'completed');
  const list = tab === 'pending' ? pending : tab === 'completed' ? completed : contracts;

  return (
    <div className="vx-page">
      <div className="vx-tabs" role="tablist">
        {(['pending', 'completed', 'all'] as Tab[]).map((key) => (
          <button key={key} role="tab" className="vx-tab" aria-selected={tab === key} onClick={() => setTab(key)}>
            {t(`contract.tab.${key}`)} ({key === 'pending' ? pending.length : key === 'completed' ? completed.length : contracts.length})
          </button>
        ))}
      </div>
      {list.length === 0 ? (
        <EmptyState icon={<FileSignature className="ns-icon" />} titleKey={`contract.empty.${tab}`} bodyKey="contract.empty_hint" />
      ) : (
        <div className="ns-stack-sm">
          {list.map((contract) => <ContractRow key={contract.id} contract={contract} onOpen={() => onOpen(contract.id)} />)}
        </div>
      )}
    </div>
  );
}

interface DetailProps {
  contract: Contract;
  busy: boolean;
  canSign: boolean;
  onBack: () => void;
  onSign: () => void;
}

export function ContractDetail({ contract, busy, canSign, onBack, onSign }: DetailProps) {
  const myRole = contract.myRole;
  const alreadySigned = myRole ? contract.signatures?.[myRole] !== undefined : false;
  return (
    <div className="vx-page">
      <div className="ns-toolbar">
        <button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
        <div className="vx-inline">
          <StatusTag domain="contract" status={contract.status} />
          <span className="ns-meta">{t('contract.version', { version: contract.version })}</span>
        </div>
      </div>

      {contract.status === 'pending_signature' && (
        <div className="vx-banner">
          <div>
            <strong>{t('contract.review_title')}</strong>
            <span>{t('contract.review_hint', { expires: dateTime(contract.expiresAt) })}</span>
          </div>
          {canSign && !alreadySigned ? (
            <button className="ns-button ns-button-primary" disabled={busy} onClick={onSign}>
              <ShieldCheck className="ns-icon" /> {t('contract.sign')}
            </button>
          ) : alreadySigned ? (
            <span className="ns-notice" data-state="success">{t('contract.signed_notice')}</span>
          ) : (
            <span className="ns-notice">{t('contract.awaiting_other_party')}</span>
          )}
        </div>
      )}
      {contract.status === 'completed' && (
        <div className="vx-banner">
          <div>
            <strong>{t('contract.completed_title')}</strong>
            <span>{t('contract.completed_hint', { date: dateTime(contract.completedAt) })}</span>
          </div>
          <StatusTag domain="contract" status="completed" />
        </div>
      )}
      {contract.status !== 'pending_signature' && contract.status !== 'completed' && (
        <div className="ns-notice" data-state="error">{t(`contract.closed_hint.${contract.status}`)}</div>
      )}

      <ContractDocument contract={contract} showCommission={false} />
    </div>
  );
}
