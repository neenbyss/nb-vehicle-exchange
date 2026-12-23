import { useEffect, useState } from 'react';
import { t } from '@/services/i18n';
import { money } from '@/lib/format';
import { EmptyState, Loading } from '@/components/Primitives';
import { Shell, type NavItem } from '@/components/Shell';
import { session } from '@/stores/session';
import {
  acceptOffer, approveNegotiation, autoBuyQuote, autoBuyVehicle, buyFromCatalog, cancelNegotiation, counterOffer, createOffer,
  loadPlayerSnapshot, openCatalog, openCatalogItem, openContract, openNegotiation, openVehicle, player, rejectOffer,
  requestAttention, requestConsignmentEnd, setScreen, signContract, syncVehicles,
} from '@/stores/player';
import { openHelp } from '@/stores/session';
import { call } from '@/stores/session';
import type { PageProps } from '@/types/page';
import type { HistoryData } from '@/types/api';
import { Home } from '@/pages/Player/sections/Home';
import { VehicleDetail, Vehicles } from '@/pages/Player/sections/Vehicles';
import { NegotiationDetail, Negotiations } from '@/pages/Player/sections/Negotiations';
import { ContractDetail, Contracts } from '@/pages/Player/sections/Contracts';
import { generateContractItem } from '@/stores/contractSign';
import { Catalog, CatalogItemView, Dealers, Sell } from '@/pages/Player/sections/Dealers';
import { HistoryView } from '@/pages/Player/sections/History';

const SCREEN_NAV: Record<string, string> = {
  home: 'home', vehicles: 'vehicles', vehicle: 'vehicles', negotiations: 'negotiations', negotiation: 'negotiations',
  contracts: 'contracts', contract: 'contracts', dealers: 'dealers', catalog: 'dealers', catalogItem: 'dealers',
  sell: 'home', history: 'history',
};

export function PlayerPage({ config }: PageProps) {
  const snapshot = player.use((s) => s.snapshot);
  const loading = player.use((s) => s.loading);
  const screen = player.use((s) => s.screen);
  const selectedVehicle = player.use((s) => s.selectedVehicle);
  const history = player.use((s) => s.history);
  const negotiation = player.use((s) => s.negotiation);
  const contract = player.use((s) => s.contract);
  const catalog = player.use((s) => s.catalog);
  const catalogItem = player.use((s) => s.catalogItem);
  const quote = player.use((s) => s.quote);
  const busy = player.use((s) => s.busy);
  const context = session.use((s) => s.context);
  const version = session.use((s) => s.version);

  const [catalogFilters, setCatalogFilters] = useState({ search: '', sort: 'newest', category: '' });
  const [sellVehicleId, setSellVehicleId] = useState<number | null>(null);
  const [sellTarget, setSellTarget] = useState<{ src?: number; name?: string }>({});
  const [autoDealerId, setAutoDealerId] = useState<number | null>(null);
  const [lookup, setLookup] = useState<HistoryData | null>(null);
  const [lookupError, setLookupError] = useState('');
  const [localBusy, setLocalBusy] = useState(false);

  useEffect(() => {
    void loadPlayerSnapshot();
  }, [version]);

  useEffect(() => {
    if (!context) return;
    if (context.screen === 'sell') {
      setSellTarget({ src: context.targetSrc, name: context.targetName });
      setScreen('sell');
    }
    if (context.screen === 'catalog' && context.dealerId) void openCatalog(context.dealerId, catalogFilters);
    if (context.screen === 'catalogItem' && context.dealerId && context.inventoryId) void openCatalogItem(context.dealerId, context.inventoryId);
  }, [context]);

  const refreshHistory = async (vehicleId: number) => {
    setLocalBusy(true);
    try {
      const fresh = await call<HistoryData>('getHistory', { vehicleId });
      player.set({ history: fresh });
    } catch {
      /* keep the previous history */
    } finally {
      setLocalBusy(false);
    }
  };

  const lookupPlate = async (plate: string) => {
    setLocalBusy(true);
    setLookupError('');
    try {
      const result = await call<HistoryData>('publicVehicleLookup', { plate });
      setLookup(result);
    } catch (error) {
      setLookup(null);
      setLookupError((error as Error).message || 'unknown');
    } finally {
      setLocalBusy(false);
    }
  };

  if (!snapshot) {
    return (
      <div className="ns-player">
        <div className="ns-player-content">{loading ? <Loading /> : <EmptyState titleKey="errors.invalid_player" />}</div>
      </div>
    );
  }

  const awaitingCount = snapshot.negotiations.filter((item) => item.awaitingMe).length;
  const pendingContracts = snapshot.contracts.filter((item) => item.status === 'pending_signature').length;
  const nav: NavItem[] = [
    { id: 'home', labelKey: 'nav.home', icon: 'LayoutDashboard' },
    { id: 'vehicles', labelKey: 'nav.vehicles', icon: 'CarFront' },
    { id: 'negotiations', labelKey: 'nav.negotiations', icon: 'Handshake', badge: awaitingCount || undefined },
    { id: 'contracts', labelKey: 'nav.contracts', icon: 'FileSignature', badge: pendingContracts || undefined },
    { id: 'dealers', labelKey: 'nav.dealers', icon: 'Store' },
    { id: 'history', labelKey: 'nav.history', icon: 'History' },
  ];
  if (snapshot.permissions.admin) nav.push({ id: 'admin', labelKey: 'nav.admin_panel', icon: 'ShieldCheck' });

  const onNav = (id: string) => {
    if (id === 'admin') {
      session.set({ view: 'admin' });
      return;
    }
    if (id === 'dealers') {
      setCatalogFilters({ search: '', sort: 'newest', category: '' });
    }
    setScreen(id);
  };

  const startSell = (vehicleId: number) => {
    setSellVehicleId(vehicleId);
    setAutoDealerId(null);
    setScreen('sell');
  };

  const headerContext = (
    <>
      <span>{snapshot.profile.name}</span>
      <div className="vx-wallet">
        <span>{t('wallet.bank')} <b>{money(snapshot.wallet.bank)}</b></span>
        <span>{t('wallet.cash')} <b>{money(snapshot.wallet.cash)}</b></span>
      </div>
    </>
  );

  const body = () => {
    switch (screen) {
      case 'vehicles':
        return <Vehicles vehicles={snapshot.vehicles} onOpen={(id) => void openVehicle(id)} onSell={(vehicle) => startSell(vehicle.id)} onSync={() => void syncVehicles()} busy={busy} />;
      case 'vehicle':
        return (
          <VehicleDetail
            vehicle={selectedVehicle}
            history={history}
            loading={false}
            busy={busy || localBusy}
            onBack={() => setScreen('vehicles')}
            onSell={(vehicle) => startSell(vehicle.id)}
            onEndConsignment={(inventoryId) => void requestConsignmentEnd(inventoryId, 'owner_request')}
            onRefreshHistory={(vehicleId) => void refreshHistory(vehicleId)}
          />
        );
      case 'negotiations':
        return (
          <Negotiations
            negotiations={snapshot.negotiations}
            contracts={snapshot.contracts}
            onOpen={(id) => void openNegotiation(id)}
            onOpenContract={(id) => void openContract(id)}
          />
        );
      case 'negotiation':
        if (!negotiation) return <Loading />;
        return (
          <NegotiationDetail
            negotiation={negotiation}
            busy={busy}
            onBack={() => setScreen('negotiations')}
            onCounter={(amount, note) => void counterOffer(negotiation.id, amount, note)}
            onAccept={() => void acceptOffer(negotiation.id)}
            onReject={() => void rejectOffer(negotiation.id)}
            onCancel={() => void cancelNegotiation(negotiation.id)}
            onApprove={() => void approveNegotiation(negotiation.id)}
            onOpenContract={(id) => void openContract(id)}
            onGenerate={() => void generateContractItem(negotiation.contractId as number)}
          />
        );
      case 'contracts':
        return <Contracts contracts={snapshot.contracts} onOpen={(id) => void openContract(id)} />;
      case 'contract':
        if (!contract) return <Loading />;
        return <ContractDetail contract={contract} busy={busy} canSign={contract.canSign === true} onBack={() => setScreen('contracts')} onSign={() => void signContract(contract.id)} />;
      case 'dealers':
        return <Dealers dealers={snapshot.dealers} onOpen={(dealerId) => void openCatalog(dealerId, catalogFilters)} />;
      case 'catalog':
        if (!catalog) return <Loading />;
        return (
          <Catalog
            catalog={catalog}
            filters={catalogFilters}
            busy={busy}
            onFilters={(patch) => {
              const next = { ...catalogFilters, ...patch };
              setCatalogFilters(next);
              void openCatalog(catalog.dealer.id, next);
            }}
            onBack={() => setScreen('dealers')}
            onOpenItem={(dealerId, inventoryId) => void openCatalogItem(dealerId, inventoryId)}
            onAttention={(dealerId) => void requestAttention(dealerId)}
            onAutoBuy={(dealerId) => {
              setScreen('sell');
              setAutoDealerId(dealerId);
            }}
          />
        );
      case 'catalogItem':
        if (!catalogItem) return <Loading />;
        return (
          <CatalogItemView
            item={catalogItem}
            busy={busy}
            onBack={() => void openCatalog(catalogItem.dealerId, catalogFilters)}
            onBuy={(dealerId, inventoryId) => void buyFromCatalog(dealerId, inventoryId)}
            onAttention={(dealerId) => void requestAttention(dealerId)}
          />
        );
      case 'sell':
        return (
          <Sell
            dealers={snapshot.dealers}
            vehicles={snapshot.vehicles.map((vehicle) => ({
              id: vehicle.id, label: vehicle.modelLabel || vehicle.model, plate: vehicle.plate, photo: vehicle.photo,
              canSell: vehicle.canSell === true, blocked: vehicle.sellBlockedReason, estimate: vehicle.valuation?.value,
            }))}
            nearby={snapshot.nearby}
            selectedVehicleId={sellVehicleId}
            targetSrc={sellTarget.src}
            targetName={sellTarget.name}
            autoBuyDealerId={autoDealerId}
            quote={quote}
            paymentMethods={snapshot.config.paymentMethods}
            busy={busy}
            onSelectVehicle={setSellVehicleId}
            onCreateOffer={(payload) => void createOffer(payload).then((ok) => ok && setScreen('negotiations'))}
            onSelectDealer={(dealerId) => {
              setAutoDealerId(dealerId);
              player.set({ quote: null });
            }}
            onQuote={(vehicleId, dealerId) => void autoBuyQuote(vehicleId, dealerId)}
            onAutoBuy={(vehicleId, dealerId) => void autoBuyVehicle(vehicleId, dealerId)}
          />
        );
      case 'history':
        return (
          <HistoryView
            contracts={snapshot.contracts}
            lookup={lookup}
            lookupError={lookupError}
            busy={busy || localBusy}
            onLookup={(plate) => void lookupPlate(plate)}
            onOpenContract={(id) => void openContract(id)}
          />
        );
      default:
        return (
          <Home
            snapshot={snapshot}
            onOpenVehicle={(id) => void openVehicle(id)}
            onOpenNegotiation={(id) => void openNegotiation(id)}
            onOpenContract={(id) => void openContract(id)}
            onNav={(next) => {
              if (next === 'sell') {
                setSellVehicleId(null);
                setAutoDealerId(null);
              }
              setScreen(next);
            }}
            onOpenDealerPanel={(dealerId) => session.set({ view: 'dealer', context: { dealerId }, version: session.get().version + 1 })}
          />
        );
    }
  };

  return (
    <Shell
      brand={config.brand}
      variant="player"
      nav={nav}
      active={SCREEN_NAV[screen] || 'home'}
      onNav={onNav}
      helpEnabled={config.help.enabled}
      onHelp={openHelp}
      title=""
      context={headerContext}
    >
      {body()}
    </Shell>
  );
}
