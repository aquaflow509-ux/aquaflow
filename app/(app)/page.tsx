'use client';
import { useEffect, useState } from 'react';
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, CartesianGrid, Legend } from 'recharts';
import { db } from '@/lib/supabase';
import { money, today } from '@/lib/format';
import { useSession } from '@/components/Auth';
import DataTable from '@/components/DataTable';
import Link from 'next/link';
import { ShoppingCart, Factory, Truck, Wallet } from 'lucide-react';
import Drop, { Wave } from '@/components/Drop';

const periods = { Daily: 30, Weekly: 84, Monthly: 365, Yearly: 1825 } as const;
type Period = keyof typeof periods;
const bucket = (d: string, p: Period) => {
  if (p === 'Daily') return d;
  if (p === 'Monthly') return d.slice(0, 7);
  if (p === 'Yearly') return d.slice(0, 4);
  const x = new Date(d + 'T00:00:00Z'); x.setUTCDate(x.getUTCDate() - ((x.getUTCDay() + 6) % 7)); return x.toISOString().slice(0, 10);
};
const group = (rows: any[], p: Period, field: string) => {
  const m: Record<string, number> = {};
  rows.forEach(r => { const k = bucket(r.date, p); m[k] = (m[k] || 0) + Number(r[field]); });
  return Object.keys(m).sort().map(k => ({ period: k, value: m[k] }));
};

function Chart({ title, data, keys }: { title: string; data: any[]; keys: string[] }) {
  return <div className="card"><h3 className="mb-2 font-semibold">{title}</h3>
    {data.length ? <ResponsiveContainer width="100%" height={240}>
      <BarChart data={data}><CartesianGrid strokeDasharray="3 3" vertical={false} /><XAxis dataKey={data[0].period ? 'period' : 'month'} fontSize={11} /><YAxis fontSize={11} width={50} /><Tooltip /><Legend />
        {keys.map((k, i) => <Bar key={k} dataKey={k} fill={['#0284c7', '#22d3ee', '#10b981'][i]} radius={[3, 3, 0, 0]} />)}</BarChart>
    </ResponsiveContainer> : <p className="py-10 text-center text-sm text-slate-400">No data yet</p>}</div>;
}

const shortcuts = [['sales.create', '/pos', 'New sale', ShoppingCart], ['production.record', '/production', 'Record production', Factory],
  ['delivery.manage', '/deliveries', 'Deliveries', Truck], ['expenses.create', '/expenses', 'Add expense', Wallet]] as const;
const greeting = () => { const h = new Date().getHours(); return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening'; };

export default function Dashboard() {
  const { company, can, profile } = useSession();
  const [data, setData] = useState<any>();
  const [error, setError] = useState('');
  const [period, setPeriod] = useState<Period>('Daily');
  const [charts, setCharts] = useState<{ sales: any[]; made: any[]; growth: any[] }>({ sales: [], made: [], growth: [] });
  const [debts, setDebts] = useState<any[]>([]);

  useEffect(() => { db.rpc('dashboard').then(({ data, error }: any) => error ? setError(error.message) : setData(data)); }, []);
  useEffect(() => {
    const from = new Date(Date.now() - periods[period] * 864e5).toISOString().slice(0, 10);
    const run = async (name: string, perm: string) => can(perm) ? (await db.rpc('report', { p_name: name, p_from: from, p_to: today() })).data || [] : [];
    Promise.all([run('daily_sales', 'sales.view'), run('daily_production', 'production.view'), run('growth', 'finance.view'), run('customer_debts', 'sales.view')])
      .then(([sales, made, growth, d]) => { setCharts({ sales: group(sales, period, 'total'), made: group(made, period, 'bags'), growth }); setDebts(d); });
  }, [period, can]); // eslint-disable-line react-hooks/exhaustive-deps

  if (error) return <p className="card text-red-700">{error}</p>;
  if (!data) return <div className="flex flex-col items-center gap-2 py-16"><Drop className="animate-bounce motion-reduce:animate-none" /><p>Fetching your figures…</p></div>;
  const isMoney = (section: string, k: string) => section.startsWith('Financial') || k.startsWith('Delivery expenses');
  return <>
    <div className="relative overflow-hidden rounded-3xl bg-gradient-to-r from-sky-600 to-teal-500 p-5 pb-9 text-white">
      <div className="flex items-center gap-4"><Drop size={72} className="shrink-0" />
        <div><h1 className="text-2xl font-bold">{greeting()}, {profile.full_name.split(' ')[0]}!</h1><p className="text-sm">Here is how {company.name} is doing.</p></div></div>
      <Wave className="absolute bottom-0 left-0 h-8" />
    </div>
    <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
      {shortcuts.filter(s => can(s[0])).map(([, href, label, Icon]) => <Link key={href} href={href} className="card flex items-center gap-3 font-semibold text-brand-900 hover:border-aqua">
        <span className="rounded-full bg-sky-100 p-3 text-sky-700"><Icon size={22} /></span>{label}</Link>)}
    </div>
    {data.alerts && <div className="card border-amber-300 bg-amber-50"><h3 className="font-semibold">Needs attention</h3><ul className="list-disc pl-5 text-sm">{data.alerts.map((a: string) => <li key={a}>{a}</li>)}</ul></div>}
    {Object.entries(data).filter(([k, v]) => v && !['alerts', 'activity'].includes(k)).map(([section, values]) => <section key={section}>
      <h2 className="mb-2 text-sm font-semibold uppercase text-slate-500">{section}</h2>
      <div className="grid grid-cols-2 gap-3 md:grid-cols-3 lg:grid-cols-5">
        {Object.entries(values as Record<string, number>).map(([k, v]) => <div key={k} className="card border-t-4 border-t-aqua">
          <p className="text-xs text-slate-500">{k}</p><p className="mt-1 text-lg font-bold text-brand-900">{v === null ? '—' : isMoney(section, k) ? money(v, company.currency) : Number(v).toLocaleString()}</p></div>)}
      </div></section>)}
    <div className="flex gap-1">{(Object.keys(periods) as Period[]).map(p => <button key={p} className={p === period ? 'btn' : 'btn-light'} onClick={() => setPeriod(p)}>{p}</button>)}</div>
    <div className="grid gap-3 lg:grid-cols-2">
      {can('sales.view') && <Chart title="Sales" data={charts.sales} keys={['value']} />}
      {can('production.view') && <Chart title="Bags produced" data={charts.made} keys={['value']} />}
      {can('finance.view') && <Chart title="Revenue, expenses and profit by month" data={charts.growth} keys={['revenue', 'expenses', 'profit']} />}
    </div>
    {debts.length > 0 && <><h3 className="font-semibold">Outstanding customer payments</h3><DataTable rows={debts} currency={company.currency} columns={[['customer', 'Customer'], ['phone', 'Phone'], ['owed', 'Owed', 'money'], ['oldest_unpaid', 'Since', 'date']]} /></>}
    {data.activity && <><h3 className="font-semibold">Recent activity</h3><DataTable rows={data.activity} columns={[['created_at', 'When', r => r.created_at.slice(0, 16).replace('T', ' ')], ['action', 'Action'], ['table_name', 'Record']]} /></>}
  </>;
}
