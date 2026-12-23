'use client';
import { useEffect, useState } from 'react';
import { useParams } from 'next/navigation';
import { db } from '@/lib/supabase';
import { money } from '@/lib/format';
import { useSession } from '@/components/Auth';

export default function ReceiptPage() {
  const { id } = useParams<{ id: string }>();
  const { company } = useSession();
  const [s, setS] = useState<any>();
  const [error, setError] = useState('');
  useEffect(() => { db.from('sales').select('*,customers(name,phone),sale_items(bags,unit_price,products(name))').eq('id', id).single()
    .then(({ data, error }: any) => error ? setError(error.message) : setS(data)); }, [id]);
  if (!s) return <p>{error || 'Loading…'}</p>;
  const m = (v: any) => money(v, company.currency);
  const line = (a: string, b: any, bold = false) => <div className={`flex justify-between ${bold ? 'font-bold' : ''}`}><span>{a}</span><span>{b}</span></div>;
  return <div className="mx-auto max-w-sm space-y-2">
    <button className="btn no-print" onClick={() => window.print()}>Print / Save as PDF</button>
    <div className="card space-y-1 text-sm">
      <div className="text-center">{company.logo_url && <img src={company.logo_url} alt="" className="mx-auto h-14" />}
        <p className="text-lg font-bold">{company.name}</p><p>{company.address}</p><p>{company.phones?.join(', ')}</p><p>{company.registration_details}</p></div>
      <hr />{line(s.total > s.paid ? 'Invoice' : 'Receipt', s.receipt_no, true)}{line('Date', s.created_at.slice(0, 16).replace('T', ' '))}{line('Customer', s.customers?.name || 'Walk-in')}
      {s.status === 'void' && <p className="text-center text-xl font-bold text-red-600">VOID</p>}<hr />
      {s.sale_items.map((i: any, n: number) => <div key={n}>{line(`${i.bags} × ${i.products.name} @ ${m(i.unit_price)}`, m(i.bags * i.unit_price))}</div>)}
      <hr />{line('Subtotal', m(s.subtotal))}{Number(s.discount) > 0 && line('Discount', '-' + m(s.discount))}{Number(s.tax) > 0 && line(company.tax_name, m(s.tax))}
      {line('Total', m(s.total), true)}{line('Paid', m(s.paid))}{line('Balance', m(s.status === 'void' ? 0 : s.total - s.paid))}
      <p className="pt-2 text-center">{company.receipt_footer}</p>
    </div></div>;
}
