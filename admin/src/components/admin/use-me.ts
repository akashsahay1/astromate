'use client';

import { useEffect, useState } from 'react';

export type Me = { fullName?: string; userType?: string; access?: string[]; department?: string };
let cached: Me = {}; // kept between pages so the sidebar doesn't blink; refreshed on every page

/** The signed-in admin or manager. `access` is set for managers only: the modules assigned to them. */
export function useMe(): Me {
  const [me, setMe] = useState<Me>(cached);
  useEffect(() => {
    fetch('/api/auth/check').then(r => (r.ok ? r.json() : {})).then((d: Me) => { cached = d; setMe(d); }).catch(() => {});
  }, []);
  return me;
}

export async function signOut() {
  await fetch('/api/auth/logout', { method: 'POST' }).catch(() => {});
  cached = {};
}
