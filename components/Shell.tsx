'use client';
import { useState } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { LayoutDashboard, Factory, Package, Boxes, Receipt, Users, Truck, Car, Wallet, Landmark, IdCard, ShieldCheck, BarChart3, Settings, ShoppingCart, Menu, LogOut, KeyRound } from 'lucide-react';
import { useSession } from './Auth';
import { modules } from '@/lib/modules';
import { db } from '@/lib/supabase';
import { Wave } from './Drop';
import PwaActions from './PwaActions';
import Brand from './Brand';

const icons: Record<string, any> = { Factory, Package, Boxes, Receipt, Users, Truck, Car, Wallet, Landmark, IdCard, ShieldCheck };

export default function Shell({ children }: { children: React.ReactNode }) {
  const { company, profile, can } = useSession();
  const path = usePathname();
  const [collapsed, setCollapsed] = useState(false);
  const [open, setOpen] = useState(false);
  const links = [
    ['/', 'Dashboard', LayoutDashboard, true], ['/pos', 'Sales Desk', ShoppingCart, can('sales.create')],
    ...modules.map(m => ['/' + m.slug, m.title, icons[m.icon], m.tabs.some(t => can(t.perm))]),
    ['/reports', 'Reports', BarChart3, true], ['/roles', 'Roles', KeyRound, can('users.manage')], ['/settings', 'Settings', Settings, can('settings.manage')],
  ] as [string, string, any, boolean][];
  return <div className="flex min-h-screen">
    {open && <div className="fixed inset-0 z-20 bg-slate-900/40 lg:hidden" onClick={() => setOpen(false)} />}
    <aside className={`no-print fixed z-30 flex h-full flex-col bg-gradient-to-b from-sky-700 to-teal-700 text-white transition-all lg:sticky lg:top-0 lg:h-screen lg:translate-x-0 ${open ? 'translate-x-0' : '-translate-x-full'} ${collapsed ? 'w-16' : 'w-60'}`}>
      <div className="flex items-center gap-2 border-b border-white/10 p-4">
        {company.logo_url && <img src={company.logo_url} alt="" className="h-8 w-8 rounded bg-white object-contain" />}
        {!collapsed && <div className="min-w-0"><Brand compact light /><span className="block truncate text-xs text-sky-100">{company.name}</span></div>}
      </div>
      <nav className="flex-1 overflow-y-auto p-2">
        {links.filter(l => l[3]).map(([href, label, Icon]) => <Link key={href} href={href} title={label} onClick={() => setOpen(false)}
          className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm ${path === href ? 'bg-white font-semibold text-sky-800' : 'hover:bg-white/10'}`}>
          <Icon size={18} className="shrink-0" />{!collapsed && label}</Link>)}
      </nav>
      <Wave className="h-10 shrink-0" />
      <button className="hidden p-3 text-xs hover:bg-white/10 lg:block" onClick={() => setCollapsed(!collapsed)}>{collapsed ? '»' : '« Collapse'}</button>
    </aside>
    <div className="min-w-0 flex-1">
      <header className="no-print flex items-center justify-between border-b border-slate-200 bg-white px-4 py-3">
        <button className="lg:hidden" onClick={() => setOpen(true)} aria-label="Open menu"><Menu /></button>
        <span className="ml-auto mr-3 text-sm">{profile.full_name} · <span className="text-slate-500">{profile.roles?.name}</span></span>
        <PwaActions compact />
        <button className="btn-light" onClick={() => db.auth.signOut()}><LogOut size={16} /> Sign out</button>
      </header>
      <main className="mx-auto max-w-7xl space-y-4 p-4">{children}</main>
    </div>
  </div>;
}
