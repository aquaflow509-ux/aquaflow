// The app's water-drop helper (original artwork) and wave decoration.
export default function Drop({ size = 96, className = '' }: { size?: number; className?: string }) {
  return <svg width={size} height={size * 1.15} viewBox="0 0 100 115" className={className} aria-hidden="true">
    <path d="M50 4C36 30 14 50 14 74a36 36 0 0 0 72 0C86 50 64 30 50 4z" fill="#22d3ee" stroke="#0369a1" strokeWidth="3" />
    <path d="M30 70c0-10 6-19 12-26" stroke="#fff" strokeWidth="6" strokeLinecap="round" fill="none" opacity=".75" />
    <circle cx="40" cy="72" r="5" fill="#0c4a6e" /><circle cx="62" cy="72" r="5" fill="#0c4a6e" />
    <circle cx="42" cy="70" r="1.6" fill="#fff" /><circle cx="64" cy="70" r="1.6" fill="#fff" />
    <ellipse cx="30" cy="83" rx="5" ry="3" fill="#fb7185" opacity=".6" /><ellipse cx="72" cy="83" rx="5" ry="3" fill="#fb7185" opacity=".6" />
    <path d="M41 84q10 11 20 0" stroke="#0c4a6e" strokeWidth="3.5" strokeLinecap="round" fill="none" />
  </svg>;
}

export function Wave({ className = '' }: { className?: string }) {
  return <svg viewBox="0 0 240 40" preserveAspectRatio="none" className={`w-full ${className}`} aria-hidden="true">
    <path d="M0 20q30-18 60 0t60 0t60 0t60 0v20H0z" fill="#fff" opacity=".15" /><path d="M0 28q30-14 60 0t60 0t60 0t60 0v12H0z" fill="#fff" opacity=".2" />
  </svg>;
}
