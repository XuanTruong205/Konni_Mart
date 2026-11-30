import { useEffect } from 'react';

/** Refresh visible, connected screens every 5s and on focus/online/tab return. */
export function useVisibleRefresh(active: boolean, refresh: (signal: AbortSignal) => Promise<void>) {
  useEffect(() => {
    if (!active) return;
    const controller = new AbortController();
    let pending = false;
    async function run() {
      if (pending || document.hidden || !navigator.onLine) return;
      pending = true;
      try {
        await refresh(controller.signal);
      } finally {
        pending = false;
      }
    }
    const timer = window.setInterval(run, 5000);
    window.addEventListener('focus', run);
    window.addEventListener('online', run);
    document.addEventListener('visibilitychange', run);
    return () => {
      controller.abort();
      window.clearInterval(timer);
      window.removeEventListener('focus', run);
      window.removeEventListener('online', run);
      document.removeEventListener('visibilitychange', run);
    };
  }, [active, refresh]);
}
