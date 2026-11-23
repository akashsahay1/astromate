import { emailService } from './email-service';
import admin from 'firebase-admin';
import DatabaseService from './database';
import { ObjectId } from 'mongodb';

/**
 * Get Firebase App - initializes from environment variables if not already done
 * Handles Next.js RSC context where module state may not persist
 */
export function getFirebaseApp(): admin.app.App | null {
  try {
    // Check for required environment variables first
    const projectId = process.env.FIREBASE_PROJECT_ID;
    const clientEmail = process.env.FIREBASE_CLIENT_EMAIL;
    const privateKey = process.env.FIREBASE_PRIVATE_KEY;

    if (!projectId || !clientEmail || !privateKey) {
      console.error('❌ Firebase: Missing environment variables');
      return null;
    }

    // Always try to get existing app first (handles Next.js RSC context)
    try {
      const existingApp = admin.app();
      // App exists, return it
      return existingApp;
    } catch {
      // No existing app, need to initialize
    }

    // Parse private key - handle both escaped (\n as literal) and actual newlines
    let parsedPrivateKey = privateKey;
    if (privateKey.includes('\\n')) {
      parsedPrivateKey = privateKey.replace(/\\n/g, '\n');
    }
    parsedPrivateKey = parsedPrivateKey.replace(/^["']|["']$/g, '');

    // Build service account credentials
    const serviceAccount = {
      type: 'service_account',
      project_id: projectId,
      private_key_id: process.env.FIREBASE_PRIVATE_KEY_ID,
      private_key: parsedPrivateKey,
      client_email: clientEmail,
      client_id: process.env.FIREBASE_CLIENT_ID,
      auth_uri: process.env.FIREBASE_AUTH_URI || 'https://accounts.google.com/o/oauth2/auth',
      token_uri: process.env.FIREBASE_TOKEN_URI || 'https://oauth2.googleapis.com/token',
      auth_provider_x509_cert_url: process.env.FIREBASE_AUTH_PROVIDER_CERT_URL || 'https://www.googleapis.com/oauth2/v1/certs',
      client_x509_cert_url: process.env.FIREBASE_CLIENT_CERT_URL,
      universe_domain: 'googleapis.com'
    };

    // Initialize new app with credentials
    const app = admin.initializeApp({
      credential: admin.credential.cert(serviceAccount as admin.ServiceAccount)
    });

    console.log('🔥 [NOTIFICATIONS] Firebase Admin SDK initialized for project:', projectId);
    return app;
  } catch (error) {
    console.error('❌ Firebase Admin initialization error:', error);
    return null;
  }
}


// Notification types
export enum NotificationType {
  CHAT_MESSAGE = 'chat_message',
  CALL_REQUEST = 'call_request',
  CALL_ACCEPTED = 'call_accepted',
  CALL_REJECTED = 'call_rejected',
  PAYMENT_SUCCESS = 'payment_success',
  PAYMENT_FAILED = 'payment_failed',
  ORDER_PLACED = 'order_placed',
  ORDER_SHIPPED = 'order_shipped',
  ORDER_DELIVERED = 'order_delivered',
  SELLER_NEW_ORDER = 'seller_new_order',
  ASTROLOGER_APPROVED = 'astrologer_approved',
  ASTROLOGER_REJECTED = 'astrologer_rejected',
  WALLET_RECHARGED = 'wallet_recharged',
  WITHDRAWAL_PROCESSED = 'withdrawal_processed',
  SESSION_STARTED = 'session_started',
  SESSION_ENDED = 'session_ended',
  SYSTEM_MAINTENANCE = 'system_maintenance',
  PROMOTIONAL = 'promotional'
}

// Notification channels
export enum NotificationChannel {
  PUSH = 'push',
  EMAIL = 'email',
  IN_APP = 'in_app'
}

// Notification priority
export enum NotificationPriority {
  LOW = 'low',
  NORMAL = 'normal',
  HIGH = 'high',
  URGENT = 'urgent'
}

interface NotificationData {
  type: NotificationType;
  title: string;
  body: string;
  data?: Record<string, unknown>;
  imageUrl?: string;
  actionUrl?: string;
  priority?: NotificationPriority;
  channels?: NotificationChannel[];
  scheduleAt?: Date;
}

interface NotificationTarget {
  userId: string;
  userType: 'customer' | 'astrologer' | 'administrator';
  fcmToken?: string;
  email?: string;
  preferences?: NotificationPreferences;
}

interface NotificationPreferences {
  push_enabled: boolean;
  email_enabled: boolean;
  chat_notifications: boolean;
  call_notifications: boolean;
  payment_notifications: boolean;
  order_notifications: boolean;
  promotional_notifications: boolean;
  system_notifications: boolean;
}

interface EmailTemplate {
  templateId?: string;
  subject: string;
  htmlContent: string;
  textContent?: string;
}

export class NotificationService {
  
  /**
   * Send notification to a single user
   */
  static async sendToUser(target: NotificationTarget, notification: NotificationData): Promise<boolean> {
    try {

      // Store notification in database
      await this.storeNotification(target, notification);

      // Get user preferences
      const preferences = await this.getUserPreferences(target.userId);
      
      // Determine which channels to use
      const channels = notification.channels || [NotificationChannel.PUSH, NotificationChannel.EMAIL];
      
      const results = await Promise.allSettled([
        // Send push notification
        channels.includes(NotificationChannel.PUSH) && preferences.push_enabled 
          ? this.sendPushNotification(target, notification)
          : Promise.resolve(false),
        
        // Send email notification
        channels.includes(NotificationChannel.EMAIL) && preferences.email_enabled 
          ? this.sendEmailNotification(target, notification)
          : Promise.resolve(false)
      ]);

      const successCount = results.filter(result => 
        result.status === 'fulfilled' && result.value === true
      ).length;

      return successCount > 0;

    } catch (error) {
      console.error('Error sending notification:', error);
      return false;
    }
  }

  /**
   * Send push notification via Firebase FCM
   */
  static async sendPushNotification(target: NotificationTarget, notification: NotificationData): Promise<boolean> {
    try {
      const app = getFirebaseApp();
      if (!app || !target.fcmToken) {
        return false;
      }

      // Check notification type preferences
      if (!this.isNotificationTypeEnabled(target.preferences, notification.type)) {
        return false;
      }

      // Check if this is a call notification (requires special handling)
      const isCallNotification = notification.type === NotificationType.CALL_REQUEST;

      // Convert data values to strings (FCM requires string values)
      const stringifiedData: Record<string, string> = {};
      if (notification.data) {
        for (const [key, value] of Object.entries(notification.data)) {
          stringifiedData[key] = typeof value === 'string' ? value : JSON.stringify(value);
        }
      }
      stringifiedData['type'] = notification.type;
      stringifiedData['userId'] = target.userId;

      const message: admin.messaging.Message = {
        token: target.fcmToken,
        notification: {
          title: notification.title,
          body: notification.body,
          imageUrl: notification.imageUrl
        },
        data: stringifiedData,
        android: {
          priority: isCallNotification ? 'high' : this.getAndroidMessagePriority(notification.priority),
          ttl: isCallNotification ? 30000 : 3600000, // 30 seconds for calls, 1 hour for others
          notification: {
            channelId: isCallNotification ? 'incoming_calls' : this.getNotificationChannelId(notification.type),
            priority: isCallNotification ? 'max' : this.getAndroidNotificationPriority(notification.priority),
            defaultSound: true,
            defaultVibrateTimings: true,
            // For incoming calls, show as full screen intent
            ...(isCallNotification && { visibility: 'public' as const })
          }
        },
        apns: {
          headers: {
            'apns-priority': isCallNotification ? '10' : '5', // 10 = immediate, 5 = normal
            // Always 'alert': FCM can't deliver 'voip' pushes (those need a PushKit token sent straight to APNs)
            'apns-push-type': 'alert'
          },
          payload: {
            aps: {
              alert: {
                title: notification.title,
                body: notification.body
              },
              badge: 1,
              sound: 'default', // ponytail: no custom ringtone bundled in the app yet
              category: notification.type,
              'content-available': 1, // Wake up app in background
              'mutable-content': 1, // Allow notification service extension to modify
              // 'critical' needs a special Apple entitlement we don't have; time-sensitive breaks through Focus
              ...(isCallNotification && { 'interruption-level': 'time-sensitive' })
            }
          }
        }
      };

      const _response = await app.messaging().send(message);

      // Update delivery status
      await this.updateNotificationStatus(target.userId, notification.type, 'delivered');
      
      return true;

    } catch (error) {
      console.error('Push notification error:', error);
      await this.updateNotificationStatus(target.userId, notification.type, 'failed');
      return false;
    }
  }

  /**
   * Send email notification via SendGrid
   */
  static async sendEmailNotification(target: NotificationTarget, notification: NotificationData): Promise<boolean> {
    try {
      if (!target.email) {
        return false;
      }

      // Check notification type preferences
      if (!this.isNotificationTypeEnabled(target.preferences, notification.type)) {
        return false;
      }

      const emailTemplate = this.getEmailTemplate(notification.type, { title: notification.title, message: notification.body, ...notification.data });
      
      const sent = await emailService.sendEmail({
        to: target.email,
        subject: emailTemplate.subject,
        html: emailService.layout(emailTemplate.htmlContent),
        text: emailTemplate.textContent || notification.body,
      });
      if (!sent) throw new Error('Email not sent');
      
      // Update delivery status
      await this.updateNotificationStatus(target.userId, notification.type, 'delivered');
      
      return true;

    } catch (error) {
      console.error('Email notification error:', error);
      await this.updateNotificationStatus(target.userId, notification.type, 'failed');
      return false;
    }
  }

  /**
   * Send bulk notifications to multiple users
   */
  static async sendBulkNotifications(targets: NotificationTarget[], notification: NotificationData): Promise<number> {
    try {

      const results = await Promise.allSettled(
        targets.map(target => this.sendToUser(target, notification))
      );

      const successCount = results.filter(result => 
        result.status === 'fulfilled' && result.value === true
      ).length;

      return successCount;

    } catch (error) {
      console.error('Bulk notification error:', error);
      return 0;
    }
  }

  /**
   * Store notification in database
   */
  static async storeNotification(target: NotificationTarget, notification: NotificationData): Promise<void> {
    try {
      const notificationsCollection = await DatabaseService.getCollection('notifications');

      const notificationDoc = {
        _id: new ObjectId(),
        user_id: target.userId, // Use custom user_id string, not ObjectId
        user_type: target.userType,
        type: notification.type,
        title: notification.title,
        body: notification.body,
        data: notification.data || {},
        image_url: notification.imageUrl,
        action_url: notification.actionUrl,
        priority: notification.priority || NotificationPriority.NORMAL,
        channels: notification.channels || [NotificationChannel.PUSH, NotificationChannel.EMAIL],
        is_read: false,
        delivery_status: 'pending',
        scheduled_at: notification.scheduleAt,
        created_at: new Date(),
        updated_at: new Date()
      };

      await notificationsCollection.insertOne(notificationDoc);

    } catch (error) {
      console.error('Error storing notification:', error);
    }
  }

  /**
   * Get user notification preferences
   */
  static async getUserPreferences(userId: string): Promise<NotificationPreferences> {
    try {
      const usersCollection = await DatabaseService.getCollection('users');
      const user = await usersCollection.findOne(
        { user_id: userId }, // Use custom user_id field
        { projection: { notification_preferences: 1 } }
      );

      return user?.notification_preferences || {
        push_enabled: true,
        email_enabled: true,
        chat_notifications: true,
        call_notifications: true,
        payment_notifications: true,
        order_notifications: true,
        promotional_notifications: true,
        system_notifications: true
      };

    } catch (error) {
      console.error('Error getting user preferences:', error);
      return {
        push_enabled: true,
        email_enabled: true,
        chat_notifications: true,
        call_notifications: true,
        payment_notifications: true,
        order_notifications: true,
        promotional_notifications: true,
        system_notifications: true
      };
    }
  }

  /**
   * Update notification delivery status
   */
  static async updateNotificationStatus(userId: string, type: NotificationType, status: string): Promise<void> {
    try {
      const notificationsCollection = await DatabaseService.getCollection('notifications');
      await notificationsCollection.updateMany(
        {
          user_id: userId, // Use custom user_id string
          type: type,
          delivery_status: 'pending'
        },
        {
          $set: {
            delivery_status: status,
            updated_at: new Date()
          }
        }
      );
    } catch (error) {
      console.error('Error updating notification status:', error);
    }
  }

  /**
   * Check if notification type is enabled for user
   */
  static isNotificationTypeEnabled(preferences: NotificationPreferences | undefined, type: NotificationType): boolean {
    if (!preferences) return true;

    switch (type) {
      case NotificationType.CHAT_MESSAGE:
      case NotificationType.SESSION_STARTED:
      case NotificationType.SESSION_ENDED:
        return preferences.chat_notifications;
      
      case NotificationType.CALL_REQUEST:
      case NotificationType.CALL_ACCEPTED:
      case NotificationType.CALL_REJECTED:
        return preferences.call_notifications;
      
      case NotificationType.PAYMENT_SUCCESS:
      case NotificationType.PAYMENT_FAILED:
      case NotificationType.WALLET_RECHARGED:
      case NotificationType.WITHDRAWAL_PROCESSED:
        return preferences.payment_notifications;
      
      case NotificationType.ORDER_PLACED:
      case NotificationType.ORDER_SHIPPED:
      case NotificationType.ORDER_DELIVERED:
      case NotificationType.SELLER_NEW_ORDER:
        return preferences.order_notifications;
      
      case NotificationType.PROMOTIONAL:
        return preferences.promotional_notifications;
      
      case NotificationType.SYSTEM_MAINTENANCE:
      case NotificationType.ASTROLOGER_APPROVED:
      case NotificationType.ASTROLOGER_REJECTED:
        return preferences.system_notifications;
      
      default:
        return true;
    }
  }

  /**
   * Get Android FCM priority for message
   */
  static getAndroidMessagePriority(priority?: NotificationPriority): 'high' | 'normal' {
    return priority === NotificationPriority.HIGH || priority === NotificationPriority.URGENT ? 'high' : 'normal';
  }

  /**
   * Get Android notification priority
   */
  static getAndroidNotificationPriority(priority?: NotificationPriority): 'default' | 'min' | 'max' | 'high' | 'low' {
    switch (priority) {
      case NotificationPriority.URGENT:
        return 'max';
      case NotificationPriority.HIGH:
        return 'high';
      case NotificationPriority.NORMAL:
        return 'default';
      case NotificationPriority.LOW:
        return 'low';
      default:
        return 'default';
    }
  }

  /**
   * Get notification channel ID for Android
   */
  static getNotificationChannelId(type: NotificationType): string {
    switch (type) {
      case NotificationType.CHAT_MESSAGE:
      case NotificationType.SESSION_STARTED:
      case NotificationType.SESSION_ENDED:
        return 'chat_channel';
      
      case NotificationType.CALL_REQUEST:
      case NotificationType.CALL_ACCEPTED:
      case NotificationType.CALL_REJECTED:
        return 'calls_channel';
      
      case NotificationType.PAYMENT_SUCCESS:
      case NotificationType.PAYMENT_FAILED:
      case NotificationType.WALLET_RECHARGED:
      case NotificationType.WITHDRAWAL_PROCESSED:
        return 'payments_channel';
      
      case NotificationType.ORDER_PLACED:
      case NotificationType.ORDER_SHIPPED:
      case NotificationType.ORDER_DELIVERED:
        return 'orders_channel';
      
      case NotificationType.PROMOTIONAL:
        return 'promotional_channel';
      
      default:
        return 'default_channel';
    }
  }

  /**
   * Get email template for notification type
   */
  static getEmailTemplate(type: NotificationType, data?: Record<string, unknown>): EmailTemplate {
    const baseUrl = process.env.FRONTEND_URL || 'https://astromate.online';
    
    switch (type) {
      case NotificationType.PAYMENT_SUCCESS:
        return {
          subject: 'Payment Successful - Astromate',
          htmlContent: `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
              <h2 style="color: #DB0007;">Payment Successful! 💰</h2>
              <p>Your payment of ₹${data?.amount} has been processed successfully.</p>
              <p><strong>Transaction ID:</strong> ${data?.transactionId}</p>
              <p><strong>Date:</strong> ${new Date().toLocaleDateString()}</p>
              <div style="margin: 20px 0; padding: 15px; background-color: #f5f5f5; border-radius: 5px;">
                <p style="margin: 0;">Your wallet has been credited and you can now enjoy our services!</p>
              </div>
              <a href="${baseUrl}/wallet" style="background-color: #DB0007; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">View Wallet</a>
            </div>
          `
        };

      case NotificationType.ORDER_PLACED:
        return {
          subject: 'Order Confirmation - Astromate',
          htmlContent: `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
              <h2 style="color: #DB0007;">Order Confirmed! 📦</h2>
              <p>Thank you for your order. Here are the details:</p>
              <p><strong>Order Number:</strong> ${data?.orderNumber}</p>
              <p><strong>Total Amount:</strong> ₹${data?.totalAmount}</p>
              <p><strong>Estimated Delivery:</strong> ${data?.estimatedDelivery || '3-5 business days'}</p>
              <div style="margin: 20px 0; padding: 15px; background-color: #f5f5f5; border-radius: 5px;">
                <p style="margin: 0;">We'll send you updates as your order is processed and shipped.</p>
              </div>
            </div>
          `
        };

      case NotificationType.ASTROLOGER_APPROVED:
        return {
          subject: 'Welcome to Astromate - Application Approved! 🎉',
          htmlContent: `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
              <h2 style="color: #DB0007;">Congratulations! You're now an Astromate Astrologer! 🌟</h2>
              <p>Your application has been approved and you can now start offering consultations.</p>
              <div style="margin: 20px 0; padding: 15px; background-color: #f5f5f5; border-radius: 5px;">
                <h3>Next Steps:</h3>
                <ul>
                  <li>Complete your profile setup</li>
                  <li>Set your consultation rates</li>
                  <li>Go online to start receiving requests</li>
                </ul>
              </div>
              <a href="${baseUrl}/astrologer/dashboard" style="background-color: #DB0007; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">Go to Dashboard</a>
            </div>
          `
        };

      default:
        return {
          subject: (data?.title as string) || 'Notification from Astromate',
          htmlContent: `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
              <h2 style="color: #DB0007;">${data?.title || 'Astromate'}</h2>
              <p>${data?.message || 'You have a new notification from Astromate.'}</p>
              <a href="${baseUrl}" style="background-color: #DB0007; color: white; padding: 10px 20px; text-decoration: none; border-radius: 5px;">Open App</a>
            </div>
          `
        };
    }
  }

  /**
   * Send notification for specific events
   */
  static async sendChatMessageNotification(senderId: string, receiverId: string, message: string): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const receiver = await usersCollection.findOne({ user_id: receiverId });
    const sender = await usersCollection.findOne({ user_id: senderId });
    
    if (receiver && sender) {
      await this.sendToUser(
        {
          userId: receiverId,
          userType: receiver.user_type,
          fcmToken: receiver.fcm_token,
          email: receiver.email_address
        },
        {
          type: NotificationType.CHAT_MESSAGE,
          title: `New message from ${sender.full_name}`,
          body: message.length > 50 ? message.substring(0, 50) + '...' : message,
          data: { senderId, senderName: sender.full_name },
          priority: NotificationPriority.HIGH,
          channels: [NotificationChannel.PUSH]
        }
      );
    }
  }

  static async sendPaymentSuccessNotification(userId: string, amount: number, transactionId: string): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const user = await usersCollection.findOne({ user_id: userId });
    
    if (user) {
      await this.sendToUser(
        {
          userId,
          userType: user.user_type,
          fcmToken: user.fcm_token,
          email: user.email_address
        },
        {
          type: NotificationType.PAYMENT_SUCCESS,
          title: 'Payment Successful!',
          body: `Your payment of ₹${amount} has been processed successfully.`,
          data: { amount, transactionId },
          priority: NotificationPriority.HIGH
        }
      );
    }
  }

  /**
   * Tell each seller (merch) that a paid order contains their products: push + email + in-app.
   * Called once per order from markOrderPaid; failures are logged, never thrown.
   */
  static async sendSellerNewOrderNotifications(order: { order_number?: string; items?: { seller_id?: string | null; product_name?: string; name?: string; quantity?: number; total_price?: number; price?: number }[]; shipping_address?: { city?: string; state?: string } }): Promise<void> {
    const esc = (v: unknown) => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
    const bySeller = new Map<string, NonNullable<typeof order.items>>();
    for (const it of order.items || []) if (it.seller_id) bySeller.set(it.seller_id, [...(bySeller.get(it.seller_id) || []), it]);
    if (!bySeller.size) return;
    const users = await DatabaseService.getCollection('users');
    const where = [order.shipping_address?.city, order.shipping_address?.state].filter(Boolean).join(', ');
    for (const [sellerId, items] of bySeller) {
      try {
        const seller = await users.findOne({ user_id: sellerId, user_type: 'merch' });
        if (!seller) continue;
        const units = items.reduce((n, i) => n + Number(i.quantity || 1), 0);
        const total = items.reduce((n, i) => n + Number(i.total_price ?? Number(i.price || 0) * Number(i.quantity || 1)), 0);
        const lines = items.map(i => `<li>${esc(i.product_name || i.name)} × ${Number(i.quantity || 1)} — ₹${Number(i.total_price ?? Number(i.price || 0) * Number(i.quantity || 1)).toLocaleString('en-IN')}</li>`).join('');
        await this.sendToUser(
          { userId: sellerId, userType: seller.user_type, fcmToken: seller.fcm_token, email: seller.email_address },
          {
            type: NotificationType.SELLER_NEW_ORDER,
            title: `New order ${esc(order.order_number)}: ${units} item${units === 1 ? '' : 's'} to pack`,
            body: `You have a new paid order${where ? ` for ${where}` : ''}. Open the Astromate app → Orders to pack and ship it.`,
            // the default email template renders title + message; message carries the item list
            data: {
              orderNumber: order.order_number || '', screen: 'seller_orders',
              message: `<p>A customer has paid for an order with your products${where ? ` (delivery to ${esc(where)})` : ''}:</p><ul>${lines}</ul><p><strong>Your total: ₹${total.toLocaleString('en-IN')}</strong></p><p>Open the Astromate app → <strong>Orders</strong> to mark it packed and add tracking when shipped.</p>`,
            },
            priority: NotificationPriority.HIGH,
          },
        );
      } catch (e) {
        console.error('Seller new-order notification failed:', sellerId, e);
      }
    }
  }

  static async sendOrderPlacedNotification(userId: string, orderNumber: string, totalAmount: number): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const user = await usersCollection.findOne({ user_id: userId });

    if (user) {
      await this.sendToUser(
        {
          userId,
          userType: user.user_type,
          fcmToken: user.fcm_token,
          email: user.email_address
        },
        {
          type: NotificationType.ORDER_PLACED,
          title: 'Order Confirmed!',
          body: `Your order ${orderNumber} for ₹${totalAmount} has been placed successfully.`,
          data: { orderNumber, totalAmount },
          priority: NotificationPriority.NORMAL
        }
      );
    }
  }

  /**
   * Send notification for session payment debit (customer)
   */
  static async sendSessionPaymentDebitNotification(
    userId: string,
    sessionType: string,
    amount: number,
    durationMinutes: number
  ): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const user = await usersCollection.findOne({ user_id: userId });

    if (user) {
      await this.sendToUser(
        {
          userId,
          userType: user.user_type,
          fcmToken: user.fcm_token,
          email: user.email_address
        },
        {
          type: NotificationType.PAYMENT_SUCCESS,
          title: 'Payment Debited',
          body: `₹${amount.toFixed(2)} debited for ${sessionType} session (${durationMinutes} mins)`,
          data: {
            sessionType,
            amount,
            durationMinutes,
            transactionType: 'debit'
          },
          priority: NotificationPriority.HIGH,
          channels: [NotificationChannel.PUSH, NotificationChannel.IN_APP]
        }
      );
    }
  }

  /**
   * Send notification for session payment credit (astrologer)
   */
  static async sendSessionPaymentCreditNotification(
    userId: string,
    sessionType: string,
    amount: number,
    durationMinutes: number
  ): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const user = await usersCollection.findOne({ user_id: userId });

    if (user) {
      await this.sendToUser(
        {
          userId,
          userType: user.user_type,
          fcmToken: user.fcm_token,
          email: user.email_address
        },
        {
          type: NotificationType.PAYMENT_SUCCESS,
          title: 'Payment Received',
          body: `₹${amount.toFixed(2)} earned from ${sessionType} session (${durationMinutes} mins)`,
          data: {
            sessionType,
            amount,
            durationMinutes,
            transactionType: 'credit'
          },
          priority: NotificationPriority.HIGH,
          channels: [NotificationChannel.PUSH, NotificationChannel.IN_APP]
        }
      );
    }
  }

  /**
   * Send notification when a session ends to both parties
   */
  static async sendSessionEndedNotification(
    customerId: string,
    astrologerId: string,
    sessionType: 'call' | 'chat' | 'video',
    durationMinutes: number,
    totalAmount: number,
    sessionId: string
  ): Promise<void> {
    const usersCollection = await DatabaseService.getCollection('users');
    const settingsCollection = await DatabaseService.getCollection('app_settings');

    const [customer, astrologer, settings] = await Promise.all([
      usersCollection.findOne({ user_id: customerId }),
      usersCollection.findOne({ user_id: astrologerId }),
      settingsCollection.findOne({ type: 'general' })
    ]);

    // Get default commission rate from settings
    const defaultPlatformRate = (settings as Record<string, unknown>)?.commission
      ? ((settings as Record<string, unknown>).commission as Record<string, unknown>).defaultRate as number
      : 20;

    const sessionTypeLabel = sessionType === 'video' ? 'Video Call' : sessionType === 'call' ? 'Voice Call' : 'Chat';

    // Send notification to customer
    if (customer) {
      await this.sendToUser(
        {
          userId: customerId,
          userType: 'customer',
          fcmToken: customer.fcm_token,
          email: customer.email_address
        },
        {
          type: NotificationType.SESSION_ENDED,
          title: `${sessionTypeLabel} Session Ended`,
          body: `Your ${sessionTypeLabel.toLowerCase()} session has ended. Duration: ${durationMinutes} min. Amount charged: ₹${totalAmount.toFixed(2)}`,
          data: {
            sessionId,
            sessionType,
            durationMinutes,
            totalAmount,
            astrologerName: astrologer?.full_name || 'Astrologer'
          },
          priority: NotificationPriority.HIGH,
          channels: [NotificationChannel.PUSH, NotificationChannel.IN_APP]
        }
      );
    }

    // Send notification to astrologer
    if (astrologer) {
      // Calculate earnings based on astrologer's commission rate
      let platformRate: number;
      if (sessionType === 'call') {
        platformRate = astrologer.commission_percentage?.call ?? defaultPlatformRate;
      } else if (sessionType === 'chat') {
        platformRate = astrologer.commission_percentage?.chat ?? defaultPlatformRate;
      } else {
        platformRate = astrologer.commission_percentage?.video ?? defaultPlatformRate;
      }
      const astrologerEarnings = totalAmount * (100 - platformRate) / 100;
      await this.sendToUser(
        {
          userId: astrologerId,
          userType: 'astrologer',
          fcmToken: astrologer.fcm_token,
          email: astrologer.email_address
        },
        {
          type: NotificationType.SESSION_ENDED,
          title: `${sessionTypeLabel} Session Completed`,
          body: `Session with ${customer?.full_name || 'Customer'} ended. Duration: ${durationMinutes} min. Earnings: ₹${astrologerEarnings.toFixed(2)}`,
          data: {
            sessionId,
            sessionType,
            durationMinutes,
            earnings: astrologerEarnings,
            customerName: customer?.full_name || 'Customer'
          },
          priority: NotificationPriority.HIGH,
          channels: [NotificationChannel.PUSH, NotificationChannel.IN_APP]
        }
      );
    }
  }
}

export default NotificationService;