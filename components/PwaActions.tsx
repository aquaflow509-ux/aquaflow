'use client';

import { useEffect, useState } from 'react';
import { Download, RotateCcw } from 'lucide-react';

type InstallPrompt = Event & {
  prompt: () => Promise<void>;
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>;
};

export default function PwaActions({ compact = false }: { compact?: boolean }) {
  const [prompt, setPrompt] = useState<InstallPrompt>();
  const [installed, setInstalled] = useState(false);
  const [resetting, setResetting] = useState(false);

  useEffect(() => {
    setInstalled(window.matchMedia('(display-mode: standalone)').matches);
    const ready = (event: Event) => {
      event.preventDefault();
      setPrompt(event as InstallPrompt);
    };
    const changed = () => setInstalled(true);
    window.addEventListener('beforeinstallprompt', ready);
    window.addEventListener('appinstalled', changed);
    return () => {
      window.removeEventListener('beforeinstallprompt', ready);
      window.removeEventListener('appinstalled', changed);
    };
  }, []);

  async function install() {
    if (!prompt) return;
    await prompt.prompt();
    const choice = await prompt.userChoice;
    if (choice.outcome === 'accepted') setInstalled(true);
    setPrompt(undefined);
  }

  async function resetApp() {
    if (!window.confirm('Reset AquaFlow on this device? This clears local app data and sign-in state, but does not delete database records.')) return;
    setResetting(true);
    localStorage.clear();
    sessionStorage.clear();
    if ('caches' in window) {
      for (const key of await caches.keys()) await caches.delete(key);
    }
    if ('serviceWorker' in navigator) {
      for (const registration of await navigator.serviceWorker.getRegistrations()) {
        await registration.unregister();
      }
    }
    window.location.replace('/login');
  }

  return <div className={compact ? 'flex items-center gap-1' : 'flex flex-wrap justify-center gap-2'}>
    {prompt && !installed && <button type="button" className={compact ? 'btn-light' : 'water-action'} onClick={install}>
      <Download size={compact ? 15 : 17} /> Install app
    </button>}
    <button type="button" className={compact ? 'btn-light' : 'water-action'} disabled={resetting} onClick={resetApp}>
      <RotateCcw size={compact ? 15 : 17} /> {resetting ? 'Resetting...' : 'Reset app'}
    </button>
  </div>;
}
