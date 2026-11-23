import { redirect } from 'next/navigation';

// /orders has no page of its own: open the paid orders list.
export default function OrdersPage() {
  redirect('/orders/complete');
}
