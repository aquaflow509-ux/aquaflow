import Drop from './Drop';

export default function Brand({ compact = false, light = false }: { compact?: boolean; light?: boolean }) {
  return <div className={compact ? 'flex items-center gap-2' : 'flex items-center justify-center gap-3'}>
    <Drop size={compact ? 28 : 58} />
    <span className={compact ? `text-base font-extrabold ${light ? 'text-white' : 'text-brand-900'}` : `text-3xl font-extrabold ${light ? 'text-white' : 'text-brand-900'}`}>
      AquaFlow
    </span>
  </div>;
}

export function NexusBrand({ inverse = false }: { inverse?: boolean }) {
  return <div className="flex flex-col items-center gap-1 text-center">
    <span className={`text-[10px] font-semibold uppercase tracking-[0.22em] ${inverse ? 'text-sky-100' : 'text-slate-500'}`}>Powered by</span>
    <img src="/nexus4lab-logo.svg" alt="Nexus4Lab" className="h-10 w-auto" />
  </div>;
}
