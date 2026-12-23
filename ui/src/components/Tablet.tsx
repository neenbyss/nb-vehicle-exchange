import { useEffect, useState, type ReactNode } from 'react';
import { BatteryFull, Wifi, X } from 'lucide-react';
import { formatDate, t } from '@/services/i18n';

const CLOCK_REFRESH_MS = 30000;

interface TabletProps {
  children: ReactNode;
  onClose: () => void;
  name: string;
}

export function Tablet({ children, onClose, name }: TabletProps) {
  const [time, setTime] = useState(new Date());
  useEffect(() => {
    const id = setInterval(() => setTime(new Date()), CLOCK_REFRESH_MS);
    return () => clearInterval(id);
  }, []);

  return (
    <div className="ns-overlay">
      <section className="ns-device" aria-label="neenOS">
        <header className="ns-status">
          <div className="ns-status-group">
            <strong>{formatDate(time, { hour: '2-digit', minute: '2-digit', hour12: false })}</strong>
            <span>neenOS</span>
            <span className="ns-status-app">/ {name}</span>
          </div>
          <span className="ns-camera" aria-hidden="true" />
          <div className="ns-status-group">
            <Wifi className="ns-icon ns-wifi" aria-hidden="true" />
            <BatteryFull className="ns-icon ns-battery" aria-hidden="true" />
            <button className="ns-os-close" onClick={onClose} aria-label={t('ui.close')}>
              <X className="ns-icon" />
            </button>
          </div>
        </header>
        <main className="ns-screen">{children}</main>
        <footer className="ns-home">
          <button onClick={onClose} aria-label={t('ui.close')} />
        </footer>
      </section>
    </div>
  );
}
