import { useEffect, useState } from 'react';
import { t } from '@/services/i18n';
import { EmptyState, Loading } from '@/components/Primitives';
import { Shell, type NavItem } from '@/components/Shell';
import { openHelp, session } from '@/stores/session';
import {
  admin, loadAdmin, loadAdminContracts, loadAudit, loadMovements, loadOperations, openAdminContract, openAdminVehicle, resetAdmin, setAdminSection,
} from '@/stores/admin';
import type { PageProps } from '@/types/page';
import {
  AdminAudit, AdminContractDetail, AdminContracts, AdminMovements, AdminOperations, AdminOverview, AdminSearch, AdminVehicleDetail, AdminVehicles,
} from '@/pages/Admin/sections/Panels';

const NAV: NavItem[] = [
  { id: 'overview', labelKey: 'nav.overview', icon: 'LayoutDashboard' },
  { id: 'search', labelKey: 'nav.search', icon: 'Search' },
  { id: 'vehicles', labelKey: 'nav.admin_vehicles', icon: 'CarFront' },
  { id: 'contracts', labelKey: 'nav.contracts', icon: 'FileSignature' },
  { id: 'audit', labelKey: 'nav.audit', icon: 'ScrollText' },
  { id: 'operations', labelKey: 'nav.operations', icon: 'Activity' },
  { id: 'creator', labelKey: 'nav.creator', icon: 'Store' },
];

const TITLES: Record<string, string> = {
  overview: 'admin.title_overview', search: 'admin.title_search', vehicles: 'admin.title_vehicles',
  vehicleDetail: 'admin.title_vehicle', contracts: 'admin.title_contracts', contractDetail: 'admin.title_contract',
  audit: 'admin.title_audit', operations: 'admin.title_operations', movements: 'admin.title_movements',
};

export function AdminPage({ config }: PageProps) {
  const snapshot = admin.use((s) => s.snapshot);
  const loading = admin.use((s) => s.loading);
  const error = admin.use((s) => s.error);
  const section = admin.use((s) => s.section);
  const vehicleDetail = admin.use((s) => s.vehicleDetail);
  const movementDealerId = admin.use((s) => s.movementDealerId);
  const version = session.use((s) => s.version);
  const busy = admin.use((s) => s.busy);
  const [movementDealer, setMovementDealer] = useState<number | null>(null);

  useEffect(() => {
    void loadAdmin(section);
  }, [version]);

  const go = (next: string) => {
    if (next === 'creator') {
      session.set({ view: 'creator', context: null });
      return;
    }
    if (next === 'vehicles') void loadAdmin(session.get().view === 'admin' ? 'vehicles' : 'vehicles');
    if (next === 'contracts') void loadAdminContracts();
    if (next === 'audit') void loadAudit();
    if (next === 'operations') void loadOperations();
    setAdminSection(next);
  };

  if (loading && !snapshot) {
    return <div className="ns-admin"><div className="ns-admin-content"><Loading /></div></div>;
  }
  if (!snapshot) {
    return (
      <div className="ns-admin">
        <div className="ns-admin-content">
          <EmptyState titleKey="errors.forbidden" bodyKey={error ? `errors.${error}` : undefined} action={<button className="ns-button" onClick={() => session.set({ view: 'player' })}>{t('ui.back')}</button>} />
        </div>
      </div>
    );
  }

  const body = () => {
    switch (section) {
      case 'search':
        return <AdminSearch />;
      case 'vehicles':
        return <AdminVehicles onOpen={(vehicleId) => void openAdminVehicle(vehicleId)} />;
      case 'vehicleDetail':
        return vehicleDetail ? <AdminVehicleDetail vehicle={vehicleDetail} onBack={() => { setAdminSection('vehicles'); }} /> : <Loading />;
      case 'contracts':
        return <AdminContracts onOpen={(contractId) => void openAdminContract(contractId)} />;
      case 'contractDetail':
        return <AdminContractDetail onBack={() => { setAdminSection('contracts'); void loadAdminContracts(); }} />;
      case 'audit':
        return <AdminAudit />;
      case 'operations':
        return <AdminOperations />;
      case 'movements':
        return movementDealerId ? <AdminMovements dealerId={movementDealerId} onBack={() => setAdminSection('overview')} /> : <Loading />;
      default:
        return (
          <AdminOverview
            snapshot={snapshot}
            onGo={go}
            onOpenDealer={(dealerId) => session.set({ view: 'creator', context: { dealerId } })}
            onMovements={(dealerId) => { setMovementDealer(dealerId); void loadMovements(dealerId); }}
          />
        );
    }
  };

  const active = section === 'vehicleDetail' ? 'vehicles' : section === 'contractDetail' ? 'contracts' : section === 'movements' ? 'overview' : section;

  return (
    <Shell
      brand={config.brand}
      variant="workspace"
      subtitleKey="ui.administration"
      title={t(TITLES[section] || 'admin.title_overview')}
      description={t('admin.header_subtitle')}
      actions={
        <>
          <button className="ns-button ns-button-sm" disabled={busy} onClick={() => void loadAdmin(section)}>{t('ui.refresh')}</button>
          <button className="ns-button ns-button-sm" onClick={() => session.set({ view: 'creator', context: null })}>{t('admin.open_creator')}</button>
          <button className="ns-button ns-button-sm" onClick={() => { resetAdmin(); session.set({ view: 'player' }); }}>{t('ui.back_to_player')}</button>
        </>
      }
      nav={NAV}
      active={active}
      onNav={go}
      helpEnabled={config.help.enabled}
      onHelp={openHelp}
    >
      {body()}
    </Shell>
  );
}
