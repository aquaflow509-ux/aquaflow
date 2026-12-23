'use client';
import { useCallback, useEffect, useState } from 'react';
import Link from 'next/link';
import { useParams } from 'next/navigation';
import { modules } from '@/lib/modules';
import { useSession } from '@/components/Auth';
import { useToast } from '@/components/Toast';
import DataTable from '@/components/DataTable';
import FormModal from '@/components/FormModal';
import { db } from '@/lib/supabase';
import type { Action, Tab } from '@/lib/types';

export default function ModulePage() {
  const { module: slug } = useParams<{ module: string }>();
  const { can } = useSession();
  const mod = modules.find(m => m.slug === slug);
  const tabs = mod?.tabs.filter(t => can(t.perm)) ?? [];
  const [active, setActive] = useState(0);
  if (!mod || !tabs.length) return <p className="card">This page does not exist or you do not have access to it.</p>;
  const tab = tabs[Math.min(active, tabs.length - 1)];
  return <>
    <h1 className="text-2xl font-bold text-brand-900">{mod.title}</h1>
    <div className="flex gap-1 overflow-x-auto border-b border-slate-200">
      {tabs.map((t, i) => <button key={t.label} onClick={() => setActive(i)} className={`whitespace-nowrap px-4 py-2 text-sm ${t === tab ? 'border-b-2 border-blue-600 font-semibold text-blue-700' : 'text-slate-500'}`}>{t.label}</button>)}
    </div>
    <TabView key={mod.slug + tab.label} tab={tab} />
  </>;
}

function TabView({ tab }: { tab: Tab }) {
  const { can, company, userId } = useSession();
  const toast = useToast();
  const [rows, setRows] = useState<any[]>();
  const [open, setOpen] = useState<{ action: Action; row: any; requestId: string }>();

  const load = useCallback(async () => {
    let q = db.from(tab.table).select(tab.select || '*').match(tab.match || {});
    if (tab.order) q = q.order(tab.order, { ascending: ['name', 'full_name', 'registration', 'code'].includes(tab.order) });
    const { data, error } = await q.limit(1000);
    if (error) toast(error.message, true);
    setRows(data || []);
  }, [tab, toast]);
  useEffect(() => { load(); }, [load]);

  async function execute(action: Action, v: any, row: any, requestId: string): Promise<string | null> {
    const ctx = { company, userId, requestId, can, db };
    let res: { error: any };
    if (action.rpc) res = await db.rpc(action.rpc, action.args!(v, row, ctx));
    else if (action.insert) res = await db.from(action.insert).insert(action.values!(v, row, ctx));
    else if (action.update) {
      const match = Object.fromEntries((action.match || ['id']).map(k => [k, row[k]]));
      res = await db.from(action.update).update(action.values!(v, row, ctx)).match(match);
    } else res = await action.run!(v, row, ctx);
    if (res.error) return res.error.message;
    toast('Saved'); await load(); return null;
  }

  // One request id per opened form, so retrying after a network error cannot post twice.
  const start = (action: Action, row: any) => {
    if (action.run && !action.fields) return void execute(action, {}, row, '').then(m => m && toast(m, true));
    setOpen({ action, row, requestId: crypto.randomUUID() });
  };

  if (!rows) return <p className="text-slate-500">Loading…</p>;
  const actions = tab.actions?.filter(a => can(a.perm));
  return <>
    {tab.create && can(tab.create.perm) && <button className="btn" onClick={() => start(tab.create!, null)}>+ {tab.create.label}</button>}
    <DataTable rows={rows} columns={tab.columns} currency={company.currency} actions={actions?.length ? row =>
      actions.filter(a => !a.show || a.show(row)).map(a => a.href
        ? <Link key={a.label} href={a.href(row)} className="btn-light ml-1">{a.label}</Link>
        : <button key={a.label} className="btn-light ml-1" onClick={() => start(a, row)}>{a.label}</button>) : undefined} />
    {open && <FormModal heading={open.action.label} fields={open.action.fields || []} confirm={open.action.confirm} companyId={company.id}
      defaults={open.row && open.action.defaults ? open.action.defaults(open.row) : undefined} onClose={() => setOpen(undefined)}
      onSubmit={v => execute(open.action, v, open.row, open.requestId)} />}
  </>;
}
