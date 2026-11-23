'use client';

import React, { useEffect } from 'react';
import Header from './Header';
import Sidebar from './Sidebar';
import { ConfirmHost, ToastHost } from '@/components/ds';

interface AdminLayoutProps {
  children: React.ReactNode;
  pageTitle: string;
  pageDescription?: string;
  breadcrumbs?: Array<{ label: string; href?: string; active?: boolean }>;
}

// Client design shell: fixed white sidebar + top bar with the page title; page content on #F4F6F8.
export default function AdminLayout({ children, pageTitle, pageDescription, breadcrumbs = [] }: AdminLayoutProps) {
  useEffect(() => {
    document.body.className = 'am-body';
  }, []);

  return (
    <div className="am-shell">
      <Sidebar />
      <div className="am-main">
        <Header title={pageTitle} />
        <main className="am-content">
          {(pageDescription || breadcrumbs.length > 1) && (
            <div className="am-pagehead">
              {breadcrumbs.length > 1 && (
                <nav aria-label="breadcrumb" className="am-crumbs">
                  {breadcrumbs.map((c, i) => (
                    <span key={i}>
                      {i > 0 && <span className="am-crumb-sep">›</span>}
                      {c.href && !c.active ? <a href={c.href}>{c.label}</a> : <span aria-current={c.active ? 'page' : undefined}>{c.label}</span>}
                    </span>
                  ))}
                </nav>
              )}
              {pageDescription && <p className="am-pagedesc">{pageDescription}</p>}
            </div>
          )}
          {children}
          <footer className="ds-footer">
            <span>© {new Date().getFullYear()} Astromate (Powered by NAAMRE SERVICES (OPC) PRIVATE LIMITED). All Rights Reserved</span>
            <nav aria-label="Footer">
              <a href="https://astromate.online/" target="_blank" rel="noreferrer">Website</a>
              <a href="https://astromate.online/contact" target="_blank" rel="noreferrer">Contact</a>
              <a href="https://astromate.online/privacy-policy" target="_blank" rel="noreferrer">Privacy Policy</a>
            </nav>
          </footer>
        </main>
        <ToastHost />
        <ConfirmHost />
      </div>
    </div>
  );
}
