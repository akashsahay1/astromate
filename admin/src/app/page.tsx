import { redirect } from 'next/navigation';

// Root: middleware sends signed-in admins from /login on to /dashboard.
export default function HomePage() {
  redirect('/login');
}
