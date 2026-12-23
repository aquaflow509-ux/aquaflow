'use client';
import { useCallback, useEffect, useState } from 'react';
import { db } from '@/lib/supabase';
import { useSession } from '@/components/Auth';
import { useToast } from '@/components/Toast';

export default function Roles() {
  const { can, company, reload } = useSession();
  const toast = useToast();
  const [d, setD] = useState<{ roles: any[]; perms: any[]; have: Set<string> }>();
  const load = useCallback(async () => {
    const [r, p, h] = await Promise.all([db.from('roles').select('*').order('name'), db.from('permissions').select('*').order('code'), db.from('role_permissions').select('*')]);
    setD({ roles: r.data || [], perms: p.data || [], have: new Set((h.data || []).map((x: any) => x.role_id + x.permission)) });
  }, []);
  useEffect(() => { load(); }, [load]);
  if (!can('users.manage')) return <p className="card">Only the owner can change permissions.</p>;
  if (!d) return <p>Loading…</p>;
  async function toggle(role_id: string, permission: string, on: boolean) {
    const { error } = on ? await db.from('role_permissions').insert({ company_id: company.id, role_id, permission })
      : await db.from('role_permissions').delete().match({ role_id, permission });
    if (error) toast(error.message, true);
    await load(); await reload();
  }
  return <>
    <h1 className="text-2xl font-bold text-brand-900">Roles and permissions</h1>
    <div className="card overflow-x-auto p-0"><table className="text-sm">
      <thead><tr><th className="p-2 text-left">Permission</th>{d.roles.map(r => <th key={r.id} className="p-2 text-xs">{r.name}</th>)}</tr></thead>
      <tbody>{d.perms.map(p => <tr key={p.code} className="border-t"><td className="p-2">{p.description}</td>
        {d.roles.map(r => <td key={r.id} className="p-2 text-center"><input type="checkbox" aria-label={`${r.name}: ${p.description}`} checked={d.have.has(r.id + p.code)} onChange={e => toggle(r.id, p.code, e.target.checked)} /></td>)}</tr>)}</tbody>
    </table></div></>;
}
