'use client';
import { useMemo, useState } from 'react';
import { get, money } from '@/lib/format';
import type { Column } from '@/lib/types';
import Drop from './Drop';

export function cell(row: any, [path, , format]: Column, currency: string): string {
  if (typeof format === 'function') return format(row);
  const v = get(row, path);
  if (v === null || v === undefined || v === '') return '—';
  if (format === 'money') return money(v, currency);
  if (format === 'date') return String(v).slice(0, 10);
  if (format === 'bool') return v ? 'Yes' : 'No';
  return String(v);
}

export default function DataTable({ rows, columns, currency = 'GHS', actions }: {
  rows: any[]; columns: Column[]; currency?: string; actions?: (row: any) => React.ReactNode;
}) {
  const [q, setQ] = useState('');
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(0);
  const statuses = useMemo(() => [...new Set(rows.map(r => r.status).filter(Boolean))] as string[], [rows]);
  const shown = rows.filter(r => (!status || r.status === status) && (!q || columns.some(c => cell(r, c, currency).toLowerCase().includes(q.toLowerCase()))));
  const pages = Math.max(1, Math.ceil(shown.length / 25));
  const at = Math.min(page, pages - 1);
  return <div className="card p-0">
    <div className="no-print flex flex-wrap gap-2 p-3">
      <input className="input max-w-xs" placeholder="Search…" value={q} onChange={e => { setQ(e.target.value); setPage(0); }} />
      {statuses.length > 0 && <select className="input w-auto" value={status} onChange={e => { setStatus(e.target.value); setPage(0); }}>
        <option value="">All statuses</option>{statuses.map(s => <option key={s}>{s}</option>)}</select>}
    </div>
    <div className="overflow-x-auto">
      <table className="w-full text-left text-sm">
        <thead className="bg-slate-50 text-xs uppercase text-slate-500"><tr>{columns.map(c => <th key={c[1]} className="px-3 py-2">{c[1]}</th>)}{actions && <th className="no-print px-3 py-2" />}</tr></thead>
        <tbody>
          {shown.slice(at * 25, at * 25 + 25).map((r, i) => <tr key={r.id ?? i} className="border-t border-slate-100 hover:bg-blue-50/40">
            {columns.map(c => <td key={c[1]} className="px-3 py-2 align-top">{cell(r, c, currency)}</td>)}
            {actions && <td className="no-print whitespace-nowrap px-3 py-2 text-right">{actions(r)}</td>}
          </tr>)}
          {!shown.length && <tr><td colSpan={columns.length + 1} className="px-3 py-8 text-center text-slate-500"><Drop size={48} className="mx-auto mb-2" />Nothing here yet</td></tr>}
        </tbody>
      </table>
    </div>
    {pages > 1 && <div className="no-print flex items-center justify-end gap-2 p-3 text-sm">
      <button className="btn-light" disabled={!at} onClick={() => setPage(at - 1)}>Previous</button>{at + 1} / {pages}
      <button className="btn-light" disabled={at >= pages - 1} onClick={() => setPage(at + 1)}>Next</button></div>}
  </div>;
}
