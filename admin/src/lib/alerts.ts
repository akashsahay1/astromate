import DatabaseService from './database';
import NotificationService, { NotificationChannel, NotificationPriority, NotificationType } from './notifications';
import { emailService } from './email-service';
import { ADMIN, genericNotificationEmail } from './email-templates';

/**
 * App alert for one user: a push notification plus an entry in their in-app Notifications list.
 * Fire-and-forget: never throws, never blocks the request that triggered it.
 * `data.type` tells the app where to open on tap (booking / order / product / payout ...).
 */
export function alertUser(userId: string | undefined | null, title: string, body: string, data: Record<string, string> = {},
  type: NotificationType = NotificationType.ACCOUNT_UPDATE): void {
  if (!userId) return;
  (async () => {
    const u = await (await DatabaseService.getCollection('users'))
      .findOne({ user_id: userId }, { projection: { fcm_token: 1, user_type: 1 } });
    if (!u) return;
    await NotificationService.sendToUser(
      { userId, userType: u.user_type as 'customer', fcmToken: u.fcm_token as string | undefined },
      { type, title, body, data, priority: NotificationPriority.HIGH, channels: [NotificationChannel.PUSH] },
    );
  })().catch(e => console.error(`alert to ${userId} failed:`, e));
}

/** Short email to the Astromate team (admin mailbox + admins) for something they need to act on. */
export function alertTeam(title: string, message: string, link?: { label: string; path: string }): void {
  emailService.toAdmins(genericNotificationEmail(title, message, link && { label: link.label, url: `${ADMIN()}${link.path}` }))
    .catch(e => console.error('team alert email failed:', e));
}

/** "15 Dec, 10:00 am" in India time, for alert texts. */
export const shortWhen = (d: unknown) =>
  new Date(d as string).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata' });

/** ₹1,250 */
export const inr = (n: unknown) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;
