import './globals.css';
import type { Metadata, Viewport } from 'next';
import Register from '@/components/Register';

export const metadata: Metadata = { title: 'AquaFlow – Water Business Management', icons: { icon: '/icon-192.png' } };
export const viewport: Viewport = { themeColor: '#0369a1', width: 'device-width', initialScale: 1 };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body>{children}<Register /></body></html>;
}
