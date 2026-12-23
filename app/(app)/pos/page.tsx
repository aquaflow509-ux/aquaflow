'use client';
import { useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { db } from '@/lib/supabase';
import { money } from '@/lib/format';
import { useSession } from '@/components/Auth';
import Drop from '@/components/Drop';

export default function POS() {
  const { company, can } = useSession();
  const router = useRouter();
  const [data, setData] = useState<{ products: any[]; customers: any[]; warehouses: any[]; prices: any[] }>();
  const [cart, setCart] = useState<Record<string, number>>({});
  const [customer, setCustomer] = useState('');
  const [warehouse, setWarehouse] = useState('');
  const [type, setType] = useState<'retail' | 'wholesale'>('retail');
  const [discount, setDiscount] = useState('');
  const [paid, setPaid] = useState('');
  const [method, setMethod] = useState('cash');
  const [reference, setReference] = useState('');
  const [search, setSearch] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const request = useRef({ key: '', id: '' });

  useEffect(() => {
    Promise.all([
      db.from('products').select('*').eq('active', true).order('name'), db.from('customers').select('*').eq('active', true).order('name'),
      db.from('warehouses').select('*').eq('active', true).eq('is_transit', false).order('name'), db.from('customer_prices').select('*'),
    ]).then(([p, c, w, r]) => {
      const bad = p.error || c.error || w.error || r.error;
      if (bad) return setError(bad.message);
      setData({ products: p.data!, customers: c.data!, warehouses: w.data!, prices: r.data! });
      setWarehouse(w.data![0]?.id || '');
    });
  }, []);
  if (!can('sales.create')) return <p className="card">You do not have access to sales.</p>;
  if (!data) return <p>{error || 'Loading…'}</p>;

  // Display only: the database recalculates every price and total when the sale is saved.
  const price = (p: any) => Number(data.prices.find(x => x.customer_id === customer && x.product_id === p.id)?.price ?? (type === 'retail' ? p.retail_price : p.wholesale_price));
  const items = data.products.filter(p => cart[p.id] > 0);
  const subtotal = items.reduce((s, p) => s + price(p) * cart[p.id], 0);
  const net = subtotal - Number(discount || 0);
  const total = Math.round((net + Math.round(net * Number(company.tax_rate)) / 100) * 100) / 100;
  const paying = method === 'credit' ? 0 : paid === '' ? total : Number(paid);

  async function save() {
    setBusy(true); setError('');
    const body = { p_customer: customer || null, p_warehouse: warehouse, p_price_type: type, p_items: items.map(p => ({ product_id: p.id, bags: cart[p.id] })),
      p_discount: Number(discount || 0), p_paid: paying, p_method: method === 'credit' ? 'cash' : method, p_reference: reference || null };
    const key = JSON.stringify(body);
    if (request.current.key !== key) request.current = { key, id: crypto.randomUUID() }; // same cart retried = same sale
    const { data: id, error } = await db.rpc('create_sale', { p_request: request.current.id, ...body });
    setBusy(false);
    if (error) return setError(error.message);
    router.push(`/receipt/${id}`);
  }

  return <div className="grid gap-4 lg:grid-cols-[1fr_22rem]">
    <div className="space-y-3">
      <h1 className="text-2xl font-bold text-brand-900">Point of Sale</h1>
      <input className="input" placeholder="Search products…" value={search} onChange={e => setSearch(e.target.value)} />
      <div className="grid gap-3 sm:grid-cols-2">{data.products.filter(p => p.name.toLowerCase().includes(search.toLowerCase())).map(p => <div key={p.id} className="card">
        <Drop size={32} className="float-right" /><p className="font-semibold">{p.name}</p><p className="text-sm text-slate-500">{money(price(p), company.currency)} per bag</p>
        <input className="input mt-2" type="number" min="0" step="1" inputMode="numeric" placeholder="Bags" value={cart[p.id] || ''} onChange={e => setCart({ ...cart, [p.id]: Math.max(0, Math.floor(Number(e.target.value))) })} /></div>)}
        {!data.products.length && <p className="card">Add products under Inventory first.</p>}
      </div>
    </div>
    <div className="card h-fit space-y-2 text-sm">
      <select className="input" value={customer} onChange={e => setCustomer(e.target.value)}><option value="">Walk-in customer</option>{data.customers.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}</select>
      <select className="input" value={warehouse} onChange={e => setWarehouse(e.target.value)}>{data.warehouses.map(w => <option key={w.id} value={w.id}>{w.name}</option>)}</select>
      <select className="input" value={type} onChange={e => setType(e.target.value as any)}><option value="retail">Retail price</option><option value="wholesale">Wholesale price</option></select>
      {can('sales.discount') && <input className="input" type="number" min="0" placeholder="Discount" value={discount} onChange={e => setDiscount(e.target.value)} />}
      <select className="input" value={method} onChange={e => setMethod(e.target.value)}><option value="cash">Cash</option><option value="momo">Mobile Money</option><option value="bank">Bank transfer</option><option value="credit">Credit (pay later)</option></select>
      {method !== 'credit' && <><input className="input" type="number" min="0" placeholder={`Amount paid (${total.toFixed(2)})`} value={paid} onChange={e => setPaid(e.target.value)} />
        <input className="input" placeholder="Payment reference" value={reference} onChange={e => setReference(e.target.value)} /></>}
      {items.map(p => <div key={p.id} className="flex justify-between"><span>{cart[p.id]} × {p.name}</span><span>{money(price(p) * cart[p.id], company.currency)}</span></div>)}
      <div className="flex justify-between border-t pt-2 text-lg font-bold"><span>Total</span><span>{money(total, company.currency)}</span></div>
      {paying < total && <p className="text-amber-700">Balance on credit: {money(total - paying, company.currency)}</p>}
      {error && <p role="alert" className="text-red-600">{error}</p>}
      <button className="btn w-full" disabled={busy || !items.length || !warehouse} onClick={save}>{busy ? 'Saving…' : 'Complete sale'}</button>
    </div>
  </div>;
}
