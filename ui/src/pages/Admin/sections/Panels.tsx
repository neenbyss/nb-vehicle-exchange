import { useEffect, useState } from 'react';
import { ArrowLeft, Search } from 'lucide-react';
import { t } from '@/services/i18n';
import { dateTime, money } from '@/lib/format';
import { ContractDocument } from '@/components/ContractDocument';
import { EmptyState, Loading, StatusTag } from '@/components/Primitives';
import { Timeline } from '@/components/Timeline';
import { VehicleImage } from '@/components/VehicleImage';
import {
  admin, adjustFunds, correctContract, correctVehicle, importVehicle, loadAdminContracts, loadAdminVehicles, loadAudit, loadMovements,
  loadOperations, openAdminContract, openAdminVehicle, plateChange, retryOperation, reverseMovement, runSearch, setVehiclePhoto,
} from '@/stores/admin';
import type { AdminSnapshot, Vehicle } from '@/types/api';

export function AdminOverview({ snapshot, onGo, onOpenDealer, onMovements }: { snapshot: AdminSnapshot; onGo: (section: string) => void; onOpenDealer: (dealerId: number) => void; onMovements: (dealerId: number) => void }) {
  return (
    <div className="vx-page">
      <div className="vx-kpi">
        <div className="vx-kpi-card"><span>{t('admin.kpi_dealers')}</span><strong>{snapshot.overview.counts.dealers}</strong><small>{t('admin.kpi_dealers_hint', { published: snapshot.overview.counts.published, draft: snapshot.overview.counts.draft, disabled: snapshot.overview.counts.disabled })}</small></div>
        <div className="vx-kpi-card"><span>{t('admin.kpi_contracts')}</span><strong>{snapshot.overview.contracts}</strong></div>
        <div className="vx-kpi-card"><span>{t('admin.kpi_vehicles')}</span><strong>{snapshot.overview.vehicles}</strong></div>
        <div className="vx-kpi-card" data-tone={snapshot.overview.operations.pending > 0 ? 'warning' : undefined}><span>{t('admin.kpi_operations')}</span><strong>{snapshot.overview.operations.pending}</strong></div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head">
          <h3>{t('admin.dealers_title')}</h3>
          <button className="ns-button ns-button-sm" onClick={() => onGo('creator')}>{t('admin.open_creator')}</button>
        </div>
        {snapshot.dealers.length === 0 ? (
          <EmptyState titleKey="admin.no_dealers" bodyKey="admin.no_dealers_hint" />
        ) : (
          <div className="ns-table-pane">
            <table className="ns-table">
              <thead>
                <tr>
                  <th>{t('admin.col_dealer')}</th>
                  <th>{t('dealer.col_status')}</th>
                  <th>{t('admin.col_owner')}</th>
                  <th className="ns-num">{t('admin.col_balance')}</th>
                  <th className="ns-num">{t('admin.col_inventory')}</th>
                  <th className="ns-num">{t('admin.col_employees')}</th>
                  <th className="ns-num">{t('admin.col_slots')}</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {snapshot.dealers.map((dealer) => (
                  <tr key={dealer.id}>
                    <td><strong>{dealer.name}</strong><small>{dealer.society || '—'}</small></td>
                    <td><StatusTag domain="dealer" status={dealer.status} /></td>
                    <td>{dealer.ownerName || '—'}<small>{dealer.ownerIdentifier || ''}</small></td>
                    <td className="ns-num">{money(dealer.balance)}</td>
                    <td className="ns-num">{dealer.inventory?.active ?? 0}</td>
                    <td className="ns-num">{dealer.employees ?? 0}</td>
                    <td className="ns-num">{typeof dealer.slots === 'number' ? dealer.slots : 0}</td>
                    <td className="ns-num">
                      <div className="ns-actions ns-actions-nowrap">
                        <button className="ns-button ns-button-sm" onClick={() => onOpenDealer(dealer.id)}>{t('admin.open_creator')}</button>
                        <button className="ns-button ns-button-sm" onClick={() => onMovements(dealer.id)}>{t('admin.movements_action')}</button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}

export function AdminSearch() {
  const query = admin.use((s) => s.query);
  const results = admin.use((s) => s.results);
  const searching = admin.use((s) => s.searching);
  return (
    <div className="vx-page">
      <div className="vx-inline">
        <input className="ns-input vx-grow" type="search" placeholder={t('admin.search_placeholder')} value={query} onChange={(event) => void runSearch(event.target.value)} aria-label={t('admin.search_placeholder')} />
        <Search className="ns-icon ns-muted" />
      </div>
      {searching && <Loading />}
      {!results && !searching && <p className="vx-muted">{t('admin.search_hint')}</p>}
      {results && (
        <>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('admin.results_vehicles')}</h3><span className="ns-meta">{results.vehicles.length}</span></div>
            {results.vehicles.length === 0 ? <p className="vx-muted">{t('ui.no_results')}</p> : results.vehicles.map((vehicle) => (
              <button key={vehicle.id} type="button" className="vx-row vx-row-button" onClick={() => void openAdminVehicle(vehicle.id)}>
                <span className="vx-row-copy"><strong>{vehicle.modelLabel || vehicle.model} · <span className="vx-plate">{vehicle.plate}</span></strong><span>{t('admin.vehicle_owner', { name: vehicle.ownerName || vehicle.ownerRef || '—', type: t(`owner.type.${vehicle.ownerType || 'none'}`) })}{vehicle.matchedAlias ? ` · ${t('admin.matched_old_plate')}` : ''}</span></span>
                <StatusTag domain="vehicle" status={vehicle.transferStatus || 'available'} />
              </button>
            ))}
          </div>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('admin.results_contracts')}</h3><span className="ns-meta">{results.contracts.length}</span></div>
            {results.contracts.length === 0 ? <p className="vx-muted">{t('ui.no_results')}</p> : results.contracts.map((contract) => (
              <button key={contract.id} type="button" className="vx-row vx-row-button" onClick={() => void openAdminContract(contract.id)}>
                <span className="vx-row-copy"><strong>{contract.number} · {t(`contract.type.${contract.type}`)}</strong><span>{contract.modelLabel} · {contract.sellerName} → {contract.buyerName} · {money(contract.price)}</span></span>
                <StatusTag domain="contract" status={contract.status} />
              </button>
            ))}
          </div>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('admin.results_dealers')}</h3><span className="ns-meta">{results.dealers.length}</span></div>
            {results.dealers.length === 0 ? <p className="vx-muted">{t('ui.no_results')}</p> : results.dealers.map((dealer) => (
              <div className="vx-row" key={dealer.id}><span className="vx-row-copy"><strong>{dealer.name}</strong><span>{dealer.ownerName || '—'}</span></span><StatusTag domain="dealer" status={dealer.status} /></div>
            ))}
          </div>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('admin.results_employees')}</h3><span className="ns-meta">{results.employees.length}</span></div>
            {results.employees.length === 0 ? <p className="vx-muted">{t('ui.no_results')}</p> : results.employees.map((employee) => (
              <div className="vx-row" key={employee.id}><span className="vx-row-copy"><strong>{employee.name}</strong><span>{employee.dealerName} · {t(`role.${employee.role}`)}</span></span><StatusTag domain="employee" status={employee.status} /></div>
            ))}
          </div>
          <div className="ns-panel ns-stack-sm">
            <div className="ns-panel-head"><h3>{t('admin.results_inventory')}</h3><span className="ns-meta">{results.inventory.length}</span></div>
            {results.inventory.length === 0 ? <p className="vx-muted">{t('ui.no_results')}</p> : results.inventory.map((item) => (
              <div className="vx-row" key={item.id}><span className="vx-row-copy"><strong>{item.modelLabel || item.model} · <span className="vx-plate">{item.plate}</span></strong><span>{money(item.listedPrice)}</span></span><StatusTag domain="inventory" status={item.status} /></div>
            ))}
          </div>
        </>
      )}
    </div>
  );
}

export function AdminVehicles({ onOpen }: { onOpen: (vehicleId: number) => void }) {
  const vehicles = admin.use((s) => s.vehicles);
  const total = admin.use((s) => s.vehicleTotal);
  const search = admin.use((s) => s.vehicleSearch);
  const [importPlate, setImportPlate] = useState('');
  const [importOwner, setImportOwner] = useState('');
  const [importName, setImportName] = useState('');
  const busy = admin.use((s) => s.busy);

  useEffect(() => {
    void loadAdminVehicles('');
  }, []);

  return (
    <div className="vx-page">
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('admin.import_title')}</h3><span className="ns-meta">{t('admin.import_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">{t('admin.import_plate')}<input className="ns-input" type="text" maxLength={12} value={importPlate} onChange={(event) => setImportPlate(event.target.value)} /></label>
          <label className="ns-field">{t('admin.import_owner_id')}<input className="ns-input" type="text" maxLength={64} value={importOwner} onChange={(event) => setImportOwner(event.target.value)} /></label>
          <label className="ns-field">{t('admin.import_owner_name')}<input className="ns-input" type="text" maxLength={100} value={importName} onChange={(event) => setImportName(event.target.value)} /></label>
          <button className="ns-button ns-button-primary" disabled={busy || !importPlate || !importOwner || !importName} onClick={() => void importVehicle(importPlate, importOwner, importName).then((ok) => { if (ok) { setImportPlate(''); setImportOwner(''); setImportName(''); } })}>{t('admin.import_action')}</button>
        </div>
      </div>

      <div className="ns-toolbar">
        <input className="ns-input ns-search vx-search-wide" type="search" placeholder={t('admin.vehicles_search')} defaultValue={search} onKeyDown={(event) => { if (event.key === 'Enter') void loadAdminVehicles((event.target as HTMLInputElement).value); }} aria-label={t('admin.vehicles_search')} />
        <span className="ns-meta">{t('admin.vehicles_count', { count: total })}</span>
      </div>

      {vehicles.length === 0 ? (
        <EmptyState titleKey="admin.no_vehicles" bodyKey="admin.no_vehicles_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('dealer.col_vehicle')}</th>
                <th>{t('admin.col_owner')}</th>
                <th>{t('vehicle.transfer_status')}</th>
                <th className="ns-num">{t('vehicle.transfers')}</th>
                <th>{t('admin.col_updated')}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {vehicles.map((vehicle) => (
                <tr key={vehicle.id}>
                  <td><strong>{vehicle.modelLabel || vehicle.model}</strong><small><span className="vx-plate">{vehicle.plate}</span> · #{vehicle.id}</small></td>
                  <td>{vehicle.ownerName || '—'}<small>{t(`owner.type.${vehicle.ownerType || 'none'}`)}{vehicle.ownerRef ? ` · ${vehicle.ownerRef}` : ''}</small></td>
                  <td><StatusTag domain="vehicle" status={vehicle.transferStatus || 'available'} /></td>
                  <td className="ns-num">{vehicle.transferCount ?? 0}</td>
                  <td>{dateTime(vehicle.updatedAt)}</td>
                  <td className="ns-num"><button className="ns-button ns-button-sm" onClick={() => onOpen(vehicle.id)}>{t('ui.details')}</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

export function AdminVehicleDetail({ vehicle, onBack }: { vehicle: Vehicle; onBack: () => void }) {
  const busy = admin.use((s) => s.busy);
  const [plate, setPlate] = useState('');
  const [plateReason, setPlateReason] = useState('');
  const [correction, setCorrection] = useState({ color: '', mileage: '', engineHealth: '', bodyHealth: '', modelLabel: '', registrationStatus: '' });
  const [correctionReason, setCorrectionReason] = useState('');
  const [photo, setPhoto] = useState(vehicle.photoUrl || '');

  const applyPlate = () => {
    if (plate.trim().length < 2 || plateReason.trim().length < 3) return;
    void plateChange(vehicle.id, plate, plateReason).then((ok) => { if (ok) { setPlate(''); setPlateReason(''); } });
  };

  const applyCorrection = () => {
    const fields: Record<string, unknown> = {};
    if (correction.color) fields.color = correction.color;
    if (correction.mileage) fields.mileage = Number(correction.mileage);
    if (correction.engineHealth) fields.engineHealth = Number(correction.engineHealth);
    if (correction.bodyHealth) fields.bodyHealth = Number(correction.bodyHealth);
    if (correction.modelLabel) fields.modelLabel = correction.modelLabel;
    if (correction.registrationStatus) fields.registrationStatus = correction.registrationStatus;
    if (Object.keys(fields).length === 0 || correctionReason.trim().length < 3) return;
    void correctVehicle(vehicle.id, fields, correctionReason).then((ok) => { if (ok) { setCorrection({ color: '', mileage: '', engineHealth: '', bodyHealth: '', modelLabel: '', registrationStatus: '' }); setCorrectionReason(''); } });
  };

  return (
    <div className="vx-page">
      <div className="vx-inline"><button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button></div>

      <section className="vx-hero">
        <div className="vx-hero-media"><VehicleImage src={vehicle.photo} alt={vehicle.modelLabel || vehicle.model} /></div>
        <div className="vx-hero-body">
          <div>
            <h2>{vehicle.modelLabel || vehicle.model}</h2>
            <div className="vx-hero-plate"><span className="vx-plate">{vehicle.plate}</span><span>#{vehicle.id}</span><span>· {t(`owner.type.${vehicle.ownerType || 'none'}`)}</span></div>
          </div>
          <dl className="vx-facts">
            <div className="vx-fact"><dt>{t('admin.col_owner')}</dt><dd>{vehicle.ownerName || '—'}<small>{vehicle.ownerRef || ''}</small></dd></div>
            <div className="vx-fact"><dt>{t('vehicle.transfer_status')}</dt><dd>{t(`status.vehicle.${vehicle.transferStatus || 'available'}`)}</dd></div>
            <div className="vx-fact"><dt>{t('vehicle.registration')}</dt><dd>{t(`status.registration.${vehicle.registrationStatus || 'active'}`)}</dd></div>
            <div className="vx-fact"><dt>{t('vehicle.transfers')}</dt><dd>{vehicle.transferCount ?? 0}</dd></div>
            <div className="vx-fact"><dt>{t('vehicle.mileage')}</dt><dd>{vehicle.mileage ?? '—'}</dd></div>
            <div className="vx-fact"><dt>{t('vehicle.condition_title')}</dt><dd>{Math.round(vehicle.engineHealth ?? 0)}% / {Math.round(vehicle.bodyHealth ?? 0)}%</dd></div>
          </dl>
        </div>
      </section>

      <div className="vx-split vx-split-even">
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('admin.plate_title')}</h3></div>
          <div className="vx-form-grid">
            <label className="ns-field">{t('admin.import_plate')}<input className="ns-input" type="text" maxLength={12} value={plate} onChange={(event) => setPlate(event.target.value)} /></label>
            <label className="ns-field">{t('admin.reason')}<input className="ns-input" type="text" maxLength={240} value={plateReason} onChange={(event) => setPlateReason(event.target.value)} /></label>
            <button className="ns-button ns-button-primary" disabled={busy || !plate || !plateReason} onClick={applyPlate}>{t('admin.plate_action')}</button>
          </div>
          {vehicle.plates && vehicle.plates.length > 0 && (
            <div className="vx-chips">
              {vehicle.plates.map((entry) => <span className="vx-chip" key={entry.id}>{entry.plate}{entry.active ? ` · ${t('vehicle.current_plate')}` : ''}</span>)}
            </div>
          )}
        </div>

        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('admin.photo_title')}</h3></div>
          <div className="vx-form-grid">
            <label className="ns-field">{t('admin.photo_url')}<input className="ns-input" type="text" maxLength={512} value={photo} onChange={(event) => setPhoto(event.target.value)} placeholder={t('placeholder.url')} /></label>
            <button className="ns-button" disabled={busy} onClick={() => void setVehiclePhoto(vehicle.id, photo)}>{t('admin.photo_action')}</button>
          </div>
          <p className="ns-meta">{t('admin.photo_hint')}</p>
        </div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('admin.correct_title')}</h3><span className="ns-meta">{t('admin.correct_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">{t('vehicle.color')}<input className="ns-input" type="text" maxLength={32} value={correction.color} onChange={(event) => setCorrection({ ...correction, color: event.target.value })} /></label>
          <label className="ns-field">{t('vehicle.mileage')}<input className="ns-input" type="number" min={0} value={correction.mileage} onChange={(event) => setCorrection({ ...correction, mileage: event.target.value })} /></label>
          <label className="ns-field">{t('vehicle.engine')} %<input className="ns-input" type="number" min={0} max={100} value={correction.engineHealth} onChange={(event) => setCorrection({ ...correction, engineHealth: event.target.value })} /></label>
          <label className="ns-field">{t('vehicle.body')} %<input className="ns-input" type="number" min={0} max={100} value={correction.bodyHealth} onChange={(event) => setCorrection({ ...correction, bodyHealth: event.target.value })} /></label>
          <label className="ns-field">{t('admin.model_label')}<input className="ns-input" type="text" maxLength={100} value={correction.modelLabel} onChange={(event) => setCorrection({ ...correction, modelLabel: event.target.value })} /></label>
          <label className="ns-field">{t('vehicle.registration')}
            <select className="ns-input" value={correction.registrationStatus} onChange={(event) => setCorrection({ ...correction, registrationStatus: event.target.value })}>
              <option value="">—</option>
              <option value="active">{t('status.registration.active')}</option>
              <option value="pending">{t('status.registration.pending')}</option>
              <option value="suspended">{t('status.registration.suspended')}</option>
            </select>
          </label>
          <label className="ns-field">{t('admin.reason')}<input className="ns-input" type="text" maxLength={240} value={correctionReason} onChange={(event) => setCorrectionReason(event.target.value)} /></label>
          <button className="ns-button ns-button-primary" disabled={busy || !correctionReason} onClick={applyCorrection}>{t('admin.correct_action')}</button>
        </div>
      </div>

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('vehicle.history_title')}</h3><span className="ns-meta">{t('admin.history_hint')}</span></div>
        <Timeline events={vehicle.events || []} showActor />
      </div>

      {vehicle.contracts && vehicle.contracts.length > 0 && (
        <div className="ns-panel ns-stack-sm">
          <div className="ns-panel-head"><h3>{t('admin.results_contracts')}</h3></div>
          <div className="ns-stack-sm">
            {vehicle.contracts.map((contract) => (
              <button key={contract.id} type="button" className="vx-row vx-row-button" onClick={() => void openAdminContract(contract.id)}>
                <span className="vx-row-copy"><strong>{contract.number} · {t(`contract.type.${contract.type}`)}</strong><span>{money(contract.price)} · {dateTime(contract.completedAt || contract.createdAt)}</span></span>
                <StatusTag domain="contract" status={contract.status} />
              </button>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}

export function AdminContracts({ onOpen }: { onOpen: (contractId: number) => void }) {
  const contracts = admin.use((s) => s.contracts);
  const total = admin.use((s) => s.contractTotal);
  const filters = admin.use((s) => s.contractFilters);
  const [local, setLocal] = useState<Record<string, string>>(filters);

  useEffect(() => {
    void loadAdminContracts({});
  }, []);

  const apply = (patch: Partial<Record<string, string>>) => {
    const next: Record<string, string> = { ...local };
    for (const [key, value] of Object.entries(patch)) if (value !== undefined) next[key] = value;
    setLocal(next);
    void loadAdminContracts(next);
  };

  return (
    <div className="vx-page">
      <div className="ns-panel">
        <div className="vx-form-grid">
          <label className="ns-field">{t('contract.number')}<input className="ns-input" type="text" maxLength={32} value={local.number || ''} onChange={(event) => setLocal({ ...local, number: event.target.value })} /></label>
          <label className="ns-field">{t('contract.field.plate')}<input className="ns-input" type="text" maxLength={12} value={local.plate || ''} onChange={(event) => setLocal({ ...local, plate: event.target.value })} /></label>
          <label className="ns-field">{t('admin.filter_player')}<input className="ns-input" type="text" maxLength={100} value={local.player || ''} onChange={(event) => setLocal({ ...local, player: event.target.value })} /></label>
          <label className="ns-field">{t('admin.filter_employee')}<input className="ns-input" type="text" maxLength={100} value={local.employee || ''} onChange={(event) => setLocal({ ...local, employee: event.target.value })} /></label>
          <label className="ns-field">{t('admin.filter_type')}
            <select className="ns-input" value={local.type || ''} onChange={(event) => apply({ type: event.target.value })}>
              <option value="">{t('dealer.all_types')}</option>
              {['player_sale', 'dealer_purchase', 'dealer_sale', 'consignment', 'consignment_cancel'].map((type) => <option key={type} value={type}>{t(`contract.type.${type}`)}</option>)}
            </select>
          </label>
          <label className="ns-field">{t('dealer.col_status')}
            <select className="ns-input" value={local.status || ''} onChange={(event) => apply({ status: event.target.value })}>
              <option value="">{t('dealer.all_statuses')}</option>
              {['pending_signature', 'completed', 'cancelled', 'superseded', 'expired'].map((status) => <option key={status} value={status}>{t(`status.contract.${status}`)}</option>)}
            </select>
          </label>
          <label className="ns-field">{t('stats.from')}<input className="ns-input" type="date" value={local.fromDate || ''} onChange={(event) => setLocal({ ...local, fromDate: event.target.value })} /></label>
          <label className="ns-field">{t('stats.to')}<input className="ns-input" type="date" value={local.toDate || ''} onChange={(event) => setLocal({ ...local, toDate: event.target.value })} /></label>
          <button className="ns-button ns-button-primary" onClick={() => apply({
            from: local.fromDate ? String(Math.floor(new Date(`${local.fromDate}T00:00:00`).getTime() / 1000)) : '',
            to: local.toDate ? String(Math.floor(new Date(`${local.toDate}T23:59:59`).getTime() / 1000)) : '',
          })}>{t('ui.search')}</button>
        </div>
      </div>
      <span className="ns-meta">{t('admin.contracts_count', { count: total })}</span>
      {contracts.length === 0 ? (
        <EmptyState titleKey="admin.no_contracts" bodyKey="admin.no_contracts_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('contract.number')}</th>
                <th>{t('admin.filter_type')}</th>
                <th>{t('contract.party.vehicle')}</th>
                <th>{t('contract.party.seller')} → {t('contract.party.buyer')}</th>
                <th className="ns-num">{t('contract.field.agreed_price')}</th>
                <th>{t('dealer.col_status')}</th>
                <th>{t('dealer.col_date')}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {contracts.map((contract) => (
                <tr key={contract.id}>
                  <td><strong>{contract.number}</strong><small>{contract.dealerName || '—'}</small></td>
                  <td>{t(`contract.type.${contract.type}`)}</td>
                  <td>{contract.modelLabel || contract.model}<small><span className="vx-plate">{contract.plate}</span></small></td>
                  <td>{contract.sellerName || '—'}<small>→ {contract.buyerName || '—'}</small></td>
                  <td className="ns-num">{money(contract.price)}</td>
                  <td><StatusTag domain="contract" status={contract.status} /></td>
                  <td>{dateTime(contract.completedAt || contract.createdAt)}</td>
                  <td className="ns-num"><button className="ns-button ns-button-sm" onClick={() => onOpen(contract.id)}>{t('ui.details')}</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

export function AdminContractDetail({ onBack }: { onBack: () => void }) {
  const contract = admin.use((s) => s.contractDetail);
  const busy = admin.use((s) => s.busy);
  const [notes, setNotes] = useState('');
  const [reason, setReason] = useState('');
  if (!contract) return <Loading />;
  return (
    <div className="vx-page">
      <div className="vx-inline"><button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button></div>
      <ContractDocument contract={contract} showCommission showInternal />

      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('admin.correct_contract_title')}</h3><span className="ns-meta">{t('admin.correct_contract_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">{t('contract.field.notes')}<input className="ns-input" type="text" maxLength={300} value={notes} onChange={(event) => setNotes(event.target.value)} /></label>
          <label className="ns-field">{t('admin.reason')}<input className="ns-input" type="text" maxLength={240} value={reason} onChange={(event) => setReason(event.target.value)} /></label>
          <button className="ns-button ns-button-primary" disabled={busy || !reason || !notes} onClick={() => void correctContract(contract.id, { notes }, reason).then((ok) => { if (ok) { setNotes(''); setReason(''); } })}>{t('admin.correct_action')}</button>
        </div>
        {contract.corrections && contract.corrections.length > 0 && (
          <div className="ns-stack-sm">
            <span className="ns-meta">{t('admin.corrections_title')}</span>
            {contract.corrections.map((entry) => (
              <div className="vx-row" key={entry.id}>
                <span className="vx-row-copy">
                  <strong>{entry.adminName || entry.adminIdentifier} · {dateTime(entry.createdAt)}</strong>
                  <span>{entry.reason}</span>
                </span>
                <span className="ns-meta">{t('admin.correction_before_after')}</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

export function AdminAudit() {
  const audit = admin.use((s) => s.audit);
  const [action, setAction] = useState('');
  useEffect(() => {
    void loadAudit({});
  }, []);
  return (
    <div className="vx-page">
      <div className="ns-toolbar">
        <input className="ns-input ns-search" type="text" placeholder={t('admin.filter_action')} value={action} onChange={(event) => setAction(event.target.value)} onKeyDown={(event) => { if (event.key === 'Enter') void loadAudit({ action }); }} aria-label={t('admin.filter_action')} />
        <button className="ns-button ns-button-sm" onClick={() => void loadAudit({ action })}>{t('ui.search')}</button>
      </div>
      {audit.length === 0 ? (
        <EmptyState titleKey="admin.no_audit" bodyKey="admin.no_audit_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('dealer.col_date')}</th>
                <th>{t('admin.col_admin')}</th>
                <th>{t('admin.col_action')}</th>
                <th>{t('admin.reason')}</th>
                <th>{t('admin.col_reference')}</th>
              </tr>
            </thead>
            <tbody>
              {audit.map((entry) => (
                <tr key={entry.id}>
                  <td>{dateTime(entry.createdAt)}</td>
                  <td><strong>{entry.adminName || '—'}</strong><small>{entry.adminIdentifier}</small></td>
                  <td>{t(`audit.action.${entry.action}`)}</td>
                  <td>{entry.reason || '—'}</td>
                  <td>{entry.referenceType ? `${entry.referenceType} #${entry.referenceId}` : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

// Mirrors TransferService.needsManualReview: the server refuses to retry these.
const MANUAL_REVIEW_ERRORS = ['reversal_failed', 'money_unverified', 'recovered_not_charged'];

export function AdminOperations() {
  const operations = admin.use((s) => s.operations);
  const busy = admin.use((s) => s.busy);
  useEffect(() => {
    void loadOperations();
  }, []);
  return (
    <div className="vx-page">
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('admin.operations_title')}</h3><span className="ns-meta">{t('admin.operations_hint')}</span></div>
        {operations.length === 0 ? (
          <EmptyState titleKey="admin.no_operations" bodyKey="admin.no_operations_hint" />
        ) : (
          <div className="ns-table-pane">
            <table className="ns-table">
              <thead>
                <tr>
                  <th>{t('admin.col_operation')}</th>
                  <th>{t('dealer.col_type')}</th>
                  <th>{t('dealer.col_status')}</th>
                  <th>{t('admin.col_step')}</th>
                  <th>{t('admin.col_error')}</th>
                  <th>{t('dealer.col_date')}</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {operations.map((operation) => (
                  <tr key={operation.id}>
                    <td><strong>{operation.key}</strong></td>
                    <td>{t(`admin.operation_type.${operation.type}`)}</td>
                    <td><StatusTag domain="operation" status={operation.status} /></td>
                    <td>{t(`admin.operation_step.${operation.step}`)}</td>
                    <td>{operation.error ? t(`errors.${operation.error}`) : '—'}</td>
                    <td>{dateTime(operation.updatedAt)}</td>
                    <td className="ns-num">
                      {operation.step === 'money' && MANUAL_REVIEW_ERRORS.includes(operation.error ?? '') ? (
                        <span className="ns-meta" title={t('admin.manual_review_hint')}>{t('admin.manual_review')}</span>
                      ) : operation.status === 'failed' || operation.status === 'started' ? (
                        <button className="ns-button ns-button-sm" disabled={busy} onClick={() => void retryOperation(operation.key)}>{t('admin.retry')}</button>
                      ) : null}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}

export function AdminMovements({ dealerId, onBack }: { dealerId: number; onBack: () => void }) {
  const movements = admin.use((s) => s.movements);
  const busy = admin.use((s) => s.busy);
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');
  const [reverseReason, setReverseReason] = useState('');
  const [reversing, setReversing] = useState<number | null>(null);

  useEffect(() => {
    void loadMovements(dealerId);
  }, [dealerId]);

  return (
    <div className="vx-page">
      <div className="vx-inline"><button className="ns-button ns-button-sm ns-button-ghost" onClick={onBack}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button></div>
      <div className="ns-panel ns-stack-sm">
        <div className="ns-panel-head"><h3>{t('admin.adjust_title')}</h3><span className="ns-meta">{t('admin.adjust_hint')}</span></div>
        <div className="vx-form-grid">
          <label className="ns-field">{t('dealer.withdraw_amount')}<input className="ns-input" type="number" value={amount} onChange={(event) => setAmount(event.target.value)} /></label>
          <label className="ns-field">{t('admin.reason')}<input className="ns-input" type="text" maxLength={240} value={reason} onChange={(event) => setReason(event.target.value)} /></label>
          <button className="ns-button ns-button-primary" disabled={busy || !amount || reason.trim().length < 3} onClick={() => void adjustFunds(dealerId, Math.floor(Number(amount)), reason).then((ok) => { if (ok) { setAmount(''); setReason(''); } })}>{t('admin.adjust_action')}</button>
        </div>
      </div>
      {movements.length === 0 ? (
        <EmptyState titleKey="dealer.no_movements" bodyKey="dealer.no_movements_hint" />
      ) : (
        <div className="ns-table-pane">
          <table className="ns-table">
            <thead>
              <tr>
                <th>{t('dealer.col_date')}</th>
                <th>{t('dealer.col_type')}</th>
                <th>{t('dealer.col_operation')}</th>
                <th className="ns-num">{t('dealer.col_amount')}</th>
                <th className="ns-num">{t('dealer.col_balance')}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {movements.map((movement) => (
                <tr key={movement.id}>
                  <td>{dateTime(movement.createdAt)}</td>
                  <td>{t(`movement.type.${movement.type}`)}</td>
                  <td>{movement.contractId ? `#${movement.contractId}` : '—'}</td>
                  <td className={movement.amount >= 0 ? 'ns-num vx-num-positive' : 'ns-num vx-num-negative'}>{money(movement.amount)}</td>
                  <td className="ns-num">{movement.balanceAfter !== undefined ? money(movement.balanceAfter) : '—'}</td>
                  <td className="ns-num">
                    {movement.type !== 'reversal' && reversing !== movement.id && (
                      <button className="ns-button ns-button-sm" onClick={() => setReversing(movement.id)}>{t('admin.reverse')}</button>
                    )}
                    {reversing === movement.id && (
                      <div className="vx-inline">
                        <input className="ns-input vx-input-sm" type="text" placeholder={t('admin.reason')} value={reverseReason} onChange={(event) => setReverseReason(event.target.value)} aria-label={t('admin.reason')} />
                        <button className="ns-button ns-button-sm ns-button-danger" disabled={busy || reverseReason.trim().length < 3} onClick={() => void reverseMovement(movement.id, reverseReason).then((ok) => { if (ok) { setReversing(null); setReverseReason(''); } })}>{t('ui.confirm')}</button>
                      </div>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
