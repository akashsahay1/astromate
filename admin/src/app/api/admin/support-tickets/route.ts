import { NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { emailService } from '@/lib/email-service';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest, getRequestBody } from '@/lib/api-security';

// Help Center "Raise a ticket": staff report a problem with the panel to platform support.
const PRIORITIES = ['low', 'medium', 'high'];
const esc = (v: unknown) => String(v ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
const who = (req: AuthenticatedNextRequest) => {
  const u = (req.user || {}) as unknown as { userId?: string; user_id?: string; full_name?: string; email?: string; user_type?: string };
  return { id: String(u.userId || u.user_id || ''), name: u.full_name || u.email || 'Admin', email: u.email || '', type: u.user_type || '' };
};

// GET: the caller's own tickets, newest first.
async function handleGET(req: AuthenticatedNextRequest) {
  const me = who(req);
  const tickets = await (await DatabaseService.getCollection('support_tickets'))
    .find({ admin_id: me.id }).sort({ created_at: -1 }).limit(100).toArray();
  return NextResponse.json({ success: true, data: tickets });
}

// POST { subject, description, priority: 'low'|'medium'|'high' }
async function handlePOST(req: AuthenticatedNextRequest) {
  const body = (await getRequestBody<Record<string, unknown>>(req)) || {};
  const subject = String(body.subject || '').trim().slice(0, 150);
  const description = String(body.description || '').trim().slice(0, 5000);
  const priority = String(body.priority || 'medium').toLowerCase();
  if (!subject || !description) return NextResponse.json({ success: false, message: 'Subject and description are required' }, { status: 400 });
  if (!PRIORITIES.includes(priority)) return NextResponse.json({ success: false, message: 'Priority must be Low, Medium or High' }, { status: 400 });

  const me = who(req);
  const doc = {
    subject, description, priority, status: 'open',
    admin_id: me.id, admin_name: me.name, admin_email: me.email, admin_type: me.type,
    created_at: new Date(), updated_at: new Date(),
  };
  const col = await DatabaseService.getCollection('support_tickets');
  const { insertedId } = await col.insertOne(doc);

  let emailed = false;
  try {
    const to = process.env.SUPPORT_EMAIL ? [process.env.SUPPORT_EMAIL] : await emailService.adminEmails();
    emailed = to.length > 0 && await emailService.sendEmail({
      to,
      subject: `[Support ${priority.toUpperCase()}] ${subject}`,
      html: emailService.layout(`<h2 style="margin:0 0 12px">New admin support ticket</h2>
        <p><strong>From:</strong> ${esc(me.name)} (${esc(me.id)}${me.email ? `, ${esc(me.email)}` : ''})<br>
        <strong>Priority:</strong> ${esc(priority)}<br><strong>Subject:</strong> ${esc(subject)}</p>
        <p style="white-space:pre-wrap">${esc(description)}</p>
        <p style="color:#666;font-size:12px">Ticket ${insertedId} · collection <code>support_tickets</code></p>`),
      text: `Support ticket from ${me.name} (${me.id}) [${priority}]\n${subject}\n\n${description}`,
    });
  } catch (e) {
    console.error('support ticket email failed:', e);
  }
  await col.updateOne({ _id: insertedId }, { $set: { emailed } });

  return NextResponse.json({
    success: true,
    data: { ...doc, _id: insertedId, emailed },
    message: emailed ? 'Ticket submitted — support has been emailed.' : 'Ticket saved, but the support email could not be sent. Please also contact support directly.',
  }, { status: 201 });
}

export const GET = withSecurity(handleGET, SecurityPresets.manager);
export const POST = withSecurity(handlePOST, SecurityPresets.manager);
