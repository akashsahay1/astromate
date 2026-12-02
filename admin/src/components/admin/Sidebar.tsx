'use client';

import Link from 'next/link';
import Image from 'next/image';
import { usePathname, useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';
import { NAV_GROUPS } from './nav';

// Client design (Lovable AdminPanel.jsx): white sidebar, grouped sections, indigo active pill.
export default function Sidebar({ open: openProp, onClose: onCloseProp }: { open?: boolean; onClose?: () => void }) {
  const [openEvt, setOpenEvt] = useState(false);
  useEffect(() => {
    const o = () => setOpenEvt(true);
    window.addEventListener('am-menu-open', o);
    return () => window.removeEventListener('am-menu-open', o);
  }, []);
  const open = openProp || openEvt;
  const onClose = () => { setOpenEvt(false); onCloseProp?.(); };
  const pathname = usePathname() || '';
  const router = useRouter();
  const [me, setMe] = useState<{ fullName?: string; userType?: string }>({});
  const isActive = (href: string) => pathname === href || pathname.startsWith(href + '/') ||
    // edit/detail pages under accounts belong to their list
    (href === '/accounts/astrologers' && pathname.startsWith('/accounts/edit-user'));
  const [expanded, setExpanded] = useState<Record<string, boolean>>({});

  useEffect(() => {
    fetch('/api/auth/check').then(r => (r.ok ? r.json() : {})).then(setMe).catch(() => {});
  }, []);
  const isManager = me.userType === 'manager';

  const logout = async () => {
    await fetch('/api/auth/logout', { method: 'POST' }).catch(() => {});
    router.push('/login');
  };

  return (
    <>
    {openEvt && <div className="am-scrim" onClick={onClose} aria-hidden />}
    <aside className={`am-sidebar ${open ? 'is-open' : ''}`} aria-label="Admin navigation">
      <Link href="/dashboard" className="am-brand" onClick={onClose}>
        <Image src="/logo-mark.png" alt="" width={40} height={30} priority />
        <Image src="/logo-wordmark.png" alt="Astromate" width={125} height={16} priority />
      </Link>
      <nav className="am-nav">
        {NAV_GROUPS.map(g => {
          const items = g.items.filter(i => !(isManager && i.adminOnly));
          return (
            <div key={g.label} className="am-group">
              <div className="am-group-label">{g.label}</div>
              {items.map(item => {
                if (!item.children) {
                  return (
                    <Link key={item.title} href={item.href!} onClick={onClose}
                      className={`am-item ${isActive(item.href!) ? 'is-active' : ''}`} aria-current={isActive(item.href!) ? 'page' : undefined}>
                      <span className="am-icon" aria-hidden>{item.icon}</span>{item.title}
                    </Link>
                  );
                }
                const kids = item.children.filter(c => !(isManager && c.adminOnly));
                const childActive = kids.some(c => isActive(c.href));
                const isOpen = expanded[item.title] ?? childActive;
                return (
                  <div key={item.title}>
                    <button type="button" className={`am-item ${childActive ? 'is-parent-active' : ''}`} aria-expanded={isOpen}
                      onClick={() => setExpanded(e => ({ ...e, [item.title]: !isOpen }))}>
                      <span className="am-icon" aria-hidden>{item.icon}</span>{item.title}
                      <span className={`am-caret ${isOpen ? 'is-open' : ''}`} aria-hidden>›</span>
                    </button>
                    {isOpen && (
                      <div className="am-sub">
                        {kids.map(c => (
                          <Link key={c.href} href={c.href} onClick={onClose}
                            className={`am-subitem ${isActive(c.href) ? 'is-active' : ''}`} aria-current={isActive(c.href) ? 'page' : undefined}>
                            {c.title}
                          </Link>
                        ))}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          );
        })}
      </nav>
      <div className="am-me">
        <div className="am-avatar am-avatar-gold">{(me.fullName || 'A').charAt(0).toUpperCase()}</div>
        <div className="am-me-text">
          <strong>{me.fullName || '…'}</strong>
          <span>{me.userType === 'manager' ? 'Manager' : 'Super Admin'}</span>
        </div>
        <button type="button" className="am-logout" onClick={logout} title="Log out" aria-label="Log out">↪</button>
      </div>
    </aside>
    </>
  );
}
