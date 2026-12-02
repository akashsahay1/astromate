// Render every email template with sample data: node scripts/render-email-previews.ts <out.json>
import * as T from '../src/lib/email-templates.ts';
import { writeFileSync } from 'node:fs';

const items = [{ product_name: 'Rudraksha Mala (5 Mukhi)', quantity: 1, price: 1499 }, { product_name: 'Yellow Sapphire Ring', quantity: 1, price: 3200 }];
const addr = { full_name: 'Priya Sharma', address_line_1: '42 Lotus Residency, MG Road', city: 'Pune', state: 'Maharashtra', postal_code: '411001' };
const order = { order_number: 'AM-10482', items, subtotal: 4699, shipping_cost: 0, total_amount: 4699, payment_method: 'razorpay', shipping_address: addr };
const booking = { booking_id: 'BK-2031', booking_type: 'puja', service_name: 'Satyanarayan Puja', scheduled_at: '2026-12-12T10:30:00+05:30', amount: 2100, payment_status: 'paid', address: '42 Lotus Residency, Pune', customer_name: 'Priya Sharma', assigned_name: 'Pandit Ravi Shastri', notes: 'Family of 6, ground floor' };

const E: [string, string, string, T.Mail][] = [
  ['Sign-up', 'Welcome — customer', 'Customer', T.welcomeEmail({ name: 'Priya', user_type: 'customer' })],
  ['Sign-up', 'Welcome — astrologer', 'Astrologer', T.welcomeEmail({ name: 'Hena Devi', user_type: 'astrologer' })],
  ['Sign-up', 'Welcome — pandit', 'Pandit', T.welcomeEmail({ name: 'Ravi Shastri', user_type: 'pandit' })],
  ['Sign-up', 'Welcome — seller', 'Seller', T.welcomeEmail({ name: 'Shubh Gems', user_type: 'merch' })],
  ['Sign-up', 'Verification code (OTP)', 'All users', T.otpEmail('482913')],
  ['Sign-up', 'Profile received — under review', 'Astrologer / pandit / seller · NEW', T.profileSubmittedEmail({ name: 'Ravi Shastri', user_type: 'pandit' })],
  ['Sign-up', 'Approved — astrologer', 'Astrologer', T.expertDecisionEmail({ name: 'Hena Devi', user_type: 'astrologer' }, 'verified')],
  ['Sign-up', 'Approved — pandit', 'Pandit', T.expertDecisionEmail({ name: 'Ravi Shastri', user_type: 'pandit' }, 'verified')],
  ['Sign-up', 'Approved — seller', 'Seller', T.expertDecisionEmail({ name: 'Shubh Gems', user_type: 'merch' }, 'verified')],
  ['Sign-up', 'Needs changes', 'Astrologer / pandit / seller', T.expertDecisionEmail({ name: 'Hena Devi', user_type: 'astrologer' }, 'rejected', 'Please upload a clear PAN card photo and add at least two languages.')],
  ['Account', 'Reset password', 'All users', T.passwordResetEmail('Priya', 'https://astromate.online/reset-password?token=3f9c1a7e')],
  ['Account', 'Password changed', 'All users · NEW', T.passwordChangedEmail('Priya', new Date('2026-12-02T12:40:00+05:30'))],
  ['Account', 'Account closed', 'All users', T.accountClosedEmail('Priya', 'Repeated policy violations in chats')],
  ['Events', 'Wallet top-up receipt', 'Customer · NEW', T.walletRechargedEmail({ name: 'Priya', amount: 500, balance: 742, transactionId: 'TXN-8F2K91', at: new Date('2026-12-02T12:40:00+05:30') })],
  ['Events', 'Order confirmed', 'Customer · NEW (server-side)', T.orderConfirmedEmail('Priya', order)],
  ['Events', 'Order shipped', 'Customer', T.orderStatusEmail({ customerName: 'Priya', orderNumber: 'AM-10482', newStatus: 'shipped', orderDate: '2 Dec 2026', totalAmount: 4699, trackingNumber: 'DTDC 7Z4418820', items })],
  ['Events', 'Order cancelled', 'Customer', T.orderStatusEmail({ customerName: 'Priya', orderNumber: 'AM-10482', newStatus: 'cancelled', orderDate: '2 Dec 2026', totalAmount: 4699, items })],
  ['Events', 'New order to ship', 'Seller', T.sellerNewOrderEmail({ sellerName: 'Shubh Gems', orderNumber: 'AM-10482', items, city: 'Pune' })],
  ['Events', 'Product approved', 'Seller', T.productReviewEmail({ name: 'Shubh Gems' }, { name: 'Yellow Sapphire Ring' }, 'approved')],
  ['Events', 'Product not approved', 'Seller', T.productReviewEmail({ name: 'Shubh Gems' }, { name: 'Yellow Sapphire Ring' }, 'rejected', 'Photos are blurry. Please upload at least 3 clear photos on a plain background.')],
  ['Events', 'Booking received', 'Customer · NEW', T.bookingConfirmedEmail('Priya', booking)],
  ['Events', 'Booking assigned', 'Customer · NEW', T.bookingAssignedCustomerEmail('Priya', booking)],
  ['Events', 'Booking assigned to you', 'Pandit / astrologer · NEW', T.bookingAssignedExpertEmail('Ravi Shastri', booking)],
  ['Admin', 'New sign-up', 'Admins', T.adminSignupEmail({ name: 'Ravi Shastri', email: 'ravi@example.com', phone: '+91 98200 11223', user_type: 'pandit', createdAt: '2026-12-02T11:15:00+05:30' })],
  ['Admin', 'Profile ready for review', 'Admins', T.adminProfileSubmittedEmail({ name: 'Hena Devi', email: 'hena@example.com', phone: '+91 99300 44556', user_type: 'astrologer', userId: 'AST123', experience: 8, skills: 'Tarot Reading, Numerology', languages: 'Hindi, English' })],
  ['Admin', 'Seller ready for review', 'Admins · NEW wording', T.adminProfileSubmittedEmail({ name: 'Aman Jain', business_name: 'Shubh Gems', email: 'shubhgems@example.com', phone: '+91 98111 22334', user_type: 'merch' })],
  ['Admin', 'Review decision', 'Admins', T.adminExpertDecisionEmail({ name: 'Hena Devi', email: 'hena@example.com', user_type: 'astrologer' }, 'rejected', 'PAN photo unclear', 'Akash')],
  ['Admin', 'New paid order', 'Admins · NEW', T.adminNewOrderEmail({ ...order, customerName: 'Priya Sharma', customerEmail: 'priya@example.com' })],
  ['Admin', 'Order status changed', 'Admins', T.adminOrderStatusEmail({ customerName: 'Priya Sharma', customerEmail: 'priya@example.com', orderNumber: 'AM-10482', oldStatus: 'confirmed', newStatus: 'shipped', totalAmount: 4699, itemsCount: 2, trackingNumber: 'DTDC 7Z4418820' })],
  ['Admin', 'Bulk order update', 'Admins', T.adminBulkOrdersEmail(14, 'shipped')],
  ['Admin', 'New booking — assign', 'Admins · NEW', T.adminNewBookingEmail({ ...booking, payment_status: 'paid', customer_phone: '+91 98765 01234' })],
  ['Admin', 'Chat reported', 'Admins', T.adminChatReportedEmail({ reportedName: 'Astro Vikram', reportedId: 'AST552', reporterName: 'Priya Sharma', reporterId: 'CUS1042', reporterType: 'customer', reason: 'abusive', details: 'Used rude language when I asked about refunds.', sessionId: 'CH-77120', messages: 20 })],
  ['Admin', 'Support ticket', 'Admins', T.adminSupportTicketEmail({ fromName: 'Manager Neha', fromId: 'ADM004', fromEmail: 'neha@astromate.online', priority: 'high', subject: 'Payout export is empty for November', description: 'The payouts CSV for November downloads with only the header row.\nCan someone check?', ticketId: 'TK-3301' })],
];
writeFileSync(process.argv[2], JSON.stringify(E.map(([group, name, who, m]) => ({ group, name, who, subject: m.subject, html: m.html }))));
console.log(`${E.length} emails rendered`);
