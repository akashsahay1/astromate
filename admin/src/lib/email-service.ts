import nodemailer from 'nodemailer';
import { envConfig } from './env-config';

export interface EmailTemplate {
  subject: string;
  html: string;
  text?: string;
}

export interface EmailData {
  to: string | string[];
  subject: string;
  html: string;
  text?: string;
}

// User-facing links point at the website; admin links use NEXTAUTH_URL (the admin panel)
const SITE_URL = process.env.FRONTEND_URL || 'https://astromate.online';
const esc = (v: unknown) => String(v ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

class EmailService {
  private logoUrl: string;

  // Plain SMTP so any provider works (Brevo free tier now; a paid provider later = change SMTP_* in .env, no code).
  private transporter = envConfig.SMTP.host && envConfig.SMTP.user && envConfig.SMTP.password
    ? nodemailer.createTransport({
        host: envConfig.SMTP.host,
        port: envConfig.SMTP.port,
        secure: envConfig.SMTP.port === 465,
        auth: { user: envConfig.SMTP.user, pass: envConfig.SMTP.password },
      })
    : null;

  constructor() {
    // Logo URL for email templates
    // emails are opened outside our network: never point at localhost
    this.logoUrl = `${process.env.EMAIL_ASSET_URL || 'https://admin.astromate.online'}/logo.png`;
  }

  // Common email header with logo
  private getEmailHeader(): string {
    return `
      <div style="display: inline-block; width: 100%; text-align: center; padding: 25px 30px; background: #ffffff; border-bottom: 4px solid #FEBC0C;">
        <img src="${this.logoUrl}" alt="Astromate" style="height: 60px; width: auto; margin-right: 10px; display: inline-block; vertical-align: middle;" />
        <h1 style="color: #DB0007; margin: 0; font-size: 22px; font-weight: bold; display: inline-block; vertical-align: middle;">Astromate</h1>
      </div>
    `;
  }

  // Common email footer
  private getEmailFooter(): string {
    return `
      <div style="display: inline-block; width: 100%; text-align: center; padding: 40px 30px; background: #ffffff; border-top: 1px solid #eaeaea;">
        <p style="color: #000000; font-size: 12px; margin: 0;">
          © ${new Date().getFullYear()} Astromate. All rights reserved.
        </p>
      </div>
    `;
  }

  // Wrap any body HTML in the standard Astromate card (logo header + footer)
  layout(body: string): string {
    return `<!DOCTYPE html><html><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0"></head>
      <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
        <div style="display: inline-block; max-width: 600px; width: 100%; margin: 40px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
          ${this.getEmailHeader()}<div style="padding: 30px;">${body}</div>${this.getEmailFooter()}
        </div>
      </body></html>`;
  }

  // The shared admin mailbox (ADMIN_EMAIL, e.g. admin@astromate.online) plus every active admin's own address
  async adminEmails(): Promise<string[]> {
    const shared = process.env.ADMIN_EMAIL ? [process.env.ADMIN_EMAIL] : [];
    try {
      const { default: DatabaseService } = await import('./database');
      const admins = await (await DatabaseService.getCollection('users'))
        .find({ user_type: { $in: ['administrator', 'admin'] }, account_status: 'active', email_address: { $nin: [null, ''] } }, { projection: { email_address: 1 } })
        .toArray();
      return [...new Set([...shared, ...admins.map(a => String(a.email_address).toLowerCase())])];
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


  // Template: Admin notification for new user signup
  getAdminSignupNotificationTemplate(user: { name: string; email: string; phone?: string; user_type: string; createdAt?: string | Date; experience?: string; specialization?: string }): EmailTemplate {
    return {
      subject: `New User Registration - ${user.name}`,
      html: `
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>New User Registration</title>
        </head>
        <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
          <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
            ${this.getEmailHeader()}

            <div style="padding: 30px;">
              <h2 style="color: #000000; margin: 0 0 20px 0; font-size: 18px;">New User Registration</h2>

              <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; border-left: 4px solid #DB0007;">
                <h3 style="margin: 0 0 15px 0; color: #000000;">User Details</h3>
                <p style="margin: 8px 0; color: #000000;"><strong>Name:</strong> ${user.name}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Email:</strong> ${user.email}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Phone:</strong> ${user.phone || 'N/A'}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>User Type:</strong> ${user.user_type}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Registration Date:</strong> ${new Date(user.createdAt || Date.now()).toLocaleString()}</p>
                ${['astrologer', 'pandit'].includes(user.user_type) ? `
                <p style="margin: 8px 0; color: #000000;"><strong>Experience:</strong> ${user.experience || 'N/A'} years</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Specialization:</strong> ${user.specialization || 'N/A'}</p>
                ` : ''}
              </div>

              ${['astrologer', 'pandit', 'merch'].includes(user.user_type) ? `
              <div style="background: #fff8f8; border: 1px solid #DB0007; padding: 15px; border-radius: 8px; margin: 20px 0;">
                <h4 style="margin: 0 0 10px 0; color: #000000;">Action Required</h4>
                <p style="margin: 0 0 15px 0; color: #000000;">This ${user.user_type === 'merch' ? 'seller' : user.user_type} registration requires your review and approval.</p>
                <a href="${envConfig.NEXTAUTH_URL}/${user.user_type === 'pandit' ? 'pandits' : user.user_type === 'merch' ? 'sellers' : 'accounts/astrologers'}" style="display: inline-block; padding: 12px 24px; background: #DB0007; color: white; text-decoration: none; border-radius: 6px;">Review Application</a>
              </div>
              ` : ''}
            </div>

            ${this.getEmailFooter()}
          </div>
        </body>
        </html>
      `,
      text: `
        New User Registration - ${user.name}

        A new user has registered on Astromate:

        Name: ${user.name}
        Email: ${user.email}
        Phone: ${user.phone}
        User Type: ${user.user_type}
        Registration Date: ${new Date(user.createdAt || Date.now()).toLocaleString()}

        ${['astrologer', 'pandit', 'merch'].includes(user.user_type) ? `This ${user.user_type === 'merch' ? 'seller' : user.user_type} registration requires your review and approval.` : ''}

        Admin Panel: ${envConfig.NEXTAUTH_URL}
      `
    };
  }

  // Template: Welcome email for new users
  getWelcomeEmailTemplate(user: { name: string; email: string; user_type: string; createdAt?: string | Date }): EmailTemplate {
    return {
      subject: `Welcome to Astromate, ${user.name}!`,
      html: `
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>Welcome to Astromate</title>
        </head>
        <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
          <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
            ${this.getEmailHeader()}

            <div style="padding: 30px;">
              <div style="text-align: center; margin-bottom: 25px;">
                <h2 style="color: #000000; margin: 0;">Hello ${user.name},</h2>
                <p style="color: #000000; margin: 10px 0 0 0;">Thank you for joining Astromate! We're excited to have you as part of our spiritual community.</p>
              </div>

              ${['astrologer', 'pandit', 'merch'].includes(user.user_type) ? `
              <div style="background: #fff8f8; border: 1px solid #DB0007; padding: 15px; border-radius: 8px; margin-bottom: 20px;">
                <h4 style="margin: 0 0 10px 0; color: #000000;">Application Under Review</h4>
                <p style="margin: 0; color: #000000;">Your ${user.user_type === 'merch' ? 'seller' : user.user_type} application is currently being reviewed by our admin team. You will receive an email notification once your account is verified and approved. This process typically takes 1-2 business days.</p>
              </div>
              ` : ''}

              <div style="background: #f8f8f8; padding: 20px; border-radius: 8px;">
                <h3 style="margin: 0 0 15px 0; color: #000000;">What's Next?</h3>
                ${user.user_type === 'customer' ? `
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px; margin-bottom: 10px;">
                  <strong>Explore Astrologers:</strong> Browse our verified astrologers and find the perfect match for your spiritual needs.
                </div>
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px; margin-bottom: 10px;">
                  <strong>Start Consultations:</strong> Book consultations with experienced astrologers through chat, call, or video.
                </div>
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px;">
                  <strong>Track Your Journey:</strong> Keep track of your consultations and spiritual growth.
                </div>
                ` : ['astrologer', 'pandit'].includes(user.user_type) ? `
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px; margin-bottom: 10px;">
                  <strong>Complete Your Profile:</strong> Add your bio, expertise, languages and rates, then submit it for review.
                </div>
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px; margin-bottom: 10px;">
                  <strong>Start Earning:</strong> Begin accepting consultations and building your client base.
                </div>
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px;">
                  <strong>Grow Your Practice:</strong> Use our platform tools to manage appointments and track earnings.
                </div>
                ` : ''}
              </div>

              <div style="text-align: center; margin: 25px 0;">
                <a href="${SITE_URL}" style="display: inline-block; padding: 12px 24px; background: #DB0007; color: white; text-decoration: none; border-radius: 6px;">Visit Astromate</a>
              </div>
            </div>

            ${this.getEmailFooter()}
          </div>
        </body>
        </html>
      `,
      text: `
        Welcome to Astromate, ${user.name}!

        Thank you for joining Astromate! We're excited to have you as part of our spiritual community.

        ${['astrologer', 'pandit', 'merch'].includes(user.user_type) ? `Your ${user.user_type === 'merch' ? 'seller' : user.user_type} application is currently being reviewed by our admin team. You will receive an email notification once your account is verified and approved.` : ''}

        Visit Astromate: ${SITE_URL}

        Need help? Contact our support team anytime.
        Thank you for choosing Astromate!
      `
    };
  }

  // Template: Astrologer verification/rejection notification
  getAstrologerStatusTemplate(astrologer: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string): EmailTemplate {
    const isVerified = status === 'verified';
    const role = astrologer.user_type === 'pandit' ? 'pandit' : 'astrologer'; // pandits get the same mail, own wording

    return {
      subject: `Application ${isVerified ? 'Approved' : 'Update'} - Astromate`,
      html: `
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>Application Status Update</title>
        </head>
        <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
          <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
            ${this.getEmailHeader()}

            <div style="padding: 30px;">
              <div style="background: ${isVerified ? '#f0f0f0' : '#fff8f8'}; border: 1px solid ${isVerified ? '#f0f0f0' : '#f0f0f0'}; padding: 20px; border-radius: 8px; text-align: center; margin-bottom: 20px;">
                <h2 style="margin: 0 0 10px 0; color: #000000;">${isVerified ? 'Application Approved' : 'Application Requires Attention'}</h2>
                <p style="margin: 0; color: #000000;">Hello ${astrologer.name},</p>
                <p style="margin: 10px 0 0 0; color: #000000;">${isVerified ?
          `We are pleased to inform you that your ${role} application has been approved! Welcome to the Astromate family.` :
          `After careful review, we regret to inform you that your ${role} application requires additional review or has been declined.`
        }</p>
              </div>

              ${!isVerified && reason ? `
              <div style="background: #fff8f8; border: 1px solid #DB0007; padding: 15px; border-radius: 8px; margin-bottom: 20px;">
                <h4 style="margin: 0 0 10px 0; color: #000000;">Feedback</h4>
                <p style="margin: 0; color: #000000;">${esc(reason)}</p>
              </div>
              ` : ''}

              <div style="display: inline-block; width: 100%;">
                <h3 style="margin: 0 0 15px 0; color: #000000;">${isVerified ? 'Next Steps' : 'What You Can Do'}</h3>
                ${isVerified ? `
                <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; border-left: 3px solid #DB0007; margin-bottom: 10px;">
                  <strong style="display: inline-block; width: 100%; margin: 0 0 10px 0;">Login to the App</strong> Open app and login with your credentials to complete your profile.
                </div>
                <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; border-left: 3px solid #DB0007; margin-bottom: 10px;">
                  <strong style="display: inline-block; width: 100%; margin: 0 0 10px 0;">Complete Your Profile</strong> Add your expertise, experience, availability details.
                </div>
                <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; border-left: 3px solid #DB0007;">
                  <strong style="display: inline-block; width: 100%; margin: 0 0 10px 0;">Start Accepting Consultations</strong> You can now receive and accept consultation requests from clients through the app.
                </div>
                ` : `
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px; margin-bottom: 10px;">
                  <strong>Contact Support:</strong> If you have questions about this decision, please contact our support team.
                </div>
                <div style="padding: 10px 0; border-left: 3px solid #DB0007; padding-left: 15px;">
                  <strong>Reapply:</strong> You may reapply after addressing the feedback provided above.
                </div>
                `}
              </div>

              <div style="text-align: center; margin: 25px 0; padding: 20px; background: #f8f8f8; border-radius: 8px;">
                ${isVerified ?
          `<p style="margin: 0; font-size: 16px; color: #000000; font-weight: bold;">Please login to the Astromate mobile app to get started!</p>` :
          `<p style="margin: 0; font-size: 16px; color: #000000;">If you have any questions, please contact our support team.</p>`
        }
              </div>
            </div>

            ${this.getEmailFooter()}
          </div>
        </body>
        </html>
      `,
      text: `
        Application ${isVerified ? 'Approved' : 'Update'} - Astromate

        Hello ${astrologer.name},

        ${isVerified ?
          `We are pleased to inform you that your ${role} application has been approved! Welcome to the Astromate family.` :
          `After careful review, we regret to inform you that your ${role} application requires additional review or has been declined.`
        }

        ${!isVerified && reason ? `Feedback: ${reason}` : ''}

        ${isVerified ?
          'You can now login to the Astromate mobile app and start accepting consultations.' :
          'If you have questions about this decision, please contact our support team.'
        }

        Astromate: ${SITE_URL}

        Thank you,
        Astromate Team
      `
    };
  }

  // Send admin notification for new user signup
  async sendAdminSignupNotification(user: { name: string; email: string; phone?: string; user_type: string; createdAt?: string | Date }): Promise<boolean> {
    const adminEmail = await this.adminEmails();
    if (!adminEmail.length) return false;
    const template = this.getAdminSignupNotificationTemplate(user);

    return await this.sendEmail({
      to: adminEmail,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Template: Admin notification for astrologer profile completion
  getAstrologerProfileCompleteTemplate(astrologer: {
    name: string;
    email: string;
    phone?: string;
    userId: string;
    experience?: number;
    skills?: string;
    languages?: string;
  }): EmailTemplate {
    return {
      subject: `New Astrologer Application - ${astrologer.name}`,
      html: `
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>New Astrologer Application</title>
        </head>
        <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
          <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
            ${this.getEmailHeader()}

            <div style="padding: 30px;">
              <h2 style="color: #000000; margin: 0 0 20px 0; font-size: 18px;">New Astrologer Application Received</h2>

              <div style="background: #fff8f8; border: 1px solid #DB0007; padding: 20px; border-radius: 8px; margin-bottom: 20px;">
                <h3 style="margin: 0 0 15px 0; color: #DB0007;">Action Required</h3>
                <p style="margin: 0; color: #000000;">A new astrologer has completed their profile and is waiting for your review and approval.</p>
              </div>

              <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; border-left: 4px solid #DB0007; margin-bottom: 20px;">
                <h3 style="margin: 0 0 15px 0; color: #000000;">Astrologer Details</h3>
                <p style="margin: 8px 0; color: #000000;"><strong>Name:</strong> ${astrologer.name}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Email:</strong> ${astrologer.email}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Phone:</strong> ${astrologer.phone || 'N/A'}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Experience:</strong> ${astrologer.experience || 0} years</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Skills:</strong> ${astrologer.skills || 'N/A'}</p>
                <p style="margin: 8px 0; color: #000000;"><strong>Languages:</strong> ${astrologer.languages || 'N/A'}</p>
              </div>

              <div style="text-align: center; margin: 25px 0;">
                <a href="${envConfig.NEXTAUTH_URL}/accounts/edit-user?id=${astrologer.userId}" style="display: inline-block; padding: 14px 28px; background: #DB0007; color: white; text-decoration: none; border-radius: 6px; font-weight: bold;">Review Application</a>
              </div>

              <p style="color: #666666; font-size: 14px; text-align: center; margin: 20px 0 0 0;">
                Please review the application and approve or reject it from the admin panel.
              </p>
            </div>

            ${this.getEmailFooter()}
          </div>
        </body>
        </html>
      `,
      text: `
        New Astrologer Application - ${astrologer.name}

        A new astrologer has completed their profile and is waiting for your review and approval.

        Astrologer Details:
        - Name: ${astrologer.name}
        - Email: ${astrologer.email}
        - Phone: ${astrologer.phone || 'N/A'}
        - Experience: ${astrologer.experience || 0} years
        - Skills: ${astrologer.skills || 'N/A'}
        - Languages: ${astrologer.languages || 'N/A'}

        Review Application: ${envConfig.NEXTAUTH_URL}/accounts/edit-user?id=${astrologer.userId}

        Please review the application and approve or reject it from the admin panel.
      `
    };
  }

  // Send notification to all admins when astrologer profile is complete
  async sendAstrologerProfileCompleteNotification(astrologer: {
    name: string;
    email: string;
    phone?: string;
    userId: string;
    experience?: number;
    skills?: string;
    languages?: string;
  }, adminEmails: string[]): Promise<boolean> {
    if (adminEmails.length === 0) {
      console.warn('No admin emails found for profile complete notification');
      return false;
    }

    const template = this.getAstrologerProfileCompleteTemplate(astrologer);

    return await this.sendEmail({
      to: adminEmails,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Send welcome email to new user
  async sendWelcomeEmail(user: { name: string; email: string; user_type: string; createdAt?: string | Date }): Promise<boolean> {
    const template = this.getWelcomeEmailTemplate(user);

    return await this.sendEmail({
      to: user.email,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // FYI copy to the admins when an astrologer is approved or rejected
  async sendAdminAstrologerDecision(astrologer: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string): Promise<boolean> {
    const role = astrologer.user_type === 'pandit' ? 'Pandit' : astrologer.user_type === 'merch' ? 'Seller' : 'Astrologer';
    const to = await this.adminEmails();
    if (!to.length) return false;
    const verdict = status === 'verified' ? 'approved and activated' : 'rejected';
    return this.sendEmail({
      to,
      subject: `${role} ${status === 'verified' ? 'approved' : 'rejected'} - ${astrologer.name}`,
      html: this.layout(`<h2 style="margin:0 0 12px">${role} ${verdict}</h2>
        <p><strong>${esc(astrologer.name)}</strong> (${esc(astrologer.email)}) was ${verdict}.</p>
        ${status === 'rejected' && reason ? `<p><strong>Reason given:</strong> ${esc(reason)}</p>` : ''}
        <p><a href="${envConfig.NEXTAUTH_URL}/${role === 'Pandit' ? 'pandits' : role === 'Seller' ? 'sellers' : 'accounts/astrologers'}">Open the admin panel</a></p>`),
      text: `${role} ${astrologer.name} (${astrologer.email}) was ${verdict}.${reason && status === 'rejected' ? ` Reason: ${reason}` : ''}`,
    });
  }

  // Seller product approved / rejected
  async sendProductReviewNotification(seller: { name: string; email: string }, product: { name: string }, status: 'approved' | 'rejected', reason?: string): Promise<boolean> {
    const ok = status === 'approved';
    return this.sendEmail({
      to: seller.email,
      subject: `Product ${ok ? 'approved' : 'not approved'}: ${product.name} - Astromate`,
      html: this.layout(`<h2 style="margin:0 0 12px">${ok ? 'Your product is live' : 'Your product was not approved'}</h2>
        <p>Hello ${esc(seller.name)},</p>
        <p><strong>${esc(product.name)}</strong> ${ok ? 'has been approved and is now visible in the Astromate shop.' : 'was reviewed and not approved.'}</p>
        ${!ok && reason ? `<p><strong>Reason:</strong> ${esc(reason)}</p><p>Edit the product in the app to submit it again.</p>` : ''}`),
      text: `${product.name} ${ok ? 'has been approved and is now live in the Astromate shop.' : `was not approved.${reason ? ` Reason: ${reason}` : ''} Edit it in the app to submit it again.`}`,
    });
  }

  // Send astrologer status notification
  async sendAstrologerStatusNotification(astrologer: { name: string; email: string; user_type?: string }, status: 'verified' | 'rejected', reason?: string): Promise<boolean> {
    if (astrologer.user_type === 'merch') { // sellers: shop wording, no consultations
      const ok = status === 'verified';
      return this.sendEmail({
        to: astrologer.email,
        subject: `Seller application ${ok ? 'approved' : 'update'} - Astromate`,
        html: this.layout(`<h2 style="margin:0 0 12px">${ok ? 'Your seller account is approved' : 'Your seller application needs attention'}</h2>
          <p>Hello ${esc(astrologer.name)},</p>
          <p>${ok ? 'You can now add products from the Astromate app. Each product is reviewed by our team before it appears in the shop.'
            : 'After review, your seller application was not approved yet.'}</p>
          ${!ok && reason ? `<p><strong>Reason:</strong> ${esc(reason)}</p><p>Update your details in the app and it will be reviewed again.</p>` : ''}`),
        text: ok ? `Hello ${astrologer.name}, your Astromate seller account is approved. You can now add products from the app; each is reviewed before it goes live.`
          : `Hello ${astrologer.name}, your Astromate seller application was not approved.${reason ? ` Reason: ${reason}` : ''} Update your details in the app to be reviewed again.`,
      });
    }
    const template = this.getAstrologerStatusTemplate(astrologer, status, reason);

    return await this.sendEmail({
      to: astrologer.email,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Template: Password reset email
  getForgotPasswordTemplate(user: { name: string; email: string }, resetToken: string): EmailTemplate {
    const resetUrl = `${envConfig.NEXTAUTH_URL}/reset-password?token=${resetToken}`;

    return {
      subject: 'Reset Your Password - Astromate',
      html: `
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>Reset Your Password</title>
        </head>
        <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
          <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
            ${this.getEmailHeader()}

            <div style="padding: 30px;">
              <div style="text-align: center; margin-bottom: 25px;">
                <h2 style="color: #000000; margin: 0;">Hello ${user.name},</h2>
                <p style="color: #000000; margin: 10px 0;">We received a request to reset your password for your Astromate account.</p>
                <p style="color: #000000; margin: 10px 0;">Click the button below to reset your password:</p>
                <a href="${resetUrl}" style="display: inline-block; padding: 15px 30px; background: #DB0007; color: white; text-decoration: none; border-radius: 6px; margin: 15px 0; font-weight: bold;">Reset Password</a>
              </div>

              <div style="background: #fff8f8; border: 1px solid #DB0007; padding: 15px; border-radius: 8px; margin-bottom: 20px;">
                <h4 style="margin: 0 0 10px 0; color: #000000;">Security Information</h4>
                <ul style="text-align: left; margin: 0; padding-left: 20px; color: #000000;">
                  <li>This link will expire in 15 minutes for security purposes</li>
                  <li>If you didn't request this reset, you can safely ignore this email</li>
                  <li>Your password won't be changed unless you click the link above</li>
                </ul>
              </div>

              <div style="background: #f8f8f8; padding: 15px; border-radius: 8px; margin-bottom: 20px; font-family: monospace; text-align: center;">
                <p style="margin: 0; color: #000000;"><strong>Reset Token:</strong> ${resetToken}</p>
                <p style="font-size: 12px; color: #666666; margin: 10px 0 0 0;">You can also use this token in the mobile app if needed</p>
              </div>

              <div style="text-align: center; color: #000000; font-size: 14px;">
                <p style="margin: 0;">If you're having trouble clicking the button, copy and paste this URL into your browser:</p>
                <p style="word-break: break-all; color: #DB0007; margin: 10px 0;">${resetUrl}</p>
              </div>
            </div>

            ${this.getEmailFooter()}
          </div>
        </body>
        </html>
      `,
      text: `
        Reset Your Password - Astromate

        Hello ${user.name},

        We received a request to reset your password for your Astromate account.

        Reset your password by clicking this link: ${resetUrl}

        Reset Token: ${resetToken}

        Security Information:
        - This link will expire in 15 minutes
        - If you didn't request this reset, you can ignore this email
        - Your password won't be changed unless you use the link above

        If you're having trouble with the link, copy and paste this URL into your browser:
        ${resetUrl}

        Thank you,
        Astromate Team
      `
    };
  }

  // Send password reset email
  async sendPasswordResetEmail(user: { name: string; email: string }, resetToken: string): Promise<boolean> {
    const template = this.getForgotPasswordTemplate(user, resetToken);

    return await this.sendEmail({
      to: user.email,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Template: Order status change notification for customers
  getOrderStatusTemplate(orderData: {
    customerName: string;
    orderNumber: string;
    oldStatus?: string;
    newStatus: string;
    orderDate: string;
    totalAmount: number;
    trackingNumber?: string;
    items: Array<{
      product_name: string;
      quantity: number;
      price: number;
    }>;
  }): EmailTemplate {
    const statusMessages: Record<string, string> = {
      pending: 'Your order has been received and is being processed.',
      confirmed: 'Your order has been confirmed and will be processed soon.',
      processing: 'Your order is currently being prepared for shipment.',
      shipped: 'Great news! Your order has been shipped.',
      delivered: 'Your order has been delivered successfully.',
      cancelled: 'Your order has been cancelled.'
    };

    return {
      subject: `Order ${orderData.orderNumber} - Status Updated to ${orderData.newStatus.toUpperCase()}`,
      html: `
        <!DOCTYPE html>
        <html>
          <head>
            <meta charset="utf-8">
            <title>Order Status Update - ${orderData.orderNumber}</title>
          </head>
          <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
            <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
              ${this.getEmailHeader()}

              <div style="padding: 30px;">
                <h2 style="color: #000000; margin: 0 0 20px 0; font-size: 18px;">Order Status Update</h2>
                <p style="margin: 0 0 15px 0; color: #000000;">Dear ${orderData.customerName},</p>
                <p style="margin: 0 0 20px 0; color: #000000;">Your order status has been updated:</p>

                <div style="background: #f8f8f8; padding: 15px; border-radius: 5px; border-left: 4px solid #DB0007; margin-bottom: 20px;">
                  <div style="margin-bottom: 10px;">
                    <strong>Order #${orderData.orderNumber}</strong>
                    <span style="background: #DB0007; color: white; padding: 4px 12px; border-radius: 20px; font-size: 12px; text-transform: uppercase; margin-left: 10px;">
                      ${orderData.newStatus}
                    </span>
                  </div>
                  <p style="margin: 0; color: #000000;">
                    ${statusMessages[orderData.newStatus] || 'Your order status has been updated.'}
                  </p>
                  ${orderData.trackingNumber ? `<p style="margin: 10px 0 0 0; color: #000000;"><strong>Tracking Number:</strong> ${orderData.trackingNumber}</p>` : ''}
                </div>

                <div style="background: #f8f8f8; border-radius: 8px; padding: 20px; margin-bottom: 20px;">
                  <h3 style="margin: 0 0 15px 0; color: #000000;">Order Details</h3>
                  <p style="margin: 5px 0; color: #000000;"><strong>Order Date:</strong> ${orderData.orderDate}</p>
                  <p style="margin: 5px 0; color: #000000;"><strong>Total Amount:</strong> Rs. ${orderData.totalAmount.toLocaleString()}</p>

                  <h4 style="color: #000000; border-bottom: 1px solid #e0e0e0; padding-bottom: 5px; margin: 20px 0 10px 0;">Items Ordered</h4>
                  ${orderData.items.map(item => `
                    <div style="padding: 10px 0; border-bottom: 1px solid #e0e0e0; color: #000000;">
                      <span>${item.product_name} (x${item.quantity})</span>
                      <span style="float: right;">Rs. ${(item.price * item.quantity).toLocaleString()}</span>
                    </div>
                  `).join('')}
                </div>

                <div style="text-align: center; color: #000000; font-size: 14px;">
                  <p style="margin: 0;">Thank you for shopping with Astromate!</p>
                  <p style="margin: 5px 0 0 0;">If you have any questions, please contact our support team.</p>
                </div>
              </div>

              ${this.getEmailFooter()}
            </div>
          </body>
        </html>
      `,
      text: `
        Order Status Update - ${orderData.orderNumber}

        Dear ${orderData.customerName},

        Your order status has been updated to: ${orderData.newStatus.toUpperCase()}

        ${statusMessages[orderData.newStatus] || 'Your order status has been updated.'}

        Order Details:
        - Order Number: ${orderData.orderNumber}
        - Order Date: ${orderData.orderDate}
        - Total Amount: Rs. ${orderData.totalAmount.toLocaleString()}
        ${orderData.trackingNumber ? `- Tracking Number: ${orderData.trackingNumber}` : ''}

        Items Ordered:
        ${orderData.items.map(item => `- ${item.product_name} (x${item.quantity}) - Rs. ${(item.price * item.quantity).toLocaleString()}`).join('\n')}

        Thank you for shopping with Astromate!

        This is an automated email. Please do not reply.
      `
    };
  }

  // Template: Admin notification for order status changes
  getAdminOrderNotificationTemplate(orderData: {
    customerName: string;
    customerEmail: string;
    orderNumber: string;
    oldStatus: string;
    newStatus: string;
    totalAmount: number;
    itemsCount: number;
    trackingNumber?: string;
  }): EmailTemplate {
    return {
      subject: `Admin: Order ${orderData.orderNumber} status changed to ${orderData.newStatus.toUpperCase()}`,
      html: `
        <!DOCTYPE html>
        <html>
          <head>
            <meta charset="utf-8">
            <title>Admin: Order Status Changed - ${orderData.orderNumber}</title>
          </head>
          <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
            <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
              ${this.getEmailHeader()}

              <div style="padding: 30px;">
                <h2 style="color: #000000; margin: 0 0 20px 0; font-size: 18px;">Order Status Changed</h2>

                <div style="background: #f8f8f8; padding: 20px; border-radius: 8px; margin-bottom: 20px;">
                  <p style="margin: 8px 0; color: #000000;"><strong>Order Number:</strong> ${orderData.orderNumber}</p>
                  <p style="margin: 8px 0; color: #000000;"><strong>Customer:</strong> ${orderData.customerName} (${orderData.customerEmail})</p>
                  <p style="margin: 8px 0; color: #000000;"><strong>Status Changed:</strong> ${orderData.oldStatus.toUpperCase()} → ${orderData.newStatus.toUpperCase()}</p>
                  <p style="margin: 8px 0; color: #000000;"><strong>Order Total:</strong> Rs. ${orderData.totalAmount.toLocaleString()}</p>
                  <p style="margin: 8px 0; color: #000000;"><strong>Items:</strong> ${orderData.itemsCount} item(s)</p>
                  ${orderData.trackingNumber ? `<p style="margin: 8px 0; color: #000000;"><strong>Tracking:</strong> ${orderData.trackingNumber}</p>` : ''}
                </div>

                <p style="color: #000000; font-size: 14px; text-align: center; margin: 0;">
                  Customer has been automatically notified of this status change.
                </p>
              </div>

              ${this.getEmailFooter()}
            </div>
          </body>
        </html>
      `,
      text: `
        Order Status Changed

        Order Number: ${orderData.orderNumber}
        Customer: ${orderData.customerName} (${orderData.customerEmail})
        Status Changed: ${orderData.oldStatus.toUpperCase()} → ${orderData.newStatus.toUpperCase()}
        Order Total: Rs. ${orderData.totalAmount.toLocaleString()}
        Items: ${orderData.itemsCount} item(s)
        ${orderData.trackingNumber ? `Tracking: ${orderData.trackingNumber}` : ''}

        Customer has been automatically notified of this status change.
      `
    };
  }

  // Send order status notification to customer
  async sendOrderStatusNotification(orderData: {
    customerName: string;
    customerEmail: string;
    orderNumber: string;
    oldStatus?: string;
    newStatus: string;
    orderDate: string;
    totalAmount: number;
    trackingNumber?: string;
    items: Array<{
      product_name: string;
      quantity: number;
      price: number;
    }>;
  }): Promise<boolean> {
    const template = this.getOrderStatusTemplate(orderData);

    return await this.sendEmail({
      to: orderData.customerEmail,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Send admin notification for order status change
  async sendAdminOrderNotification(orderData: {
    customerName: string;
    customerEmail: string;
    orderNumber: string;
    oldStatus: string;
    newStatus: string;
    totalAmount: number;
    itemsCount: number;
    trackingNumber?: string;
  }): Promise<boolean> {
    const adminEmail = await this.adminEmails();
    if (!adminEmail.length) return false;
    const template = this.getAdminOrderNotificationTemplate(orderData);

    return await this.sendEmail({
      to: adminEmail,
      subject: template.subject,
      html: template.html,
      text: template.text
    });
  }

  // Send bulk status update notification to admin
  async sendBulkOrderUpdateNotification(updatedCount: number, newStatus: string): Promise<boolean> {
    const adminEmail = await this.adminEmails();
    if (!adminEmail.length) return false;

    return await this.sendEmail({
      to: adminEmail,
      subject: `Bulk Update: ${updatedCount} orders updated to ${newStatus.toUpperCase()}`,
      html: `
        <!DOCTYPE html>
        <html>
          <head>
            <meta charset="utf-8">
            <title>Bulk Order Status Update Completed</title>
          </head>
          <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #000000; margin: 0; padding: 0; background: #f4f4f4; text-align: center;">
            <div style="display: inline-block; max-width: 600px; margin: 60px auto 60px auto; background: #ffffff; border-radius: 8px; overflow: hidden; box-shadow: 0 2px 10px rgba(0,0,0,0.1); text-align: left;">
              ${this.getEmailHeader()}

              <div style="padding: 30px;">
                <h2 style="color: #000000; margin: 0 0 20px 0; font-size: 18px;">Bulk Order Update Completed</h2>

                <div style="background: #f0fff0; border: 1px solid #00aa00; padding: 20px; border-radius: 8px; margin-bottom: 20px; text-align: center;">
                  <p style="margin: 0; color: #000000; font-size: 18px;">
                    <strong>Successfully updated ${updatedCount} orders to "${newStatus.toUpperCase()}" status.</strong>
                  </p>
                </div>

                <p style="text-align: center; color: #000000;">All affected customers have been automatically notified of their order status changes.</p>

                <p style="color: #666666; font-size: 14px; text-align: center; margin: 20px 0 0 0;">
                  Timestamp: ${new Date().toLocaleString('en-IN')}
                </p>
              </div>

              ${this.getEmailFooter()}
            </div>
          </body>
        </html>
      `,
      text: `
        Bulk Order Update Completed

        Successfully updated ${updatedCount} orders to "${newStatus.toUpperCase()}" status.

        All affected customers have been automatically notified of their order status changes.

        Timestamp: ${new Date().toLocaleString('en-IN')}
      `
    });
  }
}

export const emailService = new EmailService();
