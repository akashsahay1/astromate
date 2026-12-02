import nodemailer from 'nodemailer';
import { envConfig } from './env-config';
import * as T from './email-templates';

export interface EmailData {
  to: string | string[];
  subject: string;
  html: string;
  text?: string;
}

type Person = { name: string; email: string; phone?: string; user_type: string; createdAt?: string | Date };

// All designs live in email-templates.ts; this file only decides who gets what and sends it.
class EmailService {
  // Plain SMTP so any provider works: change SMTP_* in .env, no code.
  private transporter = envConfig.SMTP.host && envConfig.SMTP.user && envConfig.SMTP.password
    ? nodemailer.createTransport({
        host: envConfig.SMTP.host,
        port: envConfig.SMTP.port,
        secure: envConfig.SMTP.port === 465,
        auth: { user: envConfig.SMTP.user, pass: envConfig.SMTP.password },
      })
    : null;

  // The shared admin mailbox (ADMIN_EMAIL) plus active admins' own addresses, astromate.online only
  async adminEmails(): Promise<string[]> {
    const shared = process.env.ADMIN_EMAIL ? [process.env.ADMIN_EMAIL] : [];
    try {
      const { default: DatabaseService } = await import('./database');
      const admins = await (await DatabaseService.getCollection('users'))
        .find({ user_type: { $in: ['administrator', 'admin'] }, account_status: 'active', email_address: { $nin: [null, ''] } }, { projection: { email_address: 1 } })
        .toArray();
      // Astromate mail stays on astromate.online: admin users with other-domain logins don't get copies.
      return [...new Set([...shared, ...admins.map(a => String(a.email_address).toLowerCase())])]
        .filter(e => e.endsWith('@astromate.online'));
    } catch {
      return shared;
    }
  }

  async sendEmail(emailData: EmailData): Promise<boolean> {
    if (!this.transporter) {
      console.warn('SMTP not configured (SMTP_HOST/SMTP_USER/SMTP_PASSWORD), email not sent');
      return false;
    }
    try {
      await this.transporter.sendMail({
        from: { name: 'Astromate', address: envConfig.SEND_FROM || 'noreply@astromate.online' },
        to: emailData.to,
        subject: emailData.subject,
        html: emailData.html,
        text: emailData.text,
      });
      return true;
    } catch (error) {
      console.error('Error sending email via SMTP:', error);
      return false;
    }
  }

  /** Send a template to one address; no address = nothing sent. */
  send(to: string | undefined | null, mail: T.Mail): Promise<boolean> {
    return to ? this.sendEmail({ to, ...mail }) : Promise.resolve(false);
  }

  async toAdmins(mail: T.Mail): Promise<boolean> {
    const to = await this.adminEmails();
    return to.length ? this.sendEmail({ to, ...mail }) : false;
  }

  sendWelcomeEmail(user: Person) { return this.send(user.email, T.welcomeEmail(user)); }
  sendAdminSignupNotification(user: Person) { return this.toAdmins(T.adminSignupEmail(user)); }

  /** Expert / seller finished their profile: "under review" to them, "review needed" to admins. */
  sendProfileSubmitted(u: Parameters<typeof T.adminProfileSubmittedEmail>[0], resubmitted = false) {
    return Promise.all([
      this.send(u.email, T.profileSubmittedEmail(u, resubmitted)),
      this.toAdmins(T.adminProfileSubmittedEmail(u, resubmitted)),
    ]);
  }

  sendAstrologerStatusNotification(p: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string) {
    return this.send(p.email, T.expertDecisionEmail(p, status, reason));
  }
  sendAdminAstrologerDecision(p: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string, by?: string) {
    return this.toAdmins(T.adminExpertDecisionEmail(p, status, reason, by));
  }
  sendProductReviewNotification(seller: { name: string; email: string }, product: { name: string }, status: 'approved' | 'rejected', reason?: string) {
    return this.send(seller.email, T.productReviewEmail(seller, product, status, reason));
  }

  sendOrderStatusNotification(o: Parameters<typeof T.orderStatusEmail>[0] & { customerEmail: string; oldStatus?: string }) {
    return this.send(o.customerEmail, T.orderStatusEmail(o));
  }
  sendAdminOrderNotification(o: Parameters<typeof T.adminOrderStatusEmail>[0]) { return this.toAdmins(T.adminOrderStatusEmail(o)); }
  sendBulkOrderUpdateNotification(count: number, status: string) { return this.toAdmins(T.adminBulkOrdersEmail(count, status)); }
}

export const emailService = new EmailService();
