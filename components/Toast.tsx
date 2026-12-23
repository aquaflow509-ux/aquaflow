'use client';
import { createContext, useCallback, useContext, useState } from 'react';
const Context = createContext<(msg: string, bad?: boolean) => void>(() => {});
export const useToast = () => useContext(Context);
export function ToastProvider({ children }: { children: React.ReactNode }) {
  const [t, setT] = useState<{ msg: string; bad?: boolean } | null>(null);
  const show = useCallback((msg: string, bad?: boolean) => { setT({ msg, bad }); setTimeout(() => setT(null), 5000); }, []);
  return <Context.Provider value={show}>{children}
    {t && <div role="status" className={`fixed bottom-4 right-4 z-50 max-w-sm rounded-lg px-4 py-3 text-sm text-white shadow-lg ${t.bad ? 'bg-red-600' : 'bg-emerald-600'}`}>{t.msg}</div>}
  </Context.Provider>;
}
