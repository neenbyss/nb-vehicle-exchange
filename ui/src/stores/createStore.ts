import { useSyncExternalStore } from 'react';

type Listener = () => void;
type Update<T> = Partial<T> | ((state: T) => Partial<T>);

export interface Store<T extends object> {
  get: () => T;
  set: (update: Update<T>) => void;
  subscribe: (listener: Listener) => () => void;
  use: <S>(selector: (state: T) => S) => S;
}

const isUpdater = <T>(update: Update<T>): update is (state: T) => Partial<T> => typeof update === 'function';

export function createStore<T extends object>(initial: T): Store<T> {
  let state = initial;
  const listeners = new Set<Listener>();

  const get = (): T => state;

  const set = (update: Update<T>): void => {
    state = { ...state, ...(isUpdater(update) ? update(state) : update) };
    listeners.forEach((listener) => listener());
  };

  const subscribe = (listener: Listener): (() => void) => {
    listeners.add(listener);
    return () => {
      listeners.delete(listener);
    };
  };

  const use = <S>(selector: (state: T) => S): S => useSyncExternalStore(subscribe, () => selector(state));

  return { get, set, subscribe, use };
}
