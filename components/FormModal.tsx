'use client';
import { useEffect, useMemo, useState } from 'react';
import { useForm, useFieldArray } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { db } from '@/lib/supabase';
import { title } from '@/lib/format';
import type { Field } from '@/lib/types';

const blank = (v: unknown) => v === '' || v === undefined || v === null;

function schema(fields: Field[]): z.ZodTypeAny {
  return z.object(Object.fromEntries(fields.map(f => {
    if (f.type === 'lines') return [f.name, z.array(schema(f.fields!)).min(1, 'Add at least one line')];
    if (f.type === 'checkbox') return [f.name, z.boolean().optional()];
    if (f.type === 'file') return [f.name, z.any()];
    const inner: z.ZodTypeAny = f.type === 'number' ? z.number({ required_error: 'Required', invalid_type_error: 'Enter a number' })
      : z.string({ required_error: 'Required', invalid_type_error: 'Required' });
    return [f.name, z.preprocess(v => blank(v) ? null : f.type === 'number' ? Number(v) : v, f.required ? inner : inner.nullable())];
  })));
}

// Only fields on the form are submitted; anything else on a row used for defaults is dropped.
function initial(fields: Field[], source: any = {}): any {
  return Object.fromEntries(fields.map(f => {
    const v = source[f.name];
    if (f.type === 'lines') return [f.name, (v || [{}]).map((x: any) => initial(f.fields!, x))];
    return [f.name, v ?? f.default ?? (f.type === 'checkbox' ? false : '')];
  }));
}

export default function FormModal({ heading, fields, defaults, confirm, companyId, onSubmit, onClose }: {
  heading: string; fields: Field[]; defaults?: any; confirm?: string; companyId: string;
  onSubmit: (values: any) => Promise<string | null>; onClose: () => void;
}) {
  const [options, setOptions] = useState<Record<string, [string, string][]>>({});
  const [error, setError] = useState('');
  const resolver = useMemo(() => zodResolver(schema(fields) as any), [fields]);
  const { register, control, handleSubmit, formState: { errors, isSubmitting } } = useForm<any>({ resolver, defaultValues: initial(fields, defaults) });

  useEffect(() => {
    const all = fields.flatMap(f => f.type === 'lines' ? f.fields! : [f]);
    all.forEach(async f => {
      if (f.type !== 'select' || !f.options) return;
      if (Array.isArray(f.options)) return setOptions(o => ({ ...o, [f.name]: (f.options as string[]).map(x => [x, title(x)]) }));
      const { table, label, value = 'id', match = {} } = f.options;
      const { data, error } = await db.from(table).select(`${value},${label}`).match(match).order(label).limit(1000);
      if (error) setError(error.message);
      setOptions(o => ({ ...o, [f.name]: (data || []).map((r: any) => [r[value], r[label]]) }));
    });
  }, [fields]);

  const submit = handleSubmit(async values => {
    setError('');
    try {
      for (const f of fields) if (f.type === 'file') {
        const file: File | undefined = values[f.name]?.[0];
        if (!file) { values[f.name] = null; continue; }
        const path = `${companyId}/${crypto.randomUUID()}-${file.name.replace(/[^\w.-]/g, '_')}`;
        const up = await db.storage.from(f.bucket!).upload(path, file);
        if (up.error) return setError(up.error.message);
        values[f.name] = f.bucket === 'logos' ? db.storage.from('logos').getPublicUrl(path).data.publicUrl : path;
      }
      const message = await onSubmit(values);
      if (message) setError(message); else onClose();
    } catch (e: any) { setError(e.message || 'Something went wrong. Please try again.'); }
  });

  const control_ = (f: Field, name: string) => {
    if (f.type === 'select') {
      const list = options[f.name];
      // keyed so the saved value is applied once the options arrive
      return <select key={list ? 'ready' : 'loading'} className={`input ${f.readOnly ? 'pointer-events-none bg-slate-100' : ''}`} {...register(name)}>
        <option value="">Select…</option>{list?.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select>;
    }
    if (f.type === 'textarea') return <textarea className="input" rows={2} {...register(name)} />;
    if (f.type === 'checkbox') return <input type="checkbox" className="h-5 w-5" {...register(name)} />;
    if (f.type === 'file') return <input type="file" accept="image/*,application/pdf" className="input" {...register(name)} />;
    return <input className="input" type={f.type || 'text'} step={f.type === 'number' ? 'any' : undefined} readOnly={f.readOnly} {...register(name)} />;
  };
  const item = (f: Field, name: string, err: any) => <label key={name} className="block text-sm">
    <span className="mb-1 block font-medium">{f.label}{f.required && <span className="text-red-500"> *</span>}</span>
    {control_(f, name)}{err?.message && <span className="text-xs text-red-600">{String(err.message)}</span>}</label>;

  return <div className="fixed inset-0 z-40 flex items-end justify-center bg-slate-900/50 sm:items-center">
    <form onSubmit={submit} className="max-h-[92vh] w-full max-w-lg space-y-3 overflow-y-auto rounded-t-2xl bg-white p-5 sm:rounded-2xl">
      <h2 className="text-lg font-semibold text-brand-900">{heading}</h2>
      {confirm && <p className="text-sm">{confirm}</p>}
      {fields.map(f => f.type === 'lines'
        ? <Lines key={f.name} f={f} control={control} item={item} errors={(errors as any)[f.name]} />
        : item(f, f.name, (errors as any)[f.name]))}
      {error && <p role="alert" className="rounded-lg bg-red-50 p-2 text-sm text-red-700">{error}</p>}
      <div className="flex justify-end gap-2 pt-2">
        <button type="button" className="btn-light" onClick={onClose} disabled={isSubmitting}>Close</button>
        <button className="btn" disabled={isSubmitting}>{isSubmitting ? 'Saving…' : confirm ? 'Confirm' : 'Save'}</button>
      </div>
    </form>
  </div>;
}

function Lines({ f, control, item, errors }: any) {
  const { fields, append, remove } = useFieldArray({ control, name: f.name });
  return <fieldset className="space-y-2 rounded-lg border border-slate-200 p-3">
    <legend className="px-1 text-sm font-medium">{f.label}</legend>
    {fields.map((row: any, i: number) => <div key={row.id} className="grid gap-2 border-b border-slate-100 pb-2 sm:grid-cols-3">
      {f.fields.map((s: Field) => item(s, `${f.name}.${i}.${s.name}`, errors?.[i]?.[s.name]))}
      {!f.fixed && fields.length > 1 && <button type="button" className="justify-self-start text-xs text-red-600" onClick={() => remove(i)}>Remove line</button>}
    </div>)}
    {errors?.message && <p className="text-xs text-red-600">{errors.message}</p>}
    {!f.fixed && <button type="button" className="btn-light" onClick={() => append(initial(f.fields))}>+ Add line</button>}
  </fieldset>;
}
