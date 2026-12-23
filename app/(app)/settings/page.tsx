'use client';
import { useState } from 'react';
import { db } from '@/lib/supabase';
import { useSession } from '@/components/Auth';
import FormModal from '@/components/FormModal';
import type { Field } from '@/lib/types';
import PwaActions from '@/components/PwaActions';

const fields: Field[] = [
  { name: 'name', label: 'Company name', required: true }, { name: 'logo', label: 'New logo', type: 'file', bucket: 'logos' },
  { name: 'address', label: 'Address' }, { name: 'phones', label: 'Contact numbers (comma separated)' }, { name: 'email', label: 'Email' },
  { name: 'location', label: 'Ghana location' }, { name: 'registration_details', label: 'Registration details' },
  { name: 'currency', label: 'Currency code', required: true }, { name: 'receipt_footer', label: 'Receipt footer', type: 'textarea' },
  { name: 'tax_name', label: 'Tax name', required: true }, { name: 'tax_rate', label: 'Tax rate % (added on top of prices)', type: 'number', required: true },
  { name: 'expense_approval_threshold', label: 'Expenses from this amount need approval', type: 'number', required: true },
];

export default function SettingsPage() {
  const { company, can, reload } = useSession();
  const [open, setOpen] = useState(false);
  if (!can('settings.manage')) return <p className="card">You do not have access to settings.</p>;
  return <>
    <h1 className="text-2xl font-bold text-brand-900">Company settings</h1>
    <div className="card space-y-1 text-sm">{fields.filter(f => f.type !== 'file').map(f => <p key={f.name}><span className="text-slate-500">{f.label}: </span>{String(company[f.name] ?? '—')}</p>)}
      <button className="btn" onClick={() => setOpen(true)}>Edit</button></div>
    <section className="card">
      <h2 className="font-semibold text-brand-900">App on this device</h2>
      <p className="mt-1 mb-3 text-sm text-slate-500">Install AquaFlow for quick access or reset this device's local app state.</p>
      <PwaActions />
    </section>
    {open && <FormModal heading="Edit company" fields={fields} companyId={company.id} defaults={{ ...company, phones: company.phones?.join(', ') }} onClose={() => setOpen(false)}
      onSubmit={async ({ logo, phones, ...v }) => {
        const { error } = await db.from('companies').update({ ...v, ...(logo ? { logo_url: logo } : {}), phones: (phones || '').split(',').map((s: string) => s.trim()).filter(Boolean) }).eq('id', company.id);
        if (error) return error.message;
        await reload(); return null;
      }} />}
  </>;
}
