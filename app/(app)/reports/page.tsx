'use client';
import { useCallback, useEffect, useState } from 'react';
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, Legend } from 'recharts';
import { db } from '@/lib/supabase';
import { title, today } from '@/lib/format';
import { reports } from '@/lib/reports';
import { useSession } from '@/components/Auth';
import DataTable from '@/components/DataTable';

export default function Reports() {
  const { can, company } = useSession();
  const list = reports.filter(r => can(r[2]));
  const [name, setName] = useState(list[0]?.[0] || '');
  const [from, setFrom] = useState(today().slice(0, 4) + '-01-01');
  const [to, setTo] = useState(today());
  const [rows, setRows] = useState<any[]>([]);
  const [error, setError] = useState('');
  const current = list.find(r => r[0] === name);

  const load = useCallback(async () => {
    if (!name || !from || !to) return;
    setError(''); setRows([]);
    const { data, error } = await db.rpc('report', { p_name: name, p_from: from, p_to: to });
    if (error) setError(error.message); else setRows(data);
  }, [name, from, to]);
  useEffect(() => { load(); }, [load]);

  async function excel() {
    const { Workbook } = await import('exceljs');
    const book = new Workbook();
    const sheet = book.addWorksheet(current![1].replace(/[^\w ]/g, '').slice(0, 31));
    sheet.columns = Object.keys(rows[0]).map(k => ({ header: title(k), key: k, width: 20 }));
    sheet.addRows(rows);
    sheet.getRow(1).font = { bold: true };
    const url = URL.createObjectURL(new Blob([await book.xlsx.writeBuffer()]));
    const a = document.createElement('a'); a.href = url; a.download = `${name}_${from}_${to}.xlsx`; a.click(); URL.revokeObjectURL(url);
  }

  if (!list.length) return <p className="card">No reports are available for your role.</p>;
  return <>
    <h1 className="text-2xl font-bold text-brand-900">Reports</h1>
    <div className="no-print flex flex-wrap items-end gap-2">
      <select className="input w-auto" value={name} onChange={e => { setRows([]); setName(e.target.value); }}>{list.map(r => <option key={r[0]} value={r[0]}>{r[1]}</option>)}</select>
      <label className="text-xs">From<input type="date" className="input" value={from} onChange={e => setFrom(e.target.value)} /></label>
      <label className="text-xs">To<input type="date" className="input" value={to} onChange={e => setTo(e.target.value)} /></label>
      <button className="btn-light" onClick={excel} disabled={!rows.length}>Excel</button>
      <button className="btn-light" onClick={() => window.print()} disabled={!rows.length}>PDF / Print</button>
    </div>
    <h2 className="font-semibold">{company.name} — {current?.[1]} ({from} to {to})</h2>
    {error && <p className="card text-red-700">{error}</p>}
    {current?.[3] && rows.length > 0 && <div className="card"><ResponsiveContainer width="100%" height={260}>
      <BarChart data={rows}><XAxis dataKey={current[3][0]} fontSize={11} /><YAxis fontSize={11} /><Tooltip /><Legend />{current[3][1].map((k, i) => <Bar key={k} dataKey={k} fill={['#0284c7', '#22d3ee', '#10b981'][i]} />)}</BarChart>
    </ResponsiveContainer></div>}
    {rows.length > 0 ? <PrintAll rows={rows} /> : !error && <p className="card text-slate-500">No data for this period.</p>}
  </>;
}

// Screen view is paged; the printed/PDF view contains every row.
function PrintAll({ rows }: { rows: any[] }) {
  const keys = Object.keys(rows[0]);
  return <><div className="print:hidden"><DataTable rows={rows} columns={keys.map(k => [k, title(k)] as [string, string])} /></div>
    <table className="hidden w-full text-left text-xs print:table"><thead><tr>{keys.map(k => <th key={k}>{title(k)}</th>)}</tr></thead>
      <tbody>{rows.map((r, i) => <tr key={i} className="border-t">{keys.map(k => <td key={k}>{r[k] ?? ''}</td>)}</tr>)}</tbody></table></>;
}
