'use client';

import { getCSRFToken } from './csrf';

// One fetch helper for the admin pages: JSON in/out, CSRF header on writes, readable errors.
export class ApiError extends Error {
  constructor(message: string, public status: number, public data?: unknown) { super(message); }
}

export async function csrf(): Promise<string | null> {
  let t = getCSRFToken();
  if (!t) {
    try {
      const d = await (await fetch('/api/csrf')).json();
      if (d?.csrfToken) { localStorage.setItem('csrf-token', d.csrfToken); t = d.csrfToken; }
    } catch { /* request will fail with a clear message */ }
  }
  return t;
}

export async function api<T = Record<string, unknown>>(path: string, opts: { method?: string; body?: unknown; form?: FormData } = {}): Promise<T> {
  const method = opts.method ?? (opts.body || opts.form ? 'POST' : 'GET');
  const headers: Record<string, string> = {};
  if (method !== 'GET') {
    const t = await csrf();
    if (t) headers['x-csrf-token'] = t;
  }
  if (opts.body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(path, { method, headers, body: opts.form ?? (opts.body !== undefined ? JSON.stringify(opts.body) : undefined) });
  let data: unknown = null;
  try { data = await res.json(); } catch { /* empty body */ }
  if (res.status === 401) { window.location.href = '/login'; }
  if (!res.ok || (data && typeof data === 'object' && (data as { success?: boolean }).success === false)) {
    const d = (data || {}) as { message?: string; error?: string };
    throw new ApiError(d.message || d.error || `Request failed (${res.status})`, res.status, data);
  }
  return data as T;
}

export const qs = (o: Record<string, string | number | boolean | undefined | null>) =>
  new URLSearchParams(Object.entries(o).filter(([, v]) => v !== undefined && v !== null && v !== '').map(([k, v]) => [k, String(v)])).toString();
