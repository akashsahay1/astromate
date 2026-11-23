'use client';

import { Suspense } from 'react';
import { useSearchParams } from 'next/navigation';
import UserListPage from '../_user-list';

// The top-bar search lands here as ?search=… (key re-mounts the list when a new search arrives)
function Customers() {
  const q = useSearchParams()?.get('search') || '';
  return <UserListPage key={q} type="customer" initialSearch={q} />;
}

export default function CustomersPage() {
  return <Suspense><Customers /></Suspense>;
}
