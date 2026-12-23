import { useEffect, useMemo, useState } from 'react';
import { CarFront, MapPin, Plus, Save, Trash2, Upload } from 'lucide-react';
import { t } from '@/services/i18n';
import { CATEGORIES } from '@/lib/categories';
import { call, openHelp, session, showKey } from '@/stores/session';
import {
  addSlotManual, createDealer, creator, disableDealer, duplicateDealer, enableDealer, loadCreator, patchCommission, patchEditing,
  patchSettings, publishDealer, removeSlot, resetCreator, saveDraft, selectDealer, setTab, startPlacement, updateSlot,
} from '@/stores/creator';
import { AccentField, LogoField } from '@/components/BrandFields';
import { EmptyState, Loading, StatusTag } from '@/components/Primitives';
import { Shell, type NavItem } from '@/components/Shell';
import type { PageProps } from '@/types/page';
import type { CommissionRule, DealerSettings } from '@/types/api';


const EDITOR_TABS: NavItem[] = [
  { id: 'general', labelKey: 'creator.tab_general', icon: 'Store' },
  { id: 'location', labelKey: 'creator.tab_location', icon: 'MapPin' },
  { id: 'slots', labelKey: 'creator.tab_slots', icon: 'CarFront' },
  { id: 'rules', labelKey: 'creator.tab_rules', icon: 'Settings' },
  { id: 'commission', labelKey: 'creator.tab_commission', icon: 'Percent' },
  { id: 'publish', labelKey: 'creator.tab_publish', icon: 'Upload' },
];

export function CreatorPage({ config }: PageProps) {
  const context = session.use((s) => s.context);
  const data = creator.use((s) => s.data);
  const loading = creator.use((s) => s.loading);
  const error = creator.use((s) => s.error);
  const selectedId = creator.use((s) => s.selectedId);
  const editing = creator.use((s) => s.editing);
  const slots = creator.use((s) => s.slots);
  const dirty = creator.use((s) => s.dirty);
  const placing = creator.use((s) => s.placing);
  const placementError = creator.use((s) => s.placementError);
  const tab = creator.use((s) => s.tab);
  const busy = creator.use((s) => s.busy);
  const [newName, setNewName] = useState('');
  const [newDescription, setNewDescription] = useState('');
  const [coordsText, setCoordsText] = useState('');
  const [attentionText, setAttentionText] = useState('');
  const [model, setModel] = useState('');
  const [leaving, setLeaving] = useState<'list' | 'admin' | null>(null);

  useEffect(() => {
    void loadCreator();
  }, []);

  useEffect(() => {
    if (!dirty) setLeaving(null);
  }, [dirty]);

  useEffect(() => {
    if (context?.dealerId && data) selectDealer(context.dealerId);
  }, [context?.dealerId, data === null]);

  useEffect(() => {
    if (!editing) return;
    setCoordsText(editing.location ? `${editing.location.x}, ${editing.location.y}, ${editing.location.z}, ${editing.location.heading ?? 0}` : '');
    setAttentionText(editing.attention ? `${editing.attention.x}, ${editing.attention.y}, ${editing.attention.z}, ${editing.attention.heading ?? 0}` : '');
  }, [selectedId]);

  const selectedDealer = useMemo(() => data?.dealers.find((entry) => entry.summary.id === selectedId) || null, [data, selectedId]);
  const nav: NavItem[] = selectedId
    ? [{ id: 'list', labelKey: 'creator.tab_list', icon: 'Store' }, ...EDITOR_TABS]
    : [{ id: 'list', labelKey: 'creator.tab_list', icon: 'Store' }];

  const parseCoords = (text: string): { x: number; y: number; z: number; heading: number } | null => {
    const parts = text.split(',').map((part) => Number(part.trim()));
    if (parts.length < 3 || parts.slice(0, 3).some((value) => !Number.isFinite(value))) return null;
    return { x: parts[0], y: parts[1], z: parts[2], heading: parts[3] ?? 0 };
  };

  const useMyPosition = async (target: 'location' | 'attention') => {
    try {
      const position = await call<{ x: number; y: number; z: number; heading: number }>('myPosition');
      const text = `${position.x.toFixed(2)}, ${position.y.toFixed(2)}, ${position.z.toFixed(2)}, ${position.heading.toFixed(1)}`;
      if (target === 'location') setCoordsText(text);
      else setAttentionText(text);
    } catch {
      showKey('errors.invalid_player', 'error');
    }
  };

  const applyCoords = (target: 'location' | 'attention') => {
    const parsed = parseCoords(target === 'location' ? coordsText : attentionText);
    if (!parsed) {
      showKey('errors.invalid_location', 'error');
      return;
    }
    patchEditing(target === 'location' ? { location: parsed } : { attention: parsed });
    showKey('notify.coords_applied');
  };

  const leave = (target: 'list' | 'admin') => {
    setLeaving(null);
    if (target === 'list') {
      selectDealer(null);
      return;
    }
    resetCreator();
    session.set({ view: 'admin' });
  };

  /** Leaving the editor drops unsaved edits, so it asks first. */
  const requestLeave = (target: 'list' | 'admin') => {
    if (dirty) setLeaving(target);
    else leave(target);
  };

  const place = () => {
    const chosen = model.trim().toLowerCase();
    if (!chosen) {
      showKey('errors.invalid_model', 'error');
      return;
    }
    void startPlacement(chosen);
  };

  const renderEditor = () => {
    if (!editing) return null;
    switch (tab) {
      case 'general':
        return (
          <div className="ns-panel ns-stack-sm">
            <section className="vx-form-section ns-stack-sm">
              <div className="ns-panel-head"><h3>{t('creator.group_brand')}</h3></div>
              <div className="vx-form-grid vx-form-grid-top">
                <label className="ns-field">{t('dealer.field_name')}<input className="ns-input" type="text" maxLength={80} value={editing.name} onChange={(event) => patchEditing({ name: event.target.value })} /></label>
                <AccentField value={editing.accent} onChange={(accent) => patchEditing({ accent })} />
                <LogoField value={editing.logo} onChange={(logo) => patchEditing({ logo })} />
              </div>
              <label className="ns-field">{t('dealer.field_description')}<textarea className="ns-input" maxLength={600} value={editing.description} onChange={(event) => patchEditing({ description: event.target.value })} /></label>
            </section>
            <section className="vx-form-section ns-stack-sm">
              <div className="ns-panel-head"><h3>{t('creator.group_ownership')}</h3></div>
              <p className="ns-meta">{t('creator.ownership_hint')}</p>
              <div className="vx-form-grid">
                <label className="ns-field">{t('creator.field_owner_name')}<input className="ns-input" type="text" maxLength={100} value={editing.ownerName} onChange={(event) => patchEditing({ ownerName: event.target.value })} /></label>
                <label className="ns-field">{t('creator.field_owner_id')}<input className="ns-input" type="text" maxLength={64} spellCheck={false} value={editing.ownerIdentifier || ''} onChange={(event) => patchEditing({ ownerIdentifier: event.target.value || null })} /></label>
                <label className="ns-field">{t('creator.field_manager_id')}<input className="ns-input" type="text" maxLength={64} spellCheck={false} value={editing.managerIdentifier || ''} onChange={(event) => patchEditing({ managerIdentifier: event.target.value || null })} /></label>
                <label className="ns-field">{t('creator.field_society')}<input className="ns-input" type="text" maxLength={64} spellCheck={false} value={editing.society} onChange={(event) => patchEditing({ society: event.target.value })} /></label>
                <label className="ns-field">{t('creator.field_society_account')}<input className="ns-input" type="text" maxLength={64} spellCheck={false} value={editing.societyAccount} onChange={(event) => patchEditing({ societyAccount: event.target.value })} /></label>
              </div>
            </section>
          </div>
        );
      case 'location':
        return (
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('creator.tab_location')}</h3><span className="ns-meta">{t('creator.coords_hint')}</span></div>
            <div className="vx-form-grid">
              <label className="ns-field">{t('creator.location')}<input className="ns-input" type="text" value={coordsText} placeholder={t('placeholder.coords')} onChange={(event) => setCoordsText(event.target.value)} /></label>
              <button className="ns-button" onClick={() => void useMyPosition('location')}><MapPin className="ns-icon" /> {t('dealer.use_my_position')}</button>
              <button className="ns-button ns-button-primary" onClick={() => applyCoords('location')}>{t('ui.apply')}</button>
              <label className="ns-field">{t('dealer.field_attention')}<input className="ns-input" type="text" value={attentionText} placeholder={t('placeholder.coords')} onChange={(event) => setAttentionText(event.target.value)} /></label>
              <button className="ns-button" onClick={() => void useMyPosition('attention')}><MapPin className="ns-icon" /> {t('dealer.use_my_position')}</button>
              <button className="ns-button ns-button-primary" onClick={() => applyCoords('attention')}>{t('ui.apply')}</button>
            </div>
            <p className="ns-meta">{t('creator.location_hint')}</p>
          </div>
        );
      case 'slots':
        return (
          <div className="vx-page">
            <div className="ns-panel ns-stack-sm">
              <div className="ns-panel-head">
                <h3>{t('creator.slots_title')}</h3>
                <span className="ns-meta">{t('creator.slots_count', { count: slots.length, max: data?.config.limits.maxSlotsPerDealer || 40 })}</span>
              </div>
              <div className="vx-form-grid">
                <label className="ns-field">
                  {t('creator.slot_model')}
                  <input className="ns-input" type="text" list="vx-models" placeholder={t('placeholder.model')} value={model} onChange={(event) => setModel(event.target.value)} />
                  <datalist id="vx-models">
                    {(data?.models || []).map((entry) => <option key={entry.model} value={entry.model}>{entry.label}</option>)}
                  </datalist>
                </label>
                <button className="ns-button ns-button-primary" disabled={busy || placing} onClick={place}><Plus className="ns-icon" /> {t('creator.place_vehicle')}</button>
                <button className="ns-button" onClick={() => addSlotManual({ x: 0, y: 0, z: 0, heading: 0 })}>{t('creator.add_manual_slot')}</button>
              </div>
              {placementError && <div className="ns-notice" data-state="error">{t(`errors.${placementError}`)}</div>}
              <p className="ns-meta">{t('creator.placement_help')}</p>
              {slots.length === 0 ? (
                <EmptyState icon={<CarFront className="ns-icon" />} titleKey="creator.no_slots" bodyKey="creator.no_slots_hint" />
              ) : (
                <div className="ns-table-pane">
                  <table className="ns-table">
                    <thead>
                      <tr>
                        <th>{t('creator.slot_code')}</th>
                        <th>{t('creator.slot_position')}</th>
                        <th>{t('creator.slot_heading')}</th>
                        <th>{t('creator.slot_state')}</th>
                        <th />
                      </tr>
                    </thead>
                    <tbody>
                      {slots.map((slot, index) => {
                        const saved = slot.id ? selectedDealer?.slots.find((entry) => entry.id === slot.id) : null;
                        return (
                          <tr key={slot.id ?? `new-${index}`}>
                            <td><input className="ns-input" style={{ width: 110 }} type="text" maxLength={24} value={slot.code || ''} onChange={(event) => updateSlot(index, { code: event.target.value })} aria-label={t('creator.slot_code')} /></td>
                            <td>
                              <div className="vx-inline">
                                <input className="ns-input" style={{ width: 84 }} type="number" step="0.1" value={slot.coords.x} onChange={(event) => updateSlot(index, { coords: { ...slot.coords, x: Number(event.target.value) } })} aria-label="x" />
                                <input className="ns-input" style={{ width: 84 }} type="number" step="0.1" value={slot.coords.y} onChange={(event) => updateSlot(index, { coords: { ...slot.coords, y: Number(event.target.value) } })} aria-label="y" />
                                <input className="ns-input" style={{ width: 84 }} type="number" step="0.1" value={slot.coords.z} onChange={(event) => updateSlot(index, { coords: { ...slot.coords, z: Number(event.target.value) } })} aria-label="z" />
                              </div>
                            </td>
                            <td><input className="ns-input" style={{ width: 90 }} type="number" step="1" value={slot.heading ?? 0} onChange={(event) => updateSlot(index, { heading: Number(event.target.value), coords: { ...slot.coords, heading: Number(event.target.value) } })} aria-label={t('creator.slot_heading')} /></td>
                            <td>{saved?.vehicleId ? <StatusTag domain="slot" status="occupied" /> : <StatusTag domain="slot" status="available" />}</td>
                            <td className="ns-num"><button className="ns-icon-button" onClick={() => removeSlot(index)} aria-label={t('ui.remove')}><Trash2 className="ns-icon" /></button></td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )}
            </div>
          </div>
        );
      case 'rules': {
        const settings = editing.settings;
        const toggleCategory = (category: string) => {
          const list = settings.categories.includes(category) ? settings.categories.filter((item) => item !== category) : [...settings.categories, category];
          patchSettings({ categories: list });
        };
        const num = (label: string, value: number, onChange: (value: number) => void, min = 0, max?: number) => (
          <label className="ns-field">{label}<input className="ns-input" type="number" min={min} max={max} value={value} onChange={(event) => onChange(Number(event.target.value))} /></label>
        );
        const flags: [keyof DealerSettings, string][] = [
          ['buyEnabled', 'dealer.rule_buy'], ['sellEnabled', 'dealer.rule_sell'], ['consignmentEnabled', 'dealer.rule_consignment'],
          ['autoSaleEnabled', 'dealer.rule_auto_sale'], ['autoBuyEnabled', 'dealer.rule_auto_buy'], ['requireManagerApproval', 'dealer.rule_manager_approval'],
          ['requireSocietyFunds', 'dealer.rule_society_funds'], ['allowDamagedVehicles', 'dealer.rule_damaged'], ['allowPendingDocuments', 'dealer.rule_pending_docs'],
        ];
        return (
          <div className="vx-page">
            <div className="ns-panel ns-stack-sm">
              <div className="ns-panel-head"><h3>{t('creator.tab_rules')}</h3></div>
              <div className="vx-check-grid">
                {flags.map(([key, labelKey]) => (
                  <label key={key} className="vx-check" data-on={settings[key] === true}>
                    <input type="checkbox" checked={settings[key] === true} onChange={(event) => patchSettings({ [key]: event.target.checked } as Partial<DealerSettings>)} />
                    <span>{t(labelKey)}</span>
                  </label>
                ))}
              </div>
              <div className="vx-chips">
                {CATEGORIES.map((category) => (
                  <button key={category} type="button" className="vx-chip" aria-pressed={settings.categories.includes(category)} onClick={() => toggleCategory(category)}>{t(`category.${category}`)}</button>
                ))}
              </div>
              <div className="vx-form-grid">
                {num(t('dealer.setting_min_purchase'), settings.minPurchasePrice, (value) => patchSettings({ minPurchasePrice: value }))}
                {num(t('dealer.setting_max_purchase'), settings.maxPurchasePrice, (value) => patchSettings({ maxPurchasePrice: value }))}
                {num(t('dealer.setting_min_sale'), settings.minSalePrice, (value) => patchSettings({ minSalePrice: value }))}
                {num(t('dealer.setting_max_sale'), settings.maxSalePrice, (value) => patchSettings({ maxSalePrice: value }))}
                {num(t('dealer.setting_max_inventory'), settings.maxInventory, (value) => patchSettings({ maxInventory: value }), 1, 500)}
                {num(t('dealer.setting_max_employee_purchase'), settings.maxEmployeePurchase, (value) => patchSettings({ maxEmployeePurchase: value }))}
                {num(t('dealer.setting_approval_threshold'), settings.approvalThreshold, (value) => patchSettings({ approvalThreshold: value }))}
                {num(t('dealer.setting_max_employee_discount'), settings.maxEmployeeDiscountPercent, (value) => patchSettings({ maxEmployeeDiscountPercent: value }), 0, 100)}
                {num(t('dealer.setting_discount_max'), settings.discountMaxPercent, (value) => patchSettings({ discountMaxPercent: value }), 0, 100)}
                {num(t('dealer.auto_buy_max_price'), settings.autoBuy.maxPrice, (value) => patchSettings({ autoBuy: { ...settings.autoBuy, maxPrice: value } }))}
                {num(t('dealer.auto_buy_factor'), settings.autoBuy.valuationFactor, (value) => patchSettings({ autoBuy: { ...settings.autoBuy, valuationFactor: value } }), 0, 100)}
                {num(t('dealer.auto_buy_max_day'), settings.autoBuy.maxPerDay, (value) => patchSettings({ autoBuy: { ...settings.autoBuy, maxPerDay: value } }))}
                {num(t('dealer.auto_discount'), settings.autoSale.discountPercent, (value) => patchSettings({ autoSale: { ...settings.autoSale, discountPercent: value } }), 0, 100)}
              </div>
            </div>
          </div>
        );
      }
      case 'commission': {
        const commission = editing.settings.commission;
        const types: CommissionRule['type'][] = ['none', 'fixed', 'sale_percent', 'margin_percent'];
        return (
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('creator.tab_commission')}</h3><span className="ns-meta">{t('dealer.settings_commission_hint')}</span></div>
            <div className="vx-form-grid">
              <label className="ns-field">
                {t('dealer.commission_type')}
                <select className="ns-input" value={commission.type} onChange={(event) => patchCommission({ type: event.target.value as CommissionRule['type'] })}>
                  {types.map((type) => <option key={type} value={type}>{t(`commission.type.${type}`)}</option>)}
                </select>
              </label>
              <label className="ns-field">{t('dealer.commission_value')}<input className="ns-input" type="number" min={0} value={commission.value} onChange={(event) => patchCommission({ value: Number(event.target.value) })} /></label>
              <label className="vx-check" data-on={commission.pending === true}>
                <input type="checkbox" checked={commission.pending === true} onChange={(event) => patchCommission({ pending: event.target.checked })} />
                <span>{t('dealer.commission_pending')}</span>
              </label>
              <label className="ns-field">
                {t('dealer.commission_purchase_type')}
                <select className="ns-input" value={commission.purchase?.type || 'none'} onChange={(event) => patchCommission({ purchase: { type: event.target.value, value: commission.purchase?.value || 0 } })}>
                  {['none', 'fixed', 'sale_percent'].map((type) => <option key={type} value={type}>{t(`commission.type.${type}`)}</option>)}
                </select>
              </label>
              <label className="ns-field">{t('dealer.commission_purchase_value')}<input className="ns-input" type="number" min={0} value={commission.purchase?.value || 0} onChange={(event) => patchCommission({ purchase: { type: commission.purchase?.type || 'none', value: Number(event.target.value) } })} /></label>
              <label className="ns-field">
                {t('dealer.commission_negative')}
                <select className="ns-input" value={commission.negativeMargin?.type || 'none'} onChange={(event) => patchCommission({ negativeMargin: { type: event.target.value as 'none' | 'fixed' | 'percent_of_price', value: commission.negativeMargin?.value || 0 } })}>
                  <option value="none">{t('commission.negative.none')}</option>
                  <option value="fixed">{t('commission.negative.fixed')}</option>
                  <option value="percent_of_price">{t('commission.negative.percent_of_price')}</option>
                </select>
              </label>
              <label className="ns-field">{t('dealer.commission_negative_value')}<input className="ns-input" type="number" min={0} value={commission.negativeMargin?.value || 0} onChange={(event) => patchCommission({ negativeMargin: { type: commission.negativeMargin?.type || 'none', value: Number(event.target.value) } })} /></label>
            </div>
            <p className="ns-meta">{t('creator.commission_hint')}</p>
          </div>
        );
      }
      default:
        return (
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('creator.tab_publish')}</h3></div>
            <dl className="vx-facts">
              <div className="vx-fact"><dt>{t('dealer.col_status')}</dt><dd>{selectedDealer ? t(`status.dealer.${selectedDealer.raw.status}`) : '—'}</dd></div>
              <div className="vx-fact"><dt>{t('admin.col_slots')}</dt><dd>{slots.length}</dd></div>
              <div className="vx-fact"><dt>{t('creator.unsaved_changes')}</dt><dd>{dirty ? t('ui.yes') : t('ui.no')}</dd></div>
              <div className="vx-fact"><dt>{t('creator.owner_required')}</dt><dd>{editing.ownerIdentifier ? editing.ownerIdentifier : t('creator.owner_missing')}</dd></div>
              <div className="vx-fact"><dt>{t('creator.attention_required')}</dt><dd>{editing.attention ? t('ui.yes') : t('ui.no')}</dd></div>
            </dl>
            <div className="vx-inline-end">
              <button className="ns-button" disabled={busy || !dirty} onClick={() => void saveDraft()}><Save className="ns-icon" /> {t('creator.save_draft')}</button>
              <button className="ns-button ns-button-primary" disabled={busy} onClick={() => void publishDealer()}><Upload className="ns-icon" /> {t('creator.publish')}</button>
            </div>
            <p className="ns-meta">{t('creator.publish_hint')}</p>
          </div>
        );
    }
  };

  if (loading && !data) {
    return <div className="ns-admin"><div className="ns-admin-content"><Loading /></div></div>;
  }
  if (!data) {
    return (
      <div className="ns-admin">
        <div className="ns-admin-content">
          <EmptyState titleKey="errors.forbidden" bodyKey={error ? `errors.${error}` : undefined} action={<button className="ns-button" onClick={() => session.set({ view: 'player' })}>{t('ui.back')}</button>} />
        </div>
      </div>
    );
  }

  const listContent = (
    <div className="vx-page">
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('creator.new_title')}</h3><span className="ns-meta">{t('creator.new_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">{t('dealer.field_name')}<input className="ns-input" type="text" maxLength={80} value={newName} onChange={(event) => setNewName(event.target.value)} /></label>
          <label className="ns-field">{t('dealer.field_description')}<input className="ns-input" type="text" maxLength={600} value={newDescription} onChange={(event) => setNewDescription(event.target.value)} /></label>
          <button className="ns-button ns-button-primary" disabled={busy || newName.trim().length < 2} onClick={() => void createDealer(newName, newDescription).then((ok) => { if (ok) { setNewName(''); setNewDescription(''); } })}><Plus className="ns-icon" /> {t('creator.create_action')}</button>
        </div>
      </div>

      {data.dealers.length === 0 ? (
        <EmptyState titleKey="creator.empty" bodyKey="creator.empty_hint" />
      ) : (
        <div className="ns-grid ns-grid-dealers">
          {data.dealers.map((dealer) => (
            <article className="ns-panel ns-stack-sm" key={dealer.summary.id}>
              <div className="ns-panel-head">
                <h3>{dealer.raw.name}</h3>
                <StatusTag domain="dealer" status={dealer.raw.status} />
              </div>
              <p className="ns-meta">{dealer.raw.description || t('dealers.no_description')}</p>
              <dl className="vx-facts">
                <div className="vx-fact"><dt>{t('admin.col_slots')}</dt><dd>{dealer.slots.length}</dd></div>
                <div className="vx-fact"><dt>{t('admin.col_inventory')}</dt><dd>{dealer.summary.inventory?.active ?? 0}</dd></div>
                <div className="vx-fact"><dt>{t('admin.col_owner')}</dt><dd>{dealer.raw.ownerName || '—'}</dd></div>
                <div className="vx-fact"><dt>{t('creator.unsaved_changes')}</dt><dd>{dealer.raw.hasDraft ? t('ui.yes') : t('ui.no')}</dd></div>
              </dl>
              <div className="vx-inline ns-actions-start">
                <button className="ns-button ns-button-primary" onClick={() => { selectDealer(dealer.summary.id); setTab('general'); }}>{t('ui.edit')}</button>
                <button className="ns-button" disabled={busy} onClick={() => void duplicateDealer(dealer.summary.id)}>{t('creator.duplicate')}</button>
                {dealer.raw.status === 'disabled' ? (
                  <button className="ns-button" disabled={busy} onClick={() => void enableDealer(dealer.summary.id)}>{t('creator.enable')}</button>
                ) : (
                  <button className="ns-button ns-button-danger" disabled={busy} onClick={() => void disableDealer(dealer.summary.id)}>{t('creator.disable')}</button>
                )}
              </div>
            </article>
          ))}
        </div>
      )}
    </div>
  );

  return (
    <Shell
      brand={config.brand}
      variant="workspace"
      subtitleKey="ui.creator"
      title={selectedDealer ? editing?.name || '' : t('creator.title')}
      description={selectedDealer ? t('creator.header_editing', { status: t(`status.dealer.${selectedDealer.raw.status}`) }) : t('creator.subtitle')}
      actions={
        <>
          {dirty && <StatusTag domain="generic" status="pending" label={t('creator.unsaved_changes')} />}
          <button className="ns-button ns-button-sm" onClick={() => requestLeave('admin')}>{t('ui.back_to_admin')}</button>
        </>
      }
      nav={nav}
      active={selectedId ? tab : 'list'}
      onNav={(id) => {
        if (id === 'list') { requestLeave('list'); return; }
        setTab(id);
      }}
      helpEnabled={config.help.enabled}
      onHelp={openHelp}
    >
      {placing && (
        <div className="vx-placement" role="status">
          <kbd>W</kbd>/<kbd>S</kbd> {t('creator.placement_distance')} · <kbd>A</kbd>/<kbd>D</kbd> {t('creator.placement_rotate')} · <kbd>E</kbd> {t('creator.placement_confirm')} · <kbd>Backspace</kbd> {t('ui.cancel')}
        </div>
      )}
      {selectedId && editing ? (
        <div className="vx-page">
          {leaving && dirty && (
            <div className="ns-panel ns-stack-sm" role="alertdialog" aria-label={t('creator.leave_title')}>
              <div className="ns-panel-head"><h3>{t('creator.leave_title')}</h3><span className="ns-meta">{t('creator.leave_hint')}</span></div>
              <div className="vx-inline ns-actions-start">
                <button className="ns-button ns-button-primary" disabled={busy} onClick={() => void saveDraft().then((ok) => { if (ok) leave(leaving); })}>{t('creator.save_draft')}</button>
                <button className="ns-button ns-button-danger" disabled={busy} onClick={() => leave(leaving)}>{t('creator.leave_discard')}</button>
                {/* Focusing the safe choice also scrolls the warning into view when the form was scrolled down. */}
                <button className="ns-button" autoFocus onClick={() => setLeaving(null)}>{t('creator.leave_stay')}</button>
              </div>
            </div>
          )}
          {tab !== 'publish' && (
            <div className="ns-toolbar">
              <span className="ns-meta">{t('creator.editing_hint')}</span>
              <div className="ns-actions">
                <button className="ns-button" disabled={busy || !dirty} onClick={() => void saveDraft()}><Save className="ns-icon" /> {t('creator.save_draft')}</button>
                <button className="ns-button ns-button-primary" disabled={busy} onClick={() => void publishDealer()}><Upload className="ns-icon" /> {t('creator.publish')}</button>
              </div>
            </div>
          )}
          {renderEditor()}
        </div>
      ) : (
        listContent
      )}
    </Shell>
  );
}
