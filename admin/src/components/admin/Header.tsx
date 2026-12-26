'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { navTitle } from './nav';
import { signOut, useMe } from './use-me';
import { managerCanOpenPage } from '@/lib/manager-access';
import { useEffect, useRef, useState } from 'react';

// Client design top bar: page title left; search, notifications and profile chip right.
export default function Header({ title, onMenu }: { title?: string; onMenu?: () => void } = {}) {
  const pathname = usePathname() || '';
  const heading = title ?? navTitle(pathname);
  const openMenu = onMenu ?? (() => window.dispatchEvent(new Event('am-menu-open')));
  const router = useRouter();
  const me = useMe();
  const can = (href: string) => !!me.userType && (!me.access || managerCanOpenPage(me.access, href));
  const [menu, setMenu] = useState(false);
  const [q, setQ] = useState('');
  const box = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const close = (e: MouseEvent) => { if (box.current && !box.current.contains(e.target as Node)) setMenu(false); };
    document.addEventListener('mousedown', close);
    return () => document.removeEventListener('mousedown', close);
  }, []);

  const logout = async () => {
    await signOut();
    router.push('/login');
  };
  // Search users by name/email/phone (customers list supports ?search=)
  const search = (e: React.FormEvent) => {
    e.preventDefault();
    if (q.trim()) router.push(`/accounts/customers?search=${encodeURIComponent(q.trim())}`);
  };
  const role = me.userType === 'manager' ? 'Manager' : 'Super Admin';

  return (
    <header className="am-topbar">
      <button type="button" className="am-burger" onClick={openMenu} aria-label="Open menu">☰</button>
      <h1 className="am-title">{heading}</h1>
      {can('/accounts/customers') ? (
        <form className="am-search" onSubmit={search} role="search">
          <span aria-hidden>🔍</span>
          <input value={q} onChange={e => setQ(e.target.value)} placeholder="Search users by name, email, phone" aria-label="Search users" />
        </form>
      ) : <span className="ds-spacer" />}
      {can('/notifications/history') && <Link href="/notifications/history" className="am-iconbtn" title="Notifications" aria-label="Notifications">🔔</Link>}
      <div className="am-profile" ref={box}>
        <button type="button" className="am-chip" onClick={() => setMenu(m => !m)} aria-haspopup="menu" aria-expanded={menu}>
          <span className="am-avatar">{(me.fullName || 'A').charAt(0).toUpperCase()}</span>
          <span className="am-chip-text"><strong>{me.fullName || '…'}</strong><small>{role}</small></span>
          <span aria-hidden>▾</span>
        </button>
        {menu && (
          <div className="am-menu" role="menu">
            {me.userType !== 'manager' && <Link role="menuitem" href="/settings/general" onClick={() => setMenu(false)}>⚙ Settings</Link>}
            <button role="menuitem" type="button" onClick={logout}>↪ Log out</button>
          </div>
        )}
      </div>
    </header>
  );
}
