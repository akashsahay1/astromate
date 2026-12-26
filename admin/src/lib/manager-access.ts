// Which pages a manager may open. An administrator ticks modules on the Managers page (users.manager_access);
// middleware.ts enforces them on every page and API, the sidebar only hides the rest.
// Pure data + functions: imported by the edge middleware, API routes and client components.
export type ManagerModule = {
  id: string; label: string; icon: string; desc: string;
  pages: string[];      // page path prefixes
  apis?: string[];      // API path prefixes that belong to this module alone
  userType?: string;    // accounts (users.user_type) this module manages
};

// First nine, their order and icons: the client's design (AdminPanel.jsx MANAGER_MODULES). The rest are our extra pages.
export const MANAGER_MODULES: ManagerModule[] = [
  { id: 'Astrologers', label: 'Astrologers', icon: '♉', desc: 'Profiles, approvals, rate requests & options', userType: 'astrologer',
    pages: ['/accounts/astrologers', '/accounts/rate-requests', '/settings/astrologers'], apis: ['/api/admin/rate-requests', '/api/astrologer-options'] },
  { id: 'Pandits', label: 'Pandits', icon: '🕉️', desc: 'Pandit profiles & approvals', userType: 'pandit', pages: ['/pandits'], apis: ['/api/admin/pandits'] },
  { id: 'Bookings', label: 'Bookings', icon: '📋', desc: 'View, assign & manage bookings', pages: ['/bookings'], apis: ['/api/admin/bookings'] },
  { id: 'Users', label: 'Users', icon: '👥', desc: 'Customer accounts & profiles', userType: 'customer', pages: ['/accounts/customers'] },
  { id: 'Subscription', label: 'Subscription', icon: '💡', desc: 'Consultation plans', pages: ['/content/mool-yojana'], apis: ['/api/admin/site/mool_yojana'] },
  { id: 'Merchandise', label: 'Merchandise', icon: '🛍️', desc: 'Products, sellers & orders', userType: 'merch', pages: ['/products', '/sellers', '/orders'],
    apis: ['/api/admin/products', '/api/admin/orders', '/api/payments/razorpay/refund'] },
  { id: 'Blog', label: 'Blog', icon: '📝', desc: 'Publish & manage blog posts', pages: ['/content/blog'], apis: ['/api/admin/site/blog_posts'] },
  { id: 'PujaServices', label: 'Puja Services', icon: '🪔', desc: 'Puja service listings', pages: ['/content/puja-services'], apis: ['/api/admin/site/pooja_services'] },
  { id: 'VedMantra', label: 'Ved Mantra', icon: '🙏', desc: 'Mantra jaap packages', pages: ['/content/ved-mantra'], apis: ['/api/admin/site/mantra_services'] },
  { id: 'Messages', label: 'Messages', icon: '💬', desc: 'Chat, call & video sessions', pages: ['/sessions'], apis: ['/api/sessions'] },
  { id: 'Money', label: 'Money', icon: '💰', desc: 'Transactions, payouts, wallets & commissions', pages: ['/finance'], apis: ['/api/finance'] },
  { id: 'Homepage', label: 'Homepage', icon: '🖼', desc: 'Banners, steps, testimonials, About Us & Mano Ya Na Mano',
    pages: ['/content/home-banners', '/content/home-steps', '/content/testimonials', '/content/about-us', '/content/mano-ya-na-mano'],
    apis: ['/api/admin/home-banners', '/api/admin/site/homepage_steps', '/api/admin/site/testimonials', '/api/admin/site/about_sections', '/api/admin/site/mano_beliefs'] },
  { id: 'Notifications', label: 'Notifications', icon: '🔔', desc: 'Send notifications & see history', pages: ['/notifications'], apis: ['/api/notifications'] },
  { id: 'Reports', label: 'Reports', icon: '📊', desc: 'Platform reports', pages: ['/reports'], apis: ['/api/reports'] },
  { id: 'HelpCenter', label: 'Help Center', icon: '❓', desc: 'Support tickets', pages: ['/help'], apis: ['/api/admin/support-tickets'] },
];

const under = (path: string, prefixes: string[]) => prefixes.some(p => path === p || path.startsWith(p + '/'));
const given = (access: string[]) => MANAGER_MODULES.filter(m => access.includes(m.id));

/** Known module ids only, no duplicates, in display order. */
export const cleanAccess = (v: unknown): string[] =>
  Array.isArray(v) ? MANAGER_MODULES.map(m => m.id).filter(id => v.includes(id)) : [];

/** May a manager with this access work on accounts of this type? Never managers or administrators. */
export const canManageType = (access: string[], userType: unknown) => given(access).some(m => !!m.userType && m.userType === userType);

/** Everything not listed here is closed to managers (Managers, Admins, General settings, File cleanup…). */
export function managerCanOpenPage(access: string[], path: string): boolean {
  if (under(path, ['/', '/login', '/dashboard'])) return true;
  const mods = given(access);
  if (under(path, ['/accounts/edit-user', '/accounts/add-user'])) return mods.some(m => m.userType); // the API checks the account's type
  return mods.some(m => under(path, m.pages));
}

// Own session + things every page needs; they hold no business data
const OPEN_APIS = ['/api/auth', '/api/csrf', '/api/public', '/api/health', '/api/internal', '/api/astrologer-options/active', '/api/media'];
const ACCOUNT_APIS = ['/api/users', '/api/admin/experts'];

export function managerCanCallApi(access: string[], path: string, method: string, listType: string | null): boolean {
  if (under(path, OPEN_APIS) && path !== '/api/media/register-external') return true;
  if (method === 'POST' && path === '/api/reports/errors') return true; // the browser's own error reports
  if (method === 'GET' && path === '/api/astrologer-options') return true; // skill/language names, public in the app too
  const mods = given(access);
  if (path === '/api/users') return canManageType(access, listType); // ?type=astrologer etc.; no type = everyone = closed
  if (under(path, ACCOUNT_APIS)) return mods.some(m => m.userType); // these routes check each account (lib/staff-access.ts)
  // image library for content, products and profile photos; deleting files stays with administrators
  if (path === '/api/admin/media') return method === 'GET' && mods.length > 0;
  if (path === '/api/admin/media/upload') return mods.length > 0;
  return mods.some(m => under(path, m.apis ?? []));
}
