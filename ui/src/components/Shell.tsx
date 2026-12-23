import type { ComponentType, ReactNode } from 'react';
import {
  Activity, BadgeDollarSign, CarFront, ChartColumn, CircleDollarSign, CircleHelp, FileSignature, FileText, Gavel,
  Handshake, History, LayoutDashboard, Layers, MapPin, Percent, ReceiptText, ScrollText, Search, Settings, Shield,
  ShieldCheck, Store, Upload, Users, Wallet, Wrench,
} from 'lucide-react';
import { t } from '@/services/i18n';
import type { Brand } from '@/types/api';

const ICONS: Record<string, ComponentType<{ className?: string }>> = {
  Activity,
  BadgeDollarSign,
  CarFront,
  ChartColumn,
  CircleDollarSign,
  CircleHelp,
  FileSignature,
  FileText,
  Gavel,
  Handshake,
  History,
  Layers,
  LayoutDashboard,
  MapPin,
  Percent,
  ReceiptText,
  ScrollText,
  Search,
  Settings,
  Shield,
  ShieldCheck,
  Store,
  Upload,
  Users,
  Wallet,
  Wrench,
};

export interface NavItem {
  id: string;
  labelKey: string;
  icon: keyof typeof ICONS;
  badge?: number;
}

/** Entry into another panel (business, administration), kept apart from the sections of this one. */
export interface PanelLink {
  id: string;
  labelKey: string;
  icon: keyof typeof ICONS;
  onOpen: () => void;
}

interface ShellProps {
  brand: Brand;
  subtitleKey?: string;
  title: string;
  description?: string;
  actions?: ReactNode;
  nav: NavItem[];
  active: string;
  onNav: (id: string) => void;
  onHelp?: () => void;
  helpEnabled?: boolean;
  variant?: 'player' | 'workspace';
  children: ReactNode;
  context?: ReactNode;
  panels?: PanelLink[];
}

export function BrandMark({ brand }: { brand: Brand }) {
  const Icon = ICONS[brand.icon] || Layers;
  return (
    <span className="ns-emblem">
      {brand.logo ? <img src={brand.logo} alt="" /> : <Icon className="ns-icon" />}
    </span>
  );
}

export function BrandName({ brand }: { brand: Brand }) {
  return (
    <div className="ns-player-brand">
      <BrandMark brand={brand} />
      <h1>{brand.name}</h1>
    </div>
  );
}

export function Shell({ brand, subtitleKey, title, description, actions, nav, active, onNav, onHelp, helpEnabled, variant = 'workspace', children, context, panels }: ShellProps) {
  const sidebar = (
    <aside className="ns-sidebar">
      {variant === 'workspace' && (
        <div className="ns-admin-brand">
          <BrandName brand={brand} />
          {subtitleKey && <p>{t(subtitleKey)}</p>}
        </div>
      )}
      {variant === 'player' && <span className="ns-nav-label">{t('ui.sections')}</span>}
      <nav className="ns-nav-scroll" aria-label={t('ui.sections')}>
        {nav.map((item) => {
          const Icon = ICONS[item.icon] || Layers;
          return (
            <button key={item.id} className="ns-nav" aria-current={active === item.id ? 'page' : undefined} onClick={() => onNav(item.id)}>
              <Icon className="ns-icon" />
              <span>{t(item.labelKey)}</span>
              {item.badge ? <em className="ns-nav-badge">{item.badge}</em> : null}
            </button>
          );
        })}
        {helpEnabled && onHelp && (
          <button className="ns-nav" onClick={onHelp}>
            <CircleHelp className="ns-icon" />
            <span>{t('ui.help')}</span>
          </button>
        )}
      </nav>
      {panels && panels.length > 0 && (
        <nav className="vx-panel-links" aria-label={t('ui.other_panels')}>
          <span className="ns-nav-label">{t('ui.other_panels')}</span>
          {panels.map((panel) => {
            const Icon = ICONS[panel.icon] || Layers;
            return (
              <button key={panel.id} className="ns-nav" onClick={panel.onOpen}>
                <Icon className="ns-icon" />
                <span>{t(panel.labelKey)}</span>
              </button>
            );
          })}
        </nav>
      )}
      <div className="ns-signature">
        {brand.name}
        {brand.accentName ? <span>{brand.accentName}</span> : null}
      </div>
    </aside>
  );

  if (variant === 'player') {
    return (
      <div className="ns-player">
        <header className="ns-player-header">
          <BrandName brand={brand} />
          <div className="ns-player-context">{context}</div>
        </header>
        <div className="ns-player-layout">
          {sidebar}
          <div className="ns-player-content">{children}</div>
        </div>
      </div>
    );
  }

  return (
    <div className="ns-admin">
      {sidebar}
      <div className="ns-admin-workspace">
        <header className="ns-admin-header">
          <div>
            <h2>{title}</h2>
            {description && <p>{description}</p>}
          </div>
          {actions && <div className="ns-actions">{actions}</div>}
        </header>
        <div className="ns-admin-content">{children}</div>
      </div>
    </div>
  );
}
