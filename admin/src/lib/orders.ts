import type { Document, WithId } from 'mongodb';
import DatabaseService from '@/lib/database';
import NotificationService from '@/lib/notifications';
import { emailService } from '@/lib/email-service';
import { orderConfirmedEmail, adminNewOrderEmail } from '@/lib/email-templates';
import { alertTeam, alertUser, inr } from './alerts';
import { NotificationType } from './notifications';

/**
 * Mark a shop order paid exactly once, then take the stock and clear the cart.
 * Stock and cart are only touched for paid orders, so abandoned/failed checkouts leave both alone.
 */
export async function markOrderPaid(order: WithId<Document>, paymentId: string): Promise<boolean> {
  const orders = await DatabaseService.getCollection('orders');
  const res = await orders.updateOne(
    { _id: order._id, payment_status: { $ne: 'paid' } },
    { $set: { payment_status: 'paid', payment_id: paymentId, status: 'confirmed', confirmed_at: new Date(), updated_at: new Date() } },
  );
  if (res.modifiedCount === 0) return false;

  const products = await DatabaseService.getCollection('products');
  for (const item of order.items || []) {
    // ponytail: paid orders are honoured even if this takes stock below zero; admin restocks/refunds
    await products.updateOne({ product_id: item.product_id }, { $inc: { stock_quantity: -Number(item.quantity) }, $set: { updated_at: new Date() } });
  }
  await (await DatabaseService.getCollection('cart_items')).deleteMany({ user_id: order.user_id });
  // sellers hear about their items right away (not awaited: never delays or fails the payment)
  NotificationService.sendSellerNewOrderNotifications(order as Parameters<typeof NotificationService.sendSellerNewOrderNotifications>[0]).catch(e => console.error('seller notify', e));
  emailOrderPaid(order).catch(e => console.error('order paid emails failed:', e));
  orderStatusAlert(order, 'confirmed');
  return true;
}

/** Receipt to the customer + "new paid order" to the admins. */
async function emailOrderPaid(order: WithId<Document>) {
  const customer = await (await DatabaseService.getCollection('users')).findOne({ user_id: order.user_id }, { projection: { full_name: 1, email_address: 1 } });
  const o = order as unknown as Parameters<typeof orderConfirmedEmail>[1];
  const name = String(customer?.full_name || order.shipping_address?.full_name || 'there');
  await Promise.all([
    emailService.send(customer?.email_address, orderConfirmedEmail(name, o)),
    emailService.toAdmins(adminNewOrderEmail({ ...o, customerName: name, customerEmail: customer?.email_address })),
  ]);
}

/**
 * Customer cancels their own order. Allowed until it ships. Wallet-paid orders are refunded to the
 * wallet; Razorpay-paid orders are flagged for an admin refund. Stock is returned for paid orders.
 */
export async function cancelOrderByCustomer(order: WithId<Document>, reason?: string):
  Promise<{ ok: true; refundedToWallet: number } | { ok: false; message: string }> {
  const orders = await DatabaseService.getCollection('orders');
  const res = await orders.updateOne(
    // also blocked once a seller has shipped any of their items
    { _id: order._id, status: { $nin: ['shipped', 'out_for_delivery', 'delivered', 'cancelled', 'refunded'] }, 'items.fulfilment_status': { $nin: ['shipped', 'delivered'] } },
    { $set: {
      status: 'cancelled', cancelled_at: new Date(), updated_at: new Date(),
      ...(reason && { cancellation_reason: reason }),
      ...(order.payment_status === 'paid' && order.payment_method !== 'wallet' && { refund_status: 'pending' }),
    } },
  );
  if (res.modifiedCount === 0) return { ok: false, message: `Order cannot be cancelled as it is already ${order.status}` };

  let refundedToWallet = 0;
  if (order.payment_status === 'paid') {
    const products = await DatabaseService.getCollection('products');
    for (const item of order.items || []) {
      await products.updateOne({ product_id: item.product_id }, { $inc: { stock_quantity: Number(item.quantity) }, $set: { updated_at: new Date() } });
    }
    if (order.payment_method === 'wallet') {
      refundedToWallet = Number(order.total_amount);
      await (await DatabaseService.getCollection('users')).updateOne({ user_id: order.user_id }, { $inc: { wallet_balance: refundedToWallet }, $currentDate: { updated_at: true } });
      await orders.updateOne({ _id: order._id }, { $set: { payment_status: 'refunded', refund_status: 'completed' } });
      await (await DatabaseService.getCollection('transactions')).insertOne({
        transaction_id: `txn_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
        user_id: order.user_id, user_type: 'customer', transaction_type: 'refund', amount: refundedToWallet, ...(order.gst_mode ? { gst_mode: order.gst_mode } : { gst_rate: order.gst_rate, gst_amount: order.tax_amount }),
        description: `Refund for cancelled order ${order.order_number}`, order_id: String(order._id),
        payment_method: 'wallet', status: 'completed', created_at: new Date(), updated_at: new Date(),
      });
    }
  }
  const pendingRefund = order.payment_status === 'paid' && order.payment_method !== 'wallet';
  alertTeam(`Order ${order.order_number} cancelled by the customer`,
    `The customer cancelled order ${order.order_number} (${inr(order.total_amount)}).${reason ? ` Reason: ${reason}.` : ''}${pendingRefund ? ' It was paid online: refund it from the order page.' : refundedToWallet ? ` ${inr(refundedToWallet)} went back to their wallet.` : ''}`,
    { label: 'Open orders', path: '/orders' });
  for (const sellerId of new Set((order.items || []).map((i: Document) => i.seller_id).filter(Boolean))) {
    alertUser(String(sellerId), 'Order cancelled', `Order ${order.order_number} was cancelled by the customer. Don't ship it.`,
      { order_id: String(order._id), order_number: String(order.order_number || '') }, NotificationType.ORDER_UPDATE);
  }
  return { ok: true, refundedToWallet };
}

const ORDER_TEXT: Record<string, string> = {
  confirmed: 'is confirmed', processing: 'is being prepared', packed: 'is packed', shipped: 'has been shipped',
  out_for_delivery: 'is out for delivery', delivered: 'has been delivered', cancelled: 'was cancelled', refunded: 'has been refunded',
};
/** App alert to the customer when their order changes status (emails are sent separately). */
export function orderStatusAlert(order: Document, status: string, tracking?: string): void {
  const text = ORDER_TEXT[status];
  if (!text) return;
  const t = status === 'shipped' && (tracking || order.tracking_number) ? ` Tracking number: ${tracking || order.tracking_number}.` : '';
  alertUser(String(order.user_id), `Order ${text}`, `Your order ${order.order_number} ${text}.${t}`,
    { order_id: String(order._id), order_number: String(order.order_number || '') }, NotificationType.ORDER_UPDATE);
}
