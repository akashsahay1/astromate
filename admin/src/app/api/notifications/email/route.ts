import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { getAuthUser, unauthorized } from '@/lib/security';

import { emailService } from '@/lib/email-service';
import { genericNotificationEmail } from '@/lib/email-templates';

// Order confirmations are sent by the server when the payment settles (lib/orders.ts markOrderPaid),
// so the app's own 'order_confirmation' request is acknowledged without sending a duplicate.
const SENT_BY_SERVER = ['order_confirmation'];
const getEmailTemplate = (data: Record<string, unknown>) =>
  genericNotificationEmail(String(data.subject || data.title || 'Update from Astromate'), String(data.message || `Hi ${data.user_name}, there is an update on your Astromate account.`));

// POST - Send email notification
interface EmailNotificationBody {
  subject: string;
  message: string;
  recipient_type: 'all' | 'customers' | 'astrologers' | 'specific';
  user_ids?: string[];
  send_now?: boolean;
  scheduled_time?: string;
  template_type?: string;
  type?: string;
  data?: Record<string, unknown>;
  recipient_email?: string;
  recipient_name?: string;
}

export async function POST(request: NextRequest) {
  let body: EmailNotificationBody | undefined;
  try {
    const auth = await getAuthUser(request);
    if (!auth) return unauthorized();
    body = await request.json() as EmailNotificationBody;
    const { type, recipient_name, data } = body;
    // Only ever email the signed-in user themselves — this must never become an open mail relay
    const me = await (await DatabaseService.getCollection('users')).findOne({ user_id: auth.userId }, { projection: { email_address: 1 } });
    const recipient_email = me?.email_address as string | undefined;

    if (!type || !recipient_email) {
      return NextResponse.json({
        success: false,
        error: 'Missing required fields',
        message: 'Email type and recipient email are required'
      }, { status: 400 });
    }

    if (SENT_BY_SERVER.includes(type)) return NextResponse.json({ success: true, message: 'Sent by the server when the payment completed' });

    // Get email template
    const emailContent = getEmailTemplate({
      user_name: recipient_name || 'Customer',
      ...data
    });

    const sent = await emailService.send(recipient_email, emailContent);
    if (!sent) throw new Error('Email not sent (SMTP not configured or rejected)');

    // Log email to database
    const emailLogsCollection = await DatabaseService.getCollection('email_logs');

    const emailLog = {
      type: type,
      recipient_email: recipient_email,
      recipient_name: recipient_name,
      subject: emailContent.subject,
      status: 'sent',
      message_id: 'smtp-sent',
      data: data,
      sent_at: new Date()
    };

    await emailLogsCollection.insertOne(emailLog);
    return NextResponse.json({
      success: true,
      message: 'Email sent successfully via SendGrid',
      message_id: 'smtp-sent'
    });

  } catch (error) {
    console.error('Email send error:', error);
    
    // Log failed email to database
    try {
      const emailLogsCollection = await DatabaseService.getCollection('email_logs');

      const emailLog = {
        type: body?.type || 'unknown',
        recipient_email: body?.recipient_email || 'unknown',
        recipient_name: body?.recipient_name || 'unknown',
        subject: `Failed: ${body?.type || 'unknown'}`,
        status: 'failed',
        error: error instanceof Error ? error.message : 'Unknown error',
        data: body?.data || {},
        sent_at: new Date()
      };

      await emailLogsCollection.insertOne(emailLog);
    } catch (logError) {
      console.error('Error logging email failure:', logError);
    }

    return NextResponse.json({
      success: false,
      error: 'Failed to send email',
      message: error instanceof Error ? error.message : 'An error occurred while sending email'
    }, { status: 500 });
  }
}
