import { managerCanOpenPage } from '@/lib/manager-access';

// Shared admin navigation (client design groups). Used by Sidebar and by Header for the page title.
export type NavItem = { title: string; icon: string; href?: string; children?: { title: string; href: string }[] };

export const NAV_GROUPS: { label: string; items: NavItem[] }[] = [
  // Order, groups and icons follow the client design (AdminPanel.jsx navItems); our extra pages sit as sub-items.
  {
    label: 'MAIN',
    items: [
      { title: 'Overview', icon: '⊞', href: '/dashboard' },
      { title: 'Astrologers', icon: '♉', href: '/accounts/astrologers' },
      { title: 'Rate Requests', icon: '₹', href: '/accounts/rate-requests' },
      { title: 'Pandits', icon: '🕉️', href: '/pandits' },
      { title: 'Bookings', icon: '📋', href: '/bookings' },
      { title: 'Messages', icon: '💬', children: [
        { title: 'Chat Sessions', href: '/sessions/chat' },
        { title: 'Call Sessions', href: '/sessions/call' },
        { title: 'Video Sessions', href: '/sessions/video' },
      ] },
      { title: 'Users', icon: '👤', href: '/accounts/customers' },
      { title: 'Subscription', icon: '💡', href: '/content/mool-yojana' },
      { title: 'Merchandise', icon: '🛍', children: [
        { title: 'All Products', href: '/products' },
        { title: 'Categories', href: '/products/categories' },
        { title: 'Sellers', href: '/sellers' },
        { title: 'Pending Orders', href: '/orders/pending' },
        { title: 'Completed Orders', href: '/orders/complete' },
        { title: 'Order History', href: '/orders/history' },
      ] },
      { title: 'Money', icon: '💰', children: [
        { title: 'Transactions', href: '/finance/transactions' },
        { title: 'Payouts', href: '/finance/payouts' },
        { title: 'Wallets', href: '/finance/wallets' },
        { title: 'Commissions', href: '/finance/commissions' },
      ] },
      { title: 'Blog', icon: '📝', href: '/content/blog' },
    ],
  },
  {
    label: 'SERVICES',
    items: [
      { title: 'Puja Services', icon: '🕉️', href: '/content/puja-services' },
      { title: 'Ved Mantra', icon: '🙏', href: '/content/ved-mantra' },
    ],
  },
  {
    label: 'HOMEPAGE',
    items: [
      { title: 'Home Banners', icon: '🖼', href: '/content/home-banners' },
      { title: 'Home Steps', icon: '🪜', href: '/content/home-steps' },
      { title: 'Testimonials', icon: '💬', href: '/content/testimonials' },
      { title: 'About Us', icon: 'ℹ️', href: '/content/about-us' },
      { title: 'Mano Ya Na Mano', icon: '🪔', href: '/content/mano-ya-na-mano' },
    ],
  },
  {
    label: 'PREFERENCES',
    items: [
      { title: 'Managers', icon: '🏢', href: '/accounts/managers' },
      { title: 'Settings', icon: '⚙', children: [
        { title: 'General', href: '/settings/general' },
        { title: 'Astrologer Options', href: '/settings/astrologers' },
        { title: 'Admins', href: '/accounts/admins' },
        { title: 'Send Notification', href: '/notifications/send' },
        { title: 'Notification History', href: '/notifications/history' },
        { title: 'Notification Preferences', href: '/notifications/preferences' },
        { title: 'Reports', href: '/reports' },
        { title: 'File Cleanup', href: '/maintenance/file-cleanup' },
      ] },
      { title: 'Help Center', icon: '❓', href: '/help' },
    ],
  },
];

/** The menu for this person: managers (access set) see only the pages assigned to them. */
export function navFor(access?: string[]) {
  if (!access) return NAV_GROUPS;
  const can = (href?: string) => !!href && managerCanOpenPage(access, href);
  return NAV_GROUPS
    .map(g => ({ ...g, items: g.items.map(i => ({ ...i, children: i.children?.filter(c => can(c.href)) })).filter(i => (i.children ? i.children.length : can(i.href))) }))
    .filter(g => g.items.length);
}

/** Title for the top bar: the deepest nav entry matching the current path. */
export function navTitle(pathname: string): string {
  let best = '';
  let title = 'Astromate Admin';
  for (const g of NAV_GROUPS) for (const i of g.items) {
    for (const [href, t] of [[i.href, i.title], ...(i.children || []).map(c => [c.href, i.children!.length > 1 ? `${i.title} · ${c.title}` : i.title])] as [string | undefined, string][]) {
      if (href && (pathname === href || pathname.startsWith(href + '/')) && href.length > best.length) { best = href; title = t; }
    }
  }
  if (pathname.startsWith('/accounts/edit-user')) return 'Edit User';
  if (pathname.startsWith('/accounts/add-user')) return 'Add User';
  return title;
}
