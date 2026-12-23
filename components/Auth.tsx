'use client';
import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { db } from '@/lib/supabase';
import Brand, { NexusBrand } from './Brand';

type Session = { userId: string; profile: any; company: any; can: (p: string) => boolean; reload: () => Promise<void> };
const Context = createContext<Session | null>(null);
export const useSession = () => useContext(Context)!;

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const [state, setState] = useState<Omit<Session, 'can' | 'reload'> & { perms: Set<string> }>();
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    const { data: { user } } = await db.auth.getUser();
    if (!user) return router.replace('/login');
    const { data: profile, error } = await db.from('profiles').select('*,roles(name)').eq('user_id', user.id).maybeSingle();
    if (error || !profile || !profile.active) return setError(error?.message || 'Your account has not been given access. Ask the owner.');
    const [c, p] = await Promise.all([
      db.from('companies').select('*').eq('id', profile.company_id).single(),
      db.from('role_permissions').select('permission').eq('role_id', profile.role_id),
    ]);
    if (c.error || p.error) return setError((c.error || p.error)!.message);
    setState({ userId: user.id, profile, company: c.data, perms: new Set(p.data.map((x: any) => x.permission)) });
  }, [router]);

  useEffect(() => {
    load();
    const { data } = db.auth.onAuthStateChange((e: string) => { if (e === 'SIGNED_OUT') router.replace('/login'); });
    return () => data.subscription.unsubscribe();
  }, [load, router]);

  if (error) return <div className="p-8"><p className="mb-4 text-red-700">{error}</p><button className="btn" onClick={() => db.auth.signOut()}>Sign out</button></div>;
  if (!state) return <div className="flex min-h-screen flex-col items-center justify-center gap-6 bg-sky-50">
    <Brand />
    <p className="text-sm text-slate-500">Opening your workspace…</p>
    <NexusBrand />
  </div>;
  return <Context.Provider value={{ ...state, can: p => !p || state.perms.has(p), reload: load }}>{children}</Context.Provider>;
}
