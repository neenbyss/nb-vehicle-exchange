import { useEffect, type ComponentType } from 'react';
import { X } from 'lucide-react';
import { Tablet } from '@/components/Tablet';
import { t } from '@/services/i18n';
import { inGame } from '@/services/transport';
import { applyLocale, clearMessage, closeSession, closeTop, initialize, openView, session } from '@/stores/session';
import { player } from '@/stores/player';
import { dealer } from '@/stores/dealer';
import { admin } from '@/stores/admin';
import { creator, onPlacementResult } from '@/stores/creator';
import { contractSign, openSign } from '@/stores/contractSign';
import type { OpenContext, View } from '@/types/api';
import type { PageProps } from '@/types/page';
import { PlayerPage } from '@/pages/Player';
import { DealerPage } from '@/pages/Dealer';
import { AdminPage } from '@/pages/Admin';
import { CreatorPage } from '@/pages/Creator';
import { ContractSignPage } from '@/pages/ContractSign';
import { Dialogs } from '@/app/Dialogs';
import { PreviewSwitch } from '@/app/PreviewSwitch';
import { themeVars } from '@/app/theme';

const pages = {
  player: PlayerPage,
  dealer: DealerPage,
  admin: AdminPage,
  creator: CreatorPage,
  signContract: ContractSignPage,
} satisfies Record<string, ComponentType<PageProps>>;

interface NuiMessage {
  action?: string;
  data?: { view?: string; context?: OpenContext | null; locale?: string; messages?: Record<string, string> } & Record<string, unknown>;
}

const VIEWS = ['player', 'dealer', 'admin', 'creator', 'signContract'];

function receive(event: MessageEvent<NuiMessage | null>) {
  const { action, data } = event.data || {};
  if (action === 'open') {
    const view = VIEWS.includes(data?.view as View) ? (data!.view as View) : 'player';
    openView(view, (data?.context as OpenContext | null) ?? null);
  }
  if (action === 'close') closeSession();
  if (action === 'setLocale' && data?.locale && data?.messages) applyLocale(data.locale, data.messages);
  if (action === 'creator:placementResult') onPlacementResult((data || { ok: false }) as { ok: boolean; coords?: { x: number; y: number; z: number; heading?: number }; model?: string; error?: string });
  if (action === 'signContract') {
    // A physical contract item was used: open the sign panel with the contractId from the payload.
    openSign(typeof data === 'object' && data !== null && 'contractId' in data ? (data as { contractId: number }).contractId : 0);
  }
}

const VIEWS_LIST: string[] = ['player', 'dealer', 'admin', 'creator', 'signContract'];

function closeOnEscape(e: KeyboardEvent) {
  if (e.key !== 'Escape') return;
  if (creator.get().placing) return;
  if (contractSign.get().contract) {
    // Allow Escape to close the sign panel only if there's a contract
    contractSign.set({ contract: null, busy: false, signed: false, completed: false });
    closeTop();
    return;
  }
  e.preventDefault();
  closeTop();
}

export function App() {
  const config = session.use((s) => s.config);
  const open = session.use((s) => s.open);
  const view = session.use((s) => s.view);
  const message = session.use((s) => s.message);
  const tone = session.use((s) => s.messageTone);
  session.use((s) => s.localeVersion);
  const vehicleCount = player.use((s) => s.snapshot?.vehicles.length ?? 0);
  const dealerReady = dealer.use((s) => s.snapshot !== null);
  const adminReady = admin.use((s) => s.snapshot !== null);
  const creatorReady = creator.use((s) => s.data !== null);

  useEffect(() => {
    window.addEventListener('message', receive);
    void initialize();
    return () => window.removeEventListener('message', receive);
  }, []);

  useEffect(() => {
    window.addEventListener('keydown', closeOnEscape);
    return () => window.removeEventListener('keydown', closeOnEscape);
  }, []);

  useEffect(() => {
    if (message) {
      const id = setTimeout(() => clearMessage(), 5000);
      return () => clearTimeout(id);
    }
    return undefined;
  }, [message]);

  if (!config) return message ? <p role="alert">{t(message)}</p> : null;
  if (!open) {
    return (
      <div className="ns-root" style={themeVars(config.brand.colors)}>
        {!inGame && <PreviewSwitch />}
      </div>
    );
  }

  // The physical contract is a standalone sheet: no tablet frame around it.
  if (view === 'signContract') {
    return (
      <div className="ns-root" style={themeVars(config.brand.colors)}>
        <ContractSignPage config={config} />
        {message && (
          <div className="vx-toast" role="status" data-tone={tone}>
            <span>{t(message)}</span>
            <button onClick={clearMessage} aria-label={t('ui.close')}><X className="ns-icon" /></button>
          </div>
        )}
      </div>
    );
  }

  const Page = pages[view] || pages.player;
  const ready = view === 'player' ? vehicleCount >= 0 : view === 'dealer' ? dealerReady || true : view === 'admin' ? adminReady || true : creatorReady || true;
  void ready;

  return (
    <div className="ns-root" style={themeVars(config.brand.colors)}>
      <Tablet name={config.brand.name} onClose={closeTop}>
        <Page config={config} />
        {message && (
          <div className="vx-toast" role="status" data-tone={tone}>
            <span>{t(message)}</span>
            <button onClick={clearMessage} aria-label={t('ui.close')}><X className="ns-icon" /></button>
          </div>
        )}
        <Dialogs />
      </Tablet>
      {!inGame && <PreviewSwitch />}
    </div>
  );
}
