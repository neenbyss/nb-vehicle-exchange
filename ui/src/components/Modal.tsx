import { useEffect, useRef, type ReactNode } from 'react';
import { X } from 'lucide-react';

const FOCUSABLE = 'button:not(:disabled),input:not(:disabled),textarea:not(:disabled),select:not(:disabled),a[href]';

interface ModalProps {
  title: string;
  children: ReactNode;
  onClose: () => void;
  busy?: boolean;
  closeLabel: string;
  wide?: boolean;
}

export function Modal({ title, children, onClose, busy, closeLabel, wide }: ModalProps) {
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const previous = document.activeElement as HTMLElement;
    ref.current?.focus();
    const trapTab = (e: KeyboardEvent) => {
      if (e.key !== 'Tab') return;
      const elements = [...ref.current!.querySelectorAll<HTMLElement>(FOCUSABLE)];
      const first = elements[0];
      const last = elements.at(-1);
      const active = document.activeElement;
      if (!first) {
        e.preventDefault();
        ref.current?.focus();
      } else if (e.shiftKey && (active === first || active === ref.current)) {
        e.preventDefault();
        last?.focus();
      } else if (!e.shiftKey && (active === last || active === ref.current)) {
        e.preventDefault();
        first.focus();
      }
    };
    window.addEventListener('keydown', trapTab);
    return () => {
      window.removeEventListener('keydown', trapTab);
      queueMicrotask(() => {
        if (previous?.isConnected) previous.focus();
      });
    };
  }, []);

  return (
    <div className="ns-dialog-layer">
      <div className={`ns-dialog${wide ? ' ns-dialog-wide' : ''}`} ref={ref} role="dialog" aria-modal="true" aria-labelledby="modal-title" aria-busy={busy} tabIndex={-1}>
        <header className="ns-dialog-heading">
          <h2 id="modal-title">{title}</h2>
          <button className="ns-icon-button" disabled={busy} onClick={onClose} aria-label={closeLabel}>
            <X className="ns-icon" />
          </button>
        </header>
        <div className="ns-dialog-content">{children}</div>
      </div>
    </div>
  );
}
