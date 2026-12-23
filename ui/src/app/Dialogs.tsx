import { Modal } from '@/components/Modal';
import { openExternal } from '@/services/transport';
import { t } from '@/services/i18n';
import { dismissModal, session } from '@/stores/session';

export function Dialogs() {
  const modal = session.use((s) => s.modal);
  const config = session.use((s) => s.config);
  if (!modal || !config) return null;

  if (modal === 'help') {
    return (
      <Modal title={t('ui.help_title')} closeLabel={t('ui.close')} onClose={dismissModal}>
        <p className="ns-muted">{t('ui.help_description')}</p>
        {config.help.url && openExternal && (
          <button className="ns-button ns-button-primary" onClick={() => openExternal?.(config.help.url)}>{t('ui.help_open')}</button>
        )}
      </Modal>
    );
  }
  return null;
}
