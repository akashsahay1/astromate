'use client';

import Image from 'next/image';
import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { Button, Field, Input } from '@/components/ds';
import s from './login.module.css';

// Converts API error codes to user-friendly messages
const ERRORS: Record<string, string> = {
  MISSING_IDENTIFIER: 'Please enter your email address',
  MISSING_PASSWORD: 'Please enter your password',
  INVALID_CREDENTIALS: 'Invalid email or password',
  INVALID_EMAIL_FORMAT: 'Please enter a valid email address',
  ACCOUNT_LOCKED: 'Account temporarily locked. Please try again later',
  USER_NOT_FOUND: 'Invalid email or password',
};

// Only Admin & Manager use this panel (astrologers, pandits, merch and customers use the app). The server decides the real role.
export default function LoginPage() {
  const router = useRouter();
  const [role, setRole] = useState<'admin' | 'manager'>('admin');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (loading) return;
    if (!email || !password) return setError('Please enter both email and password');
    setLoading(true);
    setError('');
    try {
      const response = await fetch('/api/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email_address: email, password }),
      });
      const data = await response.json();
      if (response.ok) router.push('/dashboard');
      else setError(ERRORS[data.error] || data.message || 'Login failed');
    } catch {
      setError('An error occurred. Please try again.');
    } finally {
      setLoading(false);
    }
  };

  const label = role === 'admin' ? 'Admin' : 'Manager';

  return (
    <div className={s.page}>
      <div className={s.art} aria-hidden>
        <Image src="/admin-login.jpg" alt="" fill priority sizes="(max-width: 900px) 0px, 70vw" className={s.cover} />
        <div className={s.shade} />
        <div className={s.brand}><Image src="/logo-mark.png" alt="" width={46} height={34} /><span>Astromate</span></div>
        <p className={s.quote}>&ldquo;Powering India&rsquo;s most trusted astrology platform&rdquo;</p>
      </div>

      <main className={s.panel}>
        <div className={s.inner}>
          <div className={s.logo}>
            <Image src="/logo-mark.png" alt="" width={40} height={30} />
            <Image src="/logo-wordmark-indigo.png" alt="Astromate" width={142} height={18} />
          </div>

          <div className={s.roles} role="tablist" aria-label="Sign in as">
            {(['admin', 'manager'] as const).map(r => (
              <button key={r} type="button" role="tab" aria-selected={role === r} className={role === r ? s.on : undefined} onClick={() => setRole(r)}>
                {r === 'admin' ? '🛡 Admin' : '🏢 Manager'}
              </button>
            ))}
          </div>

          <h1 className={s.title}>Welcome back</h1>
          <p className={s.sub}>Sign in to the Astromate {role} panel.</p>

          {error && <div className={s.error} role="alert">{error}</div>}

          <form className="ds-stack" style={{ gap: 16 }} onSubmit={handleSubmit} noValidate>
            <Field label="Email address" htmlFor="email">
              <Input id="email" type="email" autoComplete="username" placeholder={`${role}@astromate.online`}
                value={email} onChange={e => setEmail(e.target.value)} disabled={loading} />
            </Field>
            <Field label="Password" htmlFor="password">
              <div className="ds-row" style={{ flexWrap: 'nowrap', gap: 8 }}>
                <Input id="password" type={showPassword ? 'text' : 'password'} autoComplete="current-password" placeholder="Enter your password"
                  value={password} onChange={e => setPassword(e.target.value)} disabled={loading} />
                <Button variant="icon" onClick={() => setShowPassword(v => !v)} aria-label={showPassword ? 'Hide password' : 'Show password'} aria-pressed={showPassword}
                  style={{ width: 42, height: 42, flexShrink: 0 }}>
                  {showPassword ? '🙈' : '👁'}
                </Button>
              </div>
            </Field>
            <div className={s.forgot}><a href="https://astromate.online/forgot-password">Forgot password?</a></div>
            <Button type="submit" size="lg" block loading={loading}>{loading ? 'Signing in…' : `Sign in as ${label}`}</Button>
          </form>

          <p className={s.foot}>🔒 Secure · Encrypted · Astromate © {new Date().getFullYear()}</p>
        </div>
      </main>
    </div>
  );
}
