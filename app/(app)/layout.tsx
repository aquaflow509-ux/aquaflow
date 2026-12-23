'use client';
import { AuthProvider } from '@/components/Auth';
import { ToastProvider } from '@/components/Toast';
import Shell from '@/components/Shell';
export default function Layout({ children }: { children: React.ReactNode }) {
  return <AuthProvider><ToastProvider><Shell>{children}</Shell></ToastProvider></AuthProvider>;
}
