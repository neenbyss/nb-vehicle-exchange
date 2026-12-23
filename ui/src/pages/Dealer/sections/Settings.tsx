import { useEffect, useState } from 'react';
import { t } from '@/services/i18n';
import { call } from '@/stores/session';
import { dealer, updateProfile, updateSettings } from '@/stores/dealer';
import type { CommissionRule, DealerSettings, DealerSnapshot } from '@/types/api';

const CATEGORIES = ['compact', 'sedan', 'suv', 'coupe', 'muscle', 'sports_classic', 'sports', 'super', 'motorcycle', 'offroad', 'van', 'utility', 'industrial', 'service', 'emergency', 'commercial', 'other'];
const COMMISSION_TYPES: CommissionRule['type'][] = ['none', 'fixed', 'sale_percent', 'margin_percent'];

interface SettingsProps {
  snapshot: DealerSnapshot;
  busy: boolean;
  canEditSettings: boolean;
  canEditCommission: boolean;
}

function NumberField({ label, value, onChange, min, max, step }: { label: string; value: number; onChange: (value: number) => void; min?: number; max?: number; step?: number }) {
  return (
    <label className="ns-field">
      {label}
      <input className="ns-input" type="number" min={min} max={max} step={step ?? 1} value={value} onChange={(event) => onChange(Number(event.target.value))} />
    </label>
  );
}

export function Settings({ snapshot, busy, canEditSettings, canEditCommission }: SettingsProps) {
  const [settings, setSettings] = useState<DealerSettings | null>(null);
  const [profile, setProfile] = useState({ name: '', description: '', logo: '', accent: '' });
  const [attention, setAttention] = useState<{ x: number; y: number; z: number; heading: number }>({ x: 0, y: 0, z: 0, heading: 0 });
  const [coordsText, setCoordsText] = useState('');
  const [reason, setReason] = useState('');

  useEffect(() => {
    const source = snapshot.dealer.settings;
    if (source) setSettings(JSON.parse(JSON.stringify(source)) as DealerSettings);
    setProfile({ name: snapshot.dealer.name, description: snapshot.dealer.description || '', logo: snapshot.dealer.logo || '', accent: snapshot.dealer.accent || '' });
    if (snapshot.dealer.attention) setAttention({ ...snapshot.dealer.attention, heading: snapshot.dealer.attention.heading || 0 });
  }, [snapshot.dealer.id]);

  if (!settings) return null;
  const patch = (update: Partial<DealerSettings>) => setSettings({ ...settings, ...update });
  const patchAutoSale = (update: Partial<DealerSettings['autoSale']>) => setSettings({ ...settings, autoSale: { ...settings.autoSale, ...update } });
  const patchAutoBuy = (update: Partial<DealerSettings['autoBuy']>) => setSettings({ ...settings, autoBuy: { ...settings.autoBuy, ...update } });
  const patchDisplay = (update: Partial<DealerSettings['display']>) => setSettings({ ...settings, display: { ...settings.display, ...update } });
  const patchSchedule = (update: Partial<DealerSettings['schedule']>) => setSettings({ ...settings, schedule: { ...settings.schedule, ...update } });
  const patchCommission = (update: Partial<CommissionRule>) => setSettings({ ...settings, commission: { ...settings.commission, ...update } });
  const patchPurchase = (update: Partial<NonNullable<CommissionRule['purchase']>>) => setSettings({ ...settings, commission: { ...settings.commission, purchase: { ...(settings.commission.purchase || { type: 'none', value: 0 }), ...update } } });

  const toggleCategory = (category: string) => {
    const list = settings.categories.includes(category) ? settings.categories.filter((item) => item !== category) : [...settings.categories, category];
    patch({ categories: list });
  };

  const toggleAutoCategory = (category: string) => {
    const list = settings.autoSale.categories.includes(category) ? settings.autoSale.categories.filter((item) => item !== category) : [...settings.autoSale.categories, category];
    patchAutoSale({ categories: list });
  };

  const useMyPosition = async () => {
    try {
      const position = await call<{ x: number; y: number; z: number; heading: number }>('myPosition');
      setAttention({ x: position.x, y: position.y, z: position.z, heading: position.heading });
      setCoordsText(`${position.x.toFixed(2)}, ${position.y.toFixed(2)}, ${position.z.toFixed(2)}`);
    } catch {
      /* the field stays editable by hand */
    }
  };

  const parseCoords = (): { x: number; y: number; z: number; heading: number } | null => {
    const parts = coordsText.split(',').map((part) => Number(part.trim()));
    if (parts.length < 3 || parts.slice(0, 3).some((value) => !Number.isFinite(value))) return null;
    return { x: parts[0], y: parts[1], z: parts[2], heading: parts[3] ?? attention.heading };
  };

  const save = async () => {
    const parsed = coordsText.trim() ? parseCoords() : attention;
    if (!parsed) return;
    const okProfile = await updateProfile({ name: profile.name, description: profile.description, logo: profile.logo, accent: profile.accent, attention: parsed });
    if (okProfile) await updateSettings(settings, reason || undefined);
  };

  return (
    <div className="vx-page">
      {!canEditSettings && <div className="ns-notice" data-state="info">{t('dealer.settings_readonly')}</div>}

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('dealer.settings_general')}</h3></div>
        <div className="vx-form-grid">
          <label className="ns-field">
            {t('dealer.field_name')}
            <input className="ns-input" type="text" maxLength={80} disabled={!canEditSettings} value={profile.name} onChange={(event) => setProfile({ ...profile, name: event.target.value })} />
          </label>
          <label className="ns-field">
            {t('dealer.field_accent')}
            <input className="ns-input" type="text" maxLength={16} placeholder={t('placeholder.color')} disabled={!canEditSettings} value={profile.accent} onChange={(event) => setProfile({ ...profile, accent: event.target.value })} />
          </label>
          <label className="ns-field vx-col-span">
            {t('dealer.field_description')}
            <textarea className="ns-input" maxLength={600} disabled={!canEditSettings} value={profile.description} onChange={(event) => setProfile({ ...profile, description: event.target.value })} />
          </label>
          <label className="ns-field">
            {t('dealer.field_logo')}
            <input className="ns-input" type="text" maxLength={255} disabled={!canEditSettings} value={profile.logo} onChange={(event) => setProfile({ ...profile, logo: event.target.value })} />
          </label>
          <label className="ns-field">
            {t('dealer.field_attention')}
            <input className="ns-input" type="text" disabled={!canEditSettings} placeholder={t('placeholder.coords')} value={coordsText} onChange={(event) => setCoordsText(event.target.value)} />
          </label>
          <button className="ns-button" disabled={!canEditSettings} onClick={() => void useMyPosition()}>{t('dealer.use_my_position')}</button>
        </div>
        <p className="ns-meta">{t('dealer.current_attention', { coords: `${attention.x.toFixed(1)}, ${attention.y.toFixed(1)}, ${attention.z.toFixed(1)}` })}</p>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('dealer.settings_rules')}</h3></div>
        <div className="vx-check-grid">
          {([
            ['buyEnabled', 'dealer.rule_buy'], ['sellEnabled', 'dealer.rule_sell'], ['consignmentEnabled', 'dealer.rule_consignment'],
            ['autoSaleEnabled', 'dealer.rule_auto_sale'], ['autoBuyEnabled', 'dealer.rule_auto_buy'], ['requireManagerApproval', 'dealer.rule_manager_approval'],
            ['requireSocietyFunds', 'dealer.rule_society_funds'], ['allowDamagedVehicles', 'dealer.rule_damaged'], ['allowPendingDocuments', 'dealer.rule_pending_docs'],
          ] as [keyof DealerSettings, string][]).map(([key, labelKey]) => (
            <label key={key} className="vx-check" data-on={settings[key] === true}>
              <input type="checkbox" disabled={!canEditSettings} checked={settings[key] === true} onChange={(event) => patch({ [key]: event.target.checked } as Partial<DealerSettings>)} />
              <span>{t(labelKey)}</span>
            </label>
          ))}
        </div>
        <span className="ns-meta">{t('dealer.categories_hint')}</span>
        <div className="vx-chips">
          {CATEGORIES.map((category) => (
            <button key={category} type="button" className="vx-chip" disabled={!canEditSettings} aria-pressed={settings.categories.includes(category)} onClick={() => toggleCategory(category)}>{t(`category.${category}`)}</button>
          ))}
        </div>
        <div className="vx-form-grid">
          <NumberField label={t('dealer.setting_min_purchase')} value={settings.minPurchasePrice} min={0} onChange={(value) => patch({ minPurchasePrice: value })} />
          <NumberField label={t('dealer.setting_max_purchase')} value={settings.maxPurchasePrice} min={0} onChange={(value) => patch({ maxPurchasePrice: value })} />
          <NumberField label={t('dealer.setting_min_sale')} value={settings.minSalePrice} min={0} onChange={(value) => patch({ minSalePrice: value })} />
          <NumberField label={t('dealer.setting_max_sale')} value={settings.maxSalePrice} min={0} onChange={(value) => patch({ maxSalePrice: value })} />
          <NumberField label={t('dealer.setting_max_inventory')} value={settings.maxInventory} min={1} max={500} onChange={(value) => patch({ maxInventory: value })} />
          <NumberField label={t('dealer.setting_max_employee_purchase')} value={settings.maxEmployeePurchase} min={0} onChange={(value) => patch({ maxEmployeePurchase: value })} />
          <NumberField label={t('dealer.setting_approval_threshold')} value={settings.approvalThreshold} min={0} onChange={(value) => patch({ approvalThreshold: value })} />
          <NumberField label={t('dealer.setting_max_employee_discount')} value={settings.maxEmployeeDiscountPercent} min={0} max={100} onChange={(value) => patch({ maxEmployeeDiscountPercent: value })} />
          <NumberField label={t('dealer.setting_discount_max')} value={settings.discountMaxPercent} min={0} max={100} onChange={(value) => patch({ discountMaxPercent: value })} />
          <NumberField label={t('dealer.setting_min_condition')} value={settings.minCondition} min={0} max={100} onChange={(value) => patch({ minCondition: value })} />
        </div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('dealer.settings_commission')}</h3><span className="ns-meta">{t('dealer.settings_commission_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">
            {t('dealer.commission_type')}
            <select className="ns-input" disabled={!canEditCommission} value={settings.commission.type} onChange={(event) => patchCommission({ type: event.target.value as CommissionRule['type'] })}>
              {COMMISSION_TYPES.map((type) => <option key={type} value={type}>{t(`commission.type.${type}`)}</option>)}
            </select>
          </label>
          <NumberField label={t('dealer.commission_value')} value={settings.commission.value} min={0} step={settings.commission.type === 'fixed' ? 1 : 0.5} onChange={(value) => patchCommission({ value })} />
          <label className="vx-check" data-on={settings.commission.pending === true}>
            <input type="checkbox" disabled={!canEditCommission} checked={settings.commission.pending === true} onChange={(event) => patchCommission({ pending: event.target.checked })} />
            <span>{t('dealer.commission_pending')}</span>
          </label>
          <label className="ns-field">
            {t('dealer.commission_purchase_type')}
            <select className="ns-input" disabled={!canEditCommission} value={settings.commission.purchase?.type || 'none'} onChange={(event) => patchPurchase({ type: event.target.value })}>
              {['none', 'fixed', 'sale_percent'].map((type) => <option key={type} value={type}>{t(`commission.type.${type}`)}</option>)}
            </select>
          </label>
          <NumberField label={t('dealer.commission_purchase_value')} value={settings.commission.purchase?.value || 0} min={0} onChange={(value) => patchPurchase({ value })} />
          <label className="ns-field">
            {t('dealer.commission_negative')}
            <select className="ns-input" disabled={!canEditCommission} value={settings.commission.negativeMargin?.type || 'none'} onChange={(event) => patchCommission({ negativeMargin: { type: event.target.value as 'none' | 'fixed' | 'percent_of_price', value: settings.commission.negativeMargin?.value || 0 } })}>
              <option value="none">{t('commission.negative.none')}</option>
              <option value="fixed">{t('commission.negative.fixed')}</option>
              <option value="percent_of_price">{t('commission.negative.percent_of_price')}</option>
            </select>
          </label>
          <NumberField label={t('dealer.commission_negative_value')} value={settings.commission.negativeMargin?.value || 0} min={0} onChange={(value) => patchCommission({ negativeMargin: { type: settings.commission.negativeMargin?.type || 'none', value } })} />
        </div>
      </div>

      <div className="vx-split vx-split-even">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.settings_auto_sale')}</h3></div>
          <div className="vx-form-grid">
            <NumberField label={t('dealer.auto_from_hour')} value={settings.autoSale.fromHour} min={0} max={24} onChange={(value) => patchAutoSale({ fromHour: value })} />
            <NumberField label={t('dealer.auto_to_hour')} value={settings.autoSale.toHour} min={0} max={24} onChange={(value) => patchAutoSale({ toHour: value })} />
            <NumberField label={t('dealer.auto_max_owned')} value={settings.autoSale.maxOwned} min={0} onChange={(value) => patchAutoSale({ maxOwned: value })} />
            <NumberField label={t('dealer.auto_discount')} value={settings.autoSale.discountPercent} min={0} max={100} onChange={(value) => patchAutoSale({ discountPercent: value })} />
            <label className="ns-field">
              {t('sell.payment_label')}
              <select className="ns-input" value={settings.autoSale.paymentMethods[0] || 'bank'} onChange={(event) => patchAutoSale({ paymentMethods: [event.target.value] })}>
                {['bank', 'cash'].map((option) => <option key={option} value={option}>{t(`payment.${option}`)}</option>)}
              </select>
            </label>
          </div>
          <span className="ns-meta">{t('dealer.auto_categories_hint')}</span>
          <div className="vx-chips">
            {CATEGORIES.slice(0, 12).map((category) => (
              <button key={category} type="button" className="vx-chip" disabled={!canEditSettings} aria-pressed={settings.autoSale.categories.includes(category)} onClick={() => toggleAutoCategory(category)}>{t(`category.${category}`)}</button>
            ))}
          </div>
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.settings_auto_buy')}</h3></div>
          <div className="vx-form-grid">
            <NumberField label={t('dealer.auto_buy_max_price')} value={settings.autoBuy.maxPrice} min={0} onChange={(value) => patchAutoBuy({ maxPrice: value })} />
            <NumberField label={t('dealer.auto_buy_factor')} value={settings.autoBuy.valuationFactor} min={0} max={100} onChange={(value) => patchAutoBuy({ valuationFactor: value })} />
            <NumberField label={t('dealer.auto_buy_max_day')} value={settings.autoBuy.maxPerDay} min={0} onChange={(value) => patchAutoBuy({ maxPerDay: value })} />
            <NumberField label={t('dealer.setting_valuation_factor')} value={settings.valuation.factor} min={0} max={200} onChange={(value) => patch({ valuation: { ...settings.valuation, factor: value } })} />
            <NumberField label={t('dealer.setting_mod_cap')} value={settings.valuation.modCapPercent} min={0} max={100} onChange={(value) => patch({ valuation: { ...settings.valuation, modCapPercent: value } })} />
          </div>
        </div>
      </div>

      <div className="vx-split vx-split-even">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.settings_schedule')}</h3></div>
          <label className="vx-check" data-on={settings.schedule.enabled === true}>
            <input type="checkbox" disabled={!canEditSettings} checked={settings.schedule.enabled === true} onChange={(event) => patchSchedule({ enabled: event.target.checked })} />
            <span>{t('dealer.schedule_enabled')}</span>
          </label>
          <div className="vx-form-grid">
            <NumberField label={t('dealer.auto_from_hour')} value={settings.schedule.openHour ?? 9} min={0} max={23} onChange={(value) => patchSchedule({ openHour: value })} />
            <NumberField label={t('dealer.auto_to_hour')} value={settings.schedule.closeHour ?? 20} min={0} max={24} onChange={(value) => patchSchedule({ closeHour: value })} />
          </div>
        </div>
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('dealer.settings_display')}</h3></div>
          <div className="vx-check-grid">
            {([
              ['showModel', 'dealer.display_model'], ['showPrice', 'dealer.display_price'], ['showMileage', 'dealer.display_mileage'],
              ['showCondition', 'dealer.display_condition'], ['showAvailability', 'dealer.display_availability'], ['showRequest', 'dealer.display_request'],
            ] as [keyof DealerSettings['display'], string][]).map(([key, labelKey]) => (
              <label key={key} className="vx-check" data-on={settings.display[key] !== false}>
                <input type="checkbox" disabled={!canEditSettings} checked={settings.display[key] !== false} onChange={(event) => patchDisplay({ [key]: event.target.checked } as Partial<DealerSettings['display']>)} />
                <span>{t(labelKey)}</span>
              </label>
            ))}
          </div>
        </div>
      </div>

      {canEditSettings && (
        <div className="ns-panel vx-inline vx-split-between">
          <input className="ns-input vx-input-md" type="text" maxLength={240} placeholder={t('dealer.change_reason_placeholder')} value={reason} onChange={(event) => setReason(event.target.value)} aria-label={t('dealer.change_reason_placeholder')} />
          <button className="ns-button ns-button-primary" disabled={busy} onClick={() => void save()}>{t('dealer.save_settings')}</button>
        </div>
      )}
    </div>
  );
}
