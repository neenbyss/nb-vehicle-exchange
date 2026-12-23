import { session } from '@/stores/session';
import { resetPlayer } from '@/stores/player';
import { resetDealer } from '@/stores/dealer';
import { resetAdmin } from '@/stores/admin';
import { resetCreator } from '@/stores/creator';
import type { View } from '@/types/api';

const VIEWS: { id: View; labelKey: string }[] = [
  { id: 'player', labelKey: 'preview.player' },
  { id: 'dealer', labelKey: 'dealer.title_overview' },
  { id: 'admin', labelKey: 'admin.title_overview' },
  { id: 'creator', labelKey: 'creator.title' },
];

/** Browser-only switcher; removed from the release build because inGame is true in the game. */
export function PreviewSwitch() {
  const switchTo = (view: View) => {
    resetPlayer();
    resetDealer();
    resetAdmin();
    resetCreator();
    session.set({ view, context: null, open: true, version: session.get().version + 1 });
  };
  return (
    <div className="preview-switch" role="group" aria-label="preview">
      {VIEWS.map((entry) => (
        <button key={entry.id} onClick={() => switchTo(entry.id)}>
          {entry.id}
        </button>
      ))}
    </div>
  );
}
