import { alertTeam, alertUser, inr, shortWhen } from './alerts';
import { NotificationType } from './notifications';
import type { Booking } from './bookings';

/**
 * Every booking event (puja, mantra jaap, consultation) → who gets an app alert / team email.
 * Emails to the customer and expert on create/assign live in the routes (bookingConfirmedEmail etc.).
 */
export type BookingEvent = 'created' | 'assigned' | 'confirmed' | 'completed' | 'declined' | 'cancelled_by_customer' | 'cancelled_by_admin';

const LABEL = { puja: 'Puja', mantra: 'Mantra jaap', consultation: 'Consultation' } as const;

export function bookingAlert(event: BookingEvent, b: Booking, extra: { reason?: string; refunded?: number; by?: string; previousExpert?: string } = {}): void {
  const kind = LABEL[b.booking_type] ?? 'Booking';
  const what = `${b.service_name || kind} on ${shortWhen(b.scheduled_at)}`;
  const data = { booking_id: b.booking_id, booking_type: b.booking_type };
  const who = b.assigned_username || b.assigned_name || (b.booking_type === 'consultation' ? 'Your astrologer' : 'Your pandit');
  const cust = (title: string, body: string) => alertUser(b.customer_id, title, body, { ...data, for: 'customer' }, NotificationType.BOOKING_UPDATE);
  const expert = (id: string | undefined, title: string, body: string) => alertUser(id, title, body, { ...data, for: 'expert' }, NotificationType.BOOKING_UPDATE);
  const refund = extra.refunded ? ` ${inr(extra.refunded)} has been refunded to your wallet.` : '';

  switch (event) {
    case 'created':
      cust(`${kind} booking received`, `${what}. We'll assign ${b.booking_type === 'consultation' ? 'an astrologer' : 'a pandit'} shortly.`);
      break;
    case 'assigned':
      expert(b.assigned_to, `New ${kind.toLowerCase()} booking`, `${what} for ${b.customer_name || 'a customer'}. Open the app to accept it.`);
      cust(`${kind} booking assigned`, `${who} will take your ${what}.`);
      if (extra.previousExpert && extra.previousExpert !== b.assigned_to) {
        expert(extra.previousExpert, `${kind} booking reassigned`, `${what} has been given to someone else. No action needed.`);
      }
      break;
    case 'confirmed':
      cust(`${kind} confirmed`, `${who} confirmed your ${what}.`);
      break;
    case 'completed':
      cust(`${kind} completed`, `Your ${what} is complete. Thank you for choosing Astromate.`);
      break;
    case 'declined':
      alertTeam(`Booking ${b.booking_id} needs a new ${b.booking_type === 'consultation' ? 'astrologer' : 'pandit'}`,
        `${extra.by || 'The assigned expert'} declined ${kind.toLowerCase()} booking ${b.booking_id} (${what}, customer ${b.customer_name}). Reason: ${extra.reason || '—'}. It is back in Pending.`,
        { label: 'Assign someone', path: '/bookings' });
      break;
    case 'cancelled_by_customer':
      expert(b.assigned_to, `${kind} booking cancelled`, `${b.customer_name || 'The customer'} cancelled ${what}.`);
      alertTeam(`Booking ${b.booking_id} cancelled by the customer`,
        `${b.customer_name} cancelled ${kind.toLowerCase()} booking ${b.booking_id} (${what}).${extra.refunded ? ` Refunded ${inr(extra.refunded)} to their wallet.` : ''}`,
        { label: 'View bookings', path: '/bookings' });
      break;
    case 'cancelled_by_admin':
      cust(`${kind} booking cancelled`, `Your ${what} was cancelled.${extra.reason ? ` Reason: ${extra.reason}.` : ''}${refund}`);
      expert(b.assigned_to, `${kind} booking cancelled`, `${what} for ${b.customer_name || 'a customer'} was cancelled by Astromate.`);
      break;
  }
}
