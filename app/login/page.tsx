'use client';
import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { db } from '@/lib/supabase';
import Drop from '@/components/Drop';
import PwaActions from '@/components/PwaActions';
import Brand, { NexusBrand } from '@/components/Brand';
import './login.css';

const tides: [number, string, number][] = [[60, '#1592bd99', 14], [25, '#0b6f97cc', 10], [-15, '#06476b', 7]];

export default function Login() {
  const router = useRouter();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [resetSent, setResetSent] = useState(false);
  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault(); setBusy(true); setError('');
    const d = new FormData(e.currentTarget);
    const { error } = await db.auth.signInWithPassword({ email: String(d.get('email')), password: String(d.get('password')) });
    setBusy(false);
    if (error) setError(error.message); else router.replace('/');
  }
  async function resetPassword() {
    const email = (document.querySelector<HTMLInputElement>('input[name="email"]')?.value || '').trim();
    if (!email) return setError('Enter your email address first.');
    setBusy(true); setError(''); setResetSent(false);
    const { error } = await db.auth.resetPasswordForEmail(email, {
      redirectTo: `${window.location.origin}/login`,
    });
    setBusy(false);
    if (error) setError(error.message);
    else setResetSent(true);
  }
  return <div className="sea">
    <div className="cloud" style={{ left: '-10%' }} /><div className="cloud" style={{ left: '30%' }} />
    <div className="rain" aria-hidden="true">{Array.from({ length: 60 }, (_, i) =>
      <i key={i} style={{ left: `${(i * 37) % 100}%`, animationDelay: `-${(i * 13) % 20 / 10}s`, animationDuration: `${0.9 + (i % 5) / 8}s` }} />)}</div>
    {[[8, 70], [22, 82], [37, 66], [14, 90], [44, 78]].map(([x, y], i) => <span key={i} className="ripple" style={{ left: `${x}%`, top: `${y}%`, animationDelay: `${i * 0.45}s` }} />)}
    {tides.map(([bottom, color, seconds]) => <svg key={seconds} className="tide" style={{ bottom, animationDuration: `${seconds}s` }} viewBox="0 0 1200 110" preserveAspectRatio="none" aria-hidden="true">
      <path d="M0 40q150-40 300 0t300 0t300 0t300 0v70H0z" fill={color} /></svg>)}
    <div className="hello">
      <Brand light />
      <p>Water Business Management System</p>
      <NexusBrand inverse />
    </div>
    <div className="droplet">
      <svg viewBox="0 0 400 560" aria-hidden="true">
        <path d="M200 6C155 96 10 204 10 362a190 190 0 0 0 380 0C390 204 245 96 200 6z" fill="#e8f8ff" stroke="#7dd3fc" strokeWidth="5" />
        <path d="M55 330c0-55 38-105 80-150" fill="none" stroke="#fff" strokeWidth="14" strokeLinecap="round" />
      </svg>
      <form onSubmit={submit}>
        <h1>Welcome back</h1>
        <label className="field"><span aria-hidden="true">💧</span><input name="email" type="email" placeholder="Email" aria-label="Email" required /></label>
        <label className="field"><span aria-hidden="true">💧</span><input name="password" type="password" placeholder="Password" aria-label="Password" required /></label>
        {error && <p role="alert" className="problem">{error}</p>}
        <button className="dive" disabled={busy}>{busy ? 'Signing in…' : 'Sign in'}</button>
        <button type="button" className="reset-password" disabled={busy} onClick={resetPassword}>Reset password</button>
        {resetSent && <p className="reset-message">Check your email for a password reset link.</p>}
      </form>
    </div>
    <div className="login-actions"><PwaActions /></div>
  </div>;
}
