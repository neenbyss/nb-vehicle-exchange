import { useCallback, useState } from 'react';
import { call, showError } from '@/stores/session';
import type { Person } from '@/types/api';

/** Connected characters for the person pickers, refreshed every time a list opens. */
export function usePeople(): [Person[], () => void] {
  const [people, setPeople] = useState<Person[]>([]);
  const refresh = useCallback(() => {
    call<{ players: Person[] }>('adminPlayers').then((result) => setPeople(result.players)).catch(showError);
  }, []);
  return [people, refresh];
}
