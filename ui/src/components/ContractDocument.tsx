import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import type { Contract, ContractSignature } from '@/types/api';

const ROLE_KEYS: Record<string, string> = {
  seller: 'contract.role.seller',
  buyer: 'contract.role.buyer',
  dealer: 'contract.role.dealer',
  owner: 'contract.role.owner',
};

interface ContractDocumentProps {
  contract: Contract;
  showCommission?: boolean;
  /** Character and record identifiers, for administration only. */
  showInternal?: boolean;
}

/** Document presentation of a contract: parties, vehicle, price, conditions and confirmations. */
export function ContractDocument({ contract, showCommission, showInternal }: ContractDocumentProps) {
  const content = contract.content || {};
  const vehicle = content.vehicle || {};
  const dealer = content.dealer || (contract.dealerName ? { id: contract.dealerId || 0, name: contract.dealerName } : undefined);
  const seller = content.seller;
  const buyer = content.buyer;
  const signatures = contract.signatures || {};
  const roles = contract.requiredSignatures && contract.requiredSignatures.length > 0
    ? contract.requiredSignatures
    : Object.keys(signatures);
  const conditions = content.conditions || contract.conditions || {};
  const commission = contract.commission;
  const distribution = contract.distribution || content.distribution;
  const terms: string[] = [];
  if (typeof conditions.withdrawalConditions === 'string' && conditions.withdrawalConditions) terms.push(conditions.withdrawalConditions);
  if (typeof conditions.reason === 'string' && conditions.reason) terms.push(`${t('contract.field.reason')}: ${conditions.reason}`);
  if (typeof conditions.commissionPercent === 'number') terms.push(`${t('contract.field.consignment_commission')}: ${conditions.commissionPercent}%`);
  if (typeof conditions.durationDays === 'number') terms.push(`${t('contract.field.duration')}: ${conditions.durationDays} ${t('ui.days')}`);
  if (conditions.allowDiscount === true) terms.push(`${t('contract.field.allow_discount')}: ${conditions.discountMaxPercent || 0}%`);
  if (typeof conditions.notes === 'string' && conditions.notes) terms.push(`${t('contract.field.notes')}: ${conditions.notes}`);
  if (contract.channel === 'auto') terms.push(t('contract.field.channel_auto'));
  if (contract.channel === 'negotiated') terms.push(t('contract.field.channel_negotiated'));

  return (
    <article className="vx-document" aria-label={t('contract.document')}>
      <header className="vx-doc-head">
        <div>
          <h2>{t(`contract.type.${contract.type}`)}</h2>
          <p>{t('contract.document_subtitle')}</p>
        </div>
        <div className="vx-doc-number">
          <span>{t('contract.number')}</span>
          <strong>{contract.number || content.number}</strong>
          <span>{dateTime(contract.completedAt || contract.createdAt)}</span>
        </div>
      </header>

      <div className="vx-doc-grid">
        <div className="vx-doc-block">
          <h4>{t('contract.party.seller')}</h4>
          <p>
            {seller?.name || contract.sellerName || dealer?.name || '—'}
            {showInternal && seller?.identifier && <small>{seller.identifier}</small>}
          </p>
        </div>
        <div className="vx-doc-block">
          <h4>{t('contract.party.buyer')}</h4>
          <p>
            {buyer?.name || contract.buyerName || dealer?.name || '—'}
            {showInternal && buyer?.identifier && <small>{buyer.identifier}</small>}
          </p>
        </div>
        {dealer && (
          <div className="vx-doc-block">
            <h4>{t('contract.party.dealer')}</h4>
            <p>
              {dealer.name}
              {showInternal && dealer.society && <small>{dealer.society}</small>}
            </p>
          </div>
        )}
        {contract.employeeName && (
          <div className="vx-doc-block">
            <h4>{t('contract.party.employee')}</h4>
            <p>
              {contract.employeeName}
              {showInternal && <small>{contract.employeeIdentifier}</small>}
            </p>
          </div>
        )}
        <div className="vx-doc-block">
          <h4>{t('contract.party.vehicle')}</h4>
          <p>
            {vehicle.modelLabel || contract.modelLabel || contract.model}
            <small>
              {t('contract.field.plate')}: {vehicle.plate || contract.plate}
              {showInternal && (vehicle.id || contract.vehicleId) ? ` · ${t('contract.field.vehicle_id')}: ${vehicle.id || contract.vehicleId}` : ''}
            </small>
          </p>
        </div>
        <div className="vx-doc-block">
          <h4>{t('contract.party.vehicle_state')}</h4>
          <p>
            {[vehicle.color, vehicle.mileage !== undefined && vehicle.mileage !== null ? `${vehicle.mileage} km` : null].filter(Boolean).join(' · ') || '—'}
            {vehicle.engineHealth !== undefined && vehicle.engineHealth !== null && (
              <small>{t('vehicle.engine')} {Math.round(vehicle.engineHealth)}% · {t('vehicle.body')} {Math.round(vehicle.bodyHealth ?? 0)}%</small>
            )}
          </p>
        </div>
      </div>

      <table className="vx-doc-table">
        <tbody>
          <tr>
            <td>{t('contract.field.agreed_price')}</td>
            <td>{money(contract.price)}</td>
          </tr>
          <tr>
            <td>{t('contract.field.payment_method')}</td>
            <td>{t(`payment.${contract.paymentMethod}`)}</td>
          </tr>
          {showCommission && commission && commission.amount !== undefined && (
            <tr>
              <td>{t('contract.field.commission')}</td>
              <td>
                {money(commission.amount)}
                {commission.ruleType ? ` · ${t(`commission.type.${commission.ruleType}`)}${commission.ruleType === 'fixed' ? '' : ` ${commission.rate}%`}` : ''}
                {commission.pending ? ` · ${t('commission.status.pending')}` : ''}
              </td>
            </tr>
          )}
          {showCommission && distribution && (
            <>
              <tr>
                <td>{t('contract.field.dealer_share')}</td>
                <td>{money(distribution.dealer)}</td>
              </tr>
              <tr>
                <td>{t('contract.field.owner_payout')}</td>
                <td>{money(distribution.owner)}</td>
              </tr>
            </>
          )}
          <tr className="vx-doc-total">
            <td>{t('contract.field.total')}</td>
            <td>{money(contract.price)}</td>
          </tr>
        </tbody>
      </table>

      {terms.length > 0 && (
        <div className="vx-doc-terms">
          <strong>{t('contract.conditions')}</strong>
          {terms.map((line, index) => (
            <span key={index}>{line}</span>
          ))}
        </div>
      )}

      <div className="vx-doc-signatures">
        {roles.map((role) => {
          const signature: ContractSignature | undefined = signatures[role];
          return (
            <div className="vx-doc-sign" key={role} data-signed={signature ? 'true' : 'false'}>
              <span>{t(ROLE_KEYS[role] || `contract.role.${role}`)}</span>
              <strong>{signature ? signature.name : t('contract.pending_signature')}</strong>
              <small>{signature ? dateTime(signature.signedAt) : t('contract.awaiting_confirmation')}</small>
            </div>
          );
        })}
      </div>
    </article>
  );
}

export function contractStatusLabel(contract: Contract): string {
  return t(`status.contract.${contract.status}`);
}
