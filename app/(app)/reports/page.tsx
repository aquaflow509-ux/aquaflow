'use client';
import { useCallback, useEffect, useState } from 'react';
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, Legend } from 'recharts';
import { db } from '@/lib/supabase';
import { title, today } from '@/lib/format';
import { reports } from '@/lib/reports';
import { useSession } from '@/components/Auth';
import DataTable from '@/components/DataTable';
import { BarChart3, Boxes, Factory, Printer, Truck, WalletCards } from 'lucide-react';

export default function Reports() {
  const { can, company } = useSession();
  const list = reports.filter(r => can(r[2]));
  const [period, setPeriod] = useState<'Daily' | 'Monthly' | 'Yearly'>('Monthly');
  const [name, setName] = useState(list[0]?.[0] || '');
  const [category, setCategory] = useState('Operations');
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

  function setReportPeriod(next: 'Daily' | 'Monthly' | 'Yearly') {
    setPeriod(next);
    const current = today();
    if (next === 'Daily') {
      setFrom(current); setTo(current);
    } else if (next === 'Monthly') {
      setFrom(current.slice(0, 7) + '-01'); setTo(current);
    } else {
      setFrom(current.slice(0, 4) + '-01-01'); setTo(current);
    }
  }

  const categories: [string, string[]][] = [
    ['Operations', ['daily_production', 'monthly_production', 'production_efficiency', 'material_consumption']],
    ['Inventory & Sales', ['inventory_valuation', 'stock_movements', 'daily_sales', 'customer_debts', 'customer_purchases', 'distributor_performance', 'production_vs_sales']],
    ['Deliveries & Fleet', ['deliveries', 'driver_performance', 'vehicle_expenses', 'delivery_cost_vs_revenue']],
    ['Finance & People', ['payroll', 'expenses', 'profit_and_loss', 'cash_flow', 'balance_sheet', 'growth']],
  ];
  const categoryIcons: Record<string, typeof Factory> = {
    Operations: Factory,
    'Inventory & Sales': Boxes,
    'Deliveries & Fleet': Truck,
    'Finance & People': WalletCards,
  };
  const visibleCategories = categories.map(([label, ids]) => [label, list.filter(r => ids.includes(r[0]))] as [string, typeof list]).filter(([, items]) => items.length);
  const categoryReports = visibleCategories.find(([label]) => label === category)?.[1] || [];
  const listKey = list.map(report => report[0]).join('|');

  useEffect(() => {
    if (!visibleCategories.some(([label]) => label === category) && visibleCategories[0]) {
      const [label, reportsInCategory] = visibleCategories[0];
      setCategory(label);
      if (reportsInCategory[0]) setName(reportsInCategory[0][0]);
    }
  }, [listKey]);

  function chooseCategory(label: string) {
    setCategory(label);
    const first = visibleCategories.find(([name]) => name === label)?.[1][0];
    if (first) {
      setRows([]);
      setName(first[0]);
    }
  }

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
    <div className="no-print">
      <div className="overflow-hidden rounded-3xl bg-gradient-to-r from-sky-700 via-sky-600 to-teal-600 p-5 text-white">
        <p className="text-xs font-semibold uppercase tracking-widest text-sky-100">Business records</p>
        <h1 className="mt-1 text-2xl font-bold">Daily, monthly and yearly reports</h1>
        <p className="mt-1 text-sm text-sky-100">Choose a report period and print or export a clean record.</p>
      </div>
      <div className="mt-4 overflow-x-auto rounded-2xl border border-sky-100 bg-white p-2 shadow-sm">
        <div className="flex min-w-max gap-2">
          {visibleCategories.map(([label]) => {
            const Icon = categoryIcons[label];
            return <button key={label} type="button" onClick={() => chooseCategory(label)}
              className={`flex items-center gap-2 rounded-xl px-4 py-3 text-sm font-semibold transition ${category === label ? 'bg-gradient-to-r from-sky-600 to-teal-600 text-white shadow-md' : 'text-slate-600 hover:bg-sky-50 hover:text-sky-700'}`}>
              <Icon size={18} />{label}
            </button>;
          })}
        </div>
      </div>
      <div className="mt-3 grid gap-3 md:grid-cols-2 xl:grid-cols-4">
        {categoryReports.map(report => {
          const active = name === report[0];
          return <button key={report[0]} type="button" onClick={() => { setRows([]); setName(report[0]); }}
            className={`group flex min-h-24 items-start gap-3 rounded-2xl border p-4 text-left transition ${active ? 'border-sky-400 bg-gradient-to-br from-sky-50 to-teal-50 shadow-md ring-2 ring-sky-100' : 'border-sky-100 bg-white hover:-translate-y-0.5 hover:border-sky-300 hover:shadow-md'}`}>
            <span className={`rounded-xl p-2 ${active ? 'bg-sky-600 text-white' : 'bg-sky-100 text-sky-700'}`}><BarChart3 size={19} /></span>
            <span><span className="block font-bold text-brand-900">{report[1]}</span><span className="mt-1 block text-xs text-slate-500">View records and summary</span></span>
          </button>;
        })}
      </div>
      <div className="mt-3 rounded-2xl border border-sky-100 bg-white p-4 shadow-sm">
        <div className="grid gap-3 md:grid-cols-[auto_1fr_1fr_auto_auto] md:items-end">
          <div>
            <p className="mb-1 text-xs font-semibold text-slate-500">Period</p>
            <div className="flex gap-1">
              {(['Daily', 'Monthly', 'Yearly'] as const).map(p => <button key={p} type="button"
                className={period === p ? 'btn px-3' : 'btn-light'} onClick={() => setReportPeriod(p)}>{p}</button>)}
            </div>
          </div>
          <label className="text-xs font-semibold text-slate-500">From
            <input type="date" className="input mt-1" value={from} onChange={e => setFrom(e.target.value)} />
          </label>
          <label className="text-xs font-semibold text-slate-500">To
            <input type="date" className="input mt-1" value={to} onChange={e => setTo(e.target.value)} />
          </label>
          <button className="btn-light" onClick={excel} disabled={!rows.length}>Excel</button>
          <button className="btn" onClick={() => window.print()} disabled={!rows.length}><Printer size={16} />Print / PDF</button>
        </div>
      </div>
    </div>
    <div className="hidden border-b-2 border-slate-900 pb-3 print:block">
      <h1 className="text-xl font-bold">{company.name}</h1>
      <p>{current?.[1]} • {period} report • {from} to {to}</p>
    </div>
    <h2 className="mt-3 font-semibold print:hidden">{company.name} — {current?.[1]} ({from} to {to})</h2>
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
