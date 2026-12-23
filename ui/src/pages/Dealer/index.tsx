import { useEffect, useState } from 'react';
import { ArrowLeft } from 'lucide-react';
import { t } from '@/services/i18n';
import { money } from '@/lib/format';
import { ContractDocument } from '@/components/ContractDocument';
import { EmptyState, Loading, StatusTag } from '@/components/Primitives';
import { Shell, type NavItem } from '@/components/Shell';
import { call, dismissModal, openHelp, session, showKey } from '@/stores/session';
import {
  addDealerSlot, assignSlot, dealer, dealerCounter, dealerNegotiationAction, dealerPurchaseOffer, dealerSaleOffer, fireEmployee,
  hireEmployee, loadDealer, loadEmployeeDetail, loadFinance, loadInventory, loadStats, openDealerContract, openInventoryItem, payCommissions,
  reloadInventoryDetail, removeDealerSlot, resetDealer, setDealerSection, setPeriod, signDealerContract, suspendEmployee, updateDealerSlot,
  updateEmployee, updateInventoryPrice, updateSettings, withdrawFunds, withdrawInventoryItem,
} from '@/stores/dealer';
import { requestConsignmentEnd } from '@/stores/player';
import type { PageProps } from '@/types/page';
import { Overview } from '@/pages/Dealer/sections/Overview';
import { Inventory, InventoryDetail } from '@/pages/Dealer/sections/Inventory';
import { Purchases, Sales } from '@/pages/Dealer/sections/Trades';
import { EmployeeDetail, Employees } from '@/pages/Dealer/sections/Employees';
import { Finance } from '@/pages/Dealer/sections/Finance';
import { Stats } from '@/pages/Dealer/sections/Stats';
import { Settings } from '@/pages/Dealer/sections/Settings';
import type { DealerSnapshot, Membership, Negotiation } from '@/types/api';

const NAV: NavItem[] = [
  { id: 'overview', labelKey: 'nav.overview', icon: 'LayoutDashboard' },
  { id: 'inventory', labelKey: 'nav.inventory', icon: 'CarFront' },
  { id: 'purchases', labelKey: 'nav.purchases', icon: 'BadgeDollarSign' },
  { id: 'sales', labelKey: 'nav.sales', icon: 'ReceiptText' },
  { id: 'employees', labelKey: 'nav.employees', icon: 'Users' },
  { id: 'finance', labelKey: 'nav.finance', icon: 'Wallet' },
  { id: 'stats', labelKey: 'nav.stats', icon: 'ChartColumn' },
  { id: 'settings', labelKey: 'nav.settings', icon: 'Settings' },
];

const SECTION_TITLES: Record<string, string> = {
  overview: 'dealer.title_overview', inventory: 'dealer.title_inventory', inventoryDetail: 'dealer.title_inventory',
  purchases: 'dealer.title_purchases', sales: 'dealer.title_sales', employees: 'dealer.title_employees',
  employeeDetail: 'dealer.title_employee', finance: 'dealer.title_finance', stats: 'dealer.title_stats',
  settings: 'dealer.title_settings', contract: 'dealer.title_contract',
};

export function DealerPage({ config }: PageProps) {
  const context = session.use((s) => s.context);
  const version = session.use((s) => s.version);
  const dealerId = dealer.use((s) => s.dealerId);
  const snapshot = dealer.use((s) => s.snapshot);
  const loading = dealer.use((s) => s.loading);
  const error = dealer.use((s) => s.error);
  const section = dealer.use((s) => s.section);
  const inventory = dealer.use((s) => s.inventory);
  const inventoryTotal = dealer.use((s) => s.inventoryTotal);
  const inventoryFilters = dealer.use((s) => s.inventoryFilters);
  const inventoryDetail = dealer.use((s) => s.inventoryDetail);
  const employeeDetail = dealer.use((s) => s.employeeDetail);
  const report = dealer.use((s) => s.report);
  const statsEmployees = dealer.use((s) => s.statsEmployees);
  const period = dealer.use((s) => s.period);
  const from = dealer.use((s) => s.from);
  const to = dealer.use((s) => s.to);
  const finance = dealer.use((s) => s.finance);
  const contract = dealer.use((s) => s.contract);
  const busy = dealer.use((s) => s.busy);
  const [memberships, setMemberships] = useState<Membership[] | null>(null);
  const [salePrefill, setSalePrefill] = useState<number | null>(null);
  void memberships;

  useEffect(() => {
    const requested = context?.dealerId ?? dealerId;
    if (requested) {
      void loadDealer(requested, section === 'overview' || !snapshot ? 'overview' : section);
    } else {
      // No dealership chosen: list the ones this player works for.
      void (async () => {
        try {
          const snap = await call<{ memberships: Membership[] }>('playerSnapshot');
          setMemberships(snap.memberships);
          if (snap.memberships.length > 0) void loadDealer(snap.memberships[0].dealerId, 'overview');
        } catch {
          setMemberships([]);
        }
      })();
    }
  }, [context?.dealerId, version]);

  useEffect(() => {
    if (section === 'stats' && dealerId) void loadStats();
    if (section === 'finance' && dealerId) void loadFinance();
  }, [section, dealerId]);

  if (loading && !snapshot) {
    return <div className="ns-admin"><div className="ns-admin-content"><Loading /></div></div>;
  }
  if (!snapshot) {
    return (
      <div className="ns-admin">
        <div className="ns-admin-content">
          <EmptyState titleKey="dealer.no_access" bodyKey={error ? `errors.${error}` : 'dealer.no_access_hint'} action={<button className="ns-button" onClick={() => session.set({ view: 'player' })}>{t('ui.back')}</button>} />
        </div>
      </div>
    );
  }

  const permissions = snapshot.permissions;
  const dealerSummary = snapshot.dealer;
  const go = (next: string) => setDealerSection(next);

  const openNegotiation = (negotiation: Negotiation) => {
    if (negotiation.type === 'dealer_purchase') go('purchases');
    else go('sales');
  };

  const body = () => {
    switch (section) {
      case 'inventory':
        return (
          <Inventory
            items={inventory}
            total={inventoryTotal}
            filters={inventoryFilters}
            slots={dealerSummary.slots && Array.isArray(dealerSummary.slots) ? dealerSummary.slots : []}
            busy={busy}
            canEditPrices={permissions.edit_prices === true}
            onFilters={(patch) => void loadInventory(patch)}
            onOpen={(id) => void openInventoryItem(id)}
          />
        );
      case 'inventoryDetail':
        return (
          <InventoryDetail
            item={inventoryDetail}
            slots={dealerSummary.slots && Array.isArray(dealerSummary.slots) ? dealerSummary.slots : []}
            busy={busy}
            permissions={permissions}
            onBack={() => go('inventory')}
            onPrice={(listedPrice, minPrice) => inventoryDetail && void updateInventoryPrice(inventoryDetail.id, listedPrice, minPrice)}
            onWithdraw={(reason) => {
              if (!inventoryDetail) return;
              if (inventoryDetail.source === 'consignment') void requestConsignmentEnd(inventoryDetail.id, reason).then(() => reloadInventoryDetail(inventoryDetail.id));
              else void withdrawInventoryItem(inventoryDetail.id, reason).then(() => go('inventory'));
            }}
            onAssignSlot={(slotId) => inventoryDetail && void assignSlot(inventoryDetail.id, slotId)}
            onSell={() => {
              if (!inventoryDetail) return;
              setSalePrefill(inventoryDetail.id);
              go('sales');
            }}
          />
        );
      case 'purchases':
        return <Purchases snapshot={snapshot} busy={busy} onOpenContract={(id) => void openDealerContract(id)} onOpenInventory={(id) => void openInventoryItem(id)} />;
      case 'sales':
        return <Sales snapshot={{ ...snapshot, inventory: { ...snapshot.inventory, items: snapshot.inventory.items.length ? snapshot.inventory.items : inventory } }} busy={busy} onOpenContract={(id) => void openDealerContract(id)} onOpenInventory={(id) => void openInventoryItem(id)} />;
      case 'employees':
        return (
          <Employees
            snapshot={snapshot}
            busy={busy}
            onHire={(payload) => void hireEmployee(payload)}
            onUpdate={(employeeId, payload) => void updateEmployee(employeeId, payload)}
            onSuspend={(employeeId, suspended) => void suspendEmployee(employeeId, suspended)}
            onFire={(employeeId, reason) => void fireEmployee(employeeId, reason)}
            onOpenDetail={(employeeId) => void loadEmployeeDetail(employeeId)}
          />
        );
      case 'employeeDetail':
        if (!employeeDetail) return <Loading />;
        return (
          <EmployeeDetail
            detail={employeeDetail}
            busy={busy}
            canPay={permissions.pay_commissions === true}
            onBack={() => go('employees')}
            onPay={(ids) => void payCommissions(ids).then(() => loadEmployeeDetail(employeeDetail.employee.id))}
          />
        );
      case 'finance':
        return (
          <Finance
            snapshot={{ ...snapshot, finance: finance || snapshot.finance }}
            busy={busy}
            onPay={(ids) => void payCommissions(ids)}
            onWithdraw={(amount, reason) => void withdrawFunds(amount, reason)}
            onFilter={(type) => void loadFinance({ type: type || undefined })}
          />
        );
      case 'stats':
        return (
          <Stats
            report={report}
            employees={statsEmployees}
            period={period}
            from={from}
            to={to}
            busy={busy}
            onPeriod={(next, nextFrom, nextTo) => void setPeriod(next, nextFrom, nextTo)}
          />
        );
      case 'settings':
        return <Settings snapshot={snapshot} busy={busy} canEditSettings={permissions.edit_settings === true} canEditCommission={permissions.configure_commissions === true} />;
      case 'contract':
        if (!contract) return <Loading />;
        return (
          <div className="vx-page">
            <div className="ns-toolbar">
              <button className="ns-button ns-button-sm ns-button-ghost" onClick={() => go('overview')}><ArrowLeft className="ns-icon" /> {t('ui.back')}</button>
              <div className="vx-inline">
                <StatusTag domain="contract" status={contract.status} />
                {contract.status === 'pending_signature' && contract.canSign && (
                  <button className="ns-button ns-button-primary" disabled={busy} onClick={() => void signDealerContract(contract.id)}>{t('contract.sign')}</button>
                )}
              </div>
            </div>
            <ContractDocument contract={contract} showCommission={permissions.view_finance === true} />
          </div>
        );
      default:
        return (
          <Overview
            snapshot={snapshot}
            onGo={(next) => {
              if (next === 'inventory') void loadInventory();
              go(next);
            }}
            onOpenNegotiation={openNegotiation}
            onOpenContract={(id) => void openDealerContract(id)}
          />
        );
    }
  };

  const activeNav = ['inventoryDetail'].includes(section) ? 'inventory' : ['employeeDetail'].includes(section) ? 'employees' : ['contract'].includes(section) ? 'overview' : section;

  return (
    <Shell
      brand={config.brand}
      variant="workspace"
      subtitleKey="ui.business"
      title={t(SECTION_TITLES[section] || 'dealer.title_overview')}
      description={t('dealer.header_subtitle', { dealer: dealerSummary.name, role: t(`role.${snapshot.me.role}`), balance: money(finance?.balance ?? dealerSummary.balance) })}
      actions={
        <>
          <StatusTag domain="dealer" status={dealerSummary.status} />
          <button className="ns-button ns-button-sm" onClick={() => { resetDealer(); session.set({ view: 'player' }); }}>{t('ui.back_to_player')}</button>
        </>
      }
      nav={NAV}
      active={activeNav}
      onNav={(next) => {
        if (next === 'inventory') void loadInventory();
        if (next === 'stats') void loadStats();
        if (next === 'finance') void loadFinance();
        go(next);
      }}
      helpEnabled={config.help.enabled}
      onHelp={openHelp}
    >
      {salePrefill !== null && section === 'sales' && <SalePrefill inventoryId={salePrefill} onDone={() => setSalePrefill(null)} />}
      {body()}
    </Shell>
  );
}

/** Selects the requested inventory item in the sale form once and clears the prefill. */
function SalePrefill({ inventoryId, onDone }: { inventoryId: number; onDone: () => void }) {
  useEffect(() => {
    const select = document.querySelector<HTMLButtonElement>(`[data-sale-item="${inventoryId}"]`);
    if (select) select.click();
    else showKey('dealer.select_item_in_list', 'info');
    onDone();
  }, [inventoryId]);
  return null;
}

export type { DealerSnapshot };
