'use client';
import { useEffect, useState } from 'react';
import { useParams } from 'next/navigation';
import { db } from '@/lib/supabase';
import { money } from '@/lib/format';
import { useSession } from '@/components/Auth';
import DataTable from '@/components/DataTable';

export default function Statement() {
  const { id } = useParams<{ id: string }>();
  const { company } = useSession();
  const [c, setC] = useState<any>();
  const [error, setError] = useState('');
  useEffect(() => { db.from('customers').select('*,sales(*,payments(*,payment_reversals(reason)))').eq('id', id).single()
    .then(({ data, error }: any) => error ? setError(error.message) : setC(data)); }, [id]);
  if (!c) return <p>{error || 'Loading…'}</p>;
  const sales = c.sales.filter((s: any) => s.status === 'completed');
  const payments = sales.flatMap((s: any) => s.payments.map((p: any) => ({ ...p, receipt_no: s.receipt_no })))
    .filter((p: any) => !(Array.isArray(p.payment_reversals) ? p.payment_reversals.length : p.payment_reversals));
  const sum = (k: string) => sales.reduce((a: number, s: any) => a + Number(s[k]), 0);
  return <>
    <button className="btn no-print" onClick={() => window.print()}>Print / Save as PDF</button>
    <h1 className="text-xl font-bold">{company.name} — Statement for {c.name}</h1>
    <p className="text-sm">{c.business_name} {c.phone} · Total purchases {money(sum('total'), company.currency)} · <b>Outstanding {money(sum('total') - sum('paid'), company.currency)}</b> · Credit limit {money(c.credit_limit, company.currency)}</p>
    <h2 className="font-semibold">Invoices</h2>
    <DataTable rows={sales} currency={company.currency} columns={[['created_at', 'Date', 'date'], ['receipt_no', 'Invoice'], ['total', 'Total', 'money'], ['paid', 'Paid', 'money'], ['', 'Balance', r => (r.total - r.paid).toFixed(2)]]} />
    <h2 className="font-semibold">Payments</h2>
    <DataTable rows={payments} currency={company.currency} columns={[['created_at', 'Date', 'date'], ['receipt_no', 'Invoice'], ['amount', 'Amount', 'money'], ['method', 'Method'], ['reference', 'Reference']]} />
  </>;
}
