import { useEffect } from 'react';

/** Subscribes to a NUI message action; the handler runs only while the component is mounted. */
export function useNuiEvent<T>(action: string, handler: (data: T) => void): void {
  useEffect(() => {
    const listener = (event: MessageEvent<{ action?: string; data?: T }>) => {
      if (event.data?.action === action) handler(event.data.data as T);
    };
    window.addEventListener('message', listener);
    return () => window.removeEventListener('message', listener);
  }, [action, handler]);
}
