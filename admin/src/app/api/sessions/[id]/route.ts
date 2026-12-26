import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { ObjectId } from 'mongodb';
import { jwtVerify } from 'jose';
import { Media } from '@/models';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

export async function GET(request: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  try {
    // Verify authentication
    const token = request.cookies.get('auth-token')?.value;
    if (!token) {
      return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
    }

    try {
      const { payload } = await jwtVerify(token, JWT_SECRET);
      if (!['administrator', 'admin', 'manager'].includes(String(payload.user_type))) {
        return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
      }
    } catch {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }

    const { id } = await params;
    const sessionId = decodeURIComponent(id);

    const sessionsCollection = await DatabaseService.getCollection('sessions');
    // Accept either the Mongo _id (what the list links to) or the app's session_id.
    const session = (ObjectId.isValid(sessionId) ? await sessionsCollection.findOne({ _id: new ObjectId(sessionId) }) : null)
      || await sessionsCollection.findOne({ session_id: sessionId });
    if (!session) {
      return NextResponse.json({ error: 'Session not found' }, { status: 404 });
    }

    const key = session._id.toString();
    const baseUrl = `${process.env.NODE_ENV === 'production' ? 'https' : 'http'}://${request.headers.get('host')}`;
    const users = await DatabaseService.getCollection('users');
    const person = async (userId?: string) => {
      if (!userId) return null;
      const u = await users.findOne({ user_id: userId }, { projection: { password: 0, google_access_token: 0 } });
      if (!u) return { user_id: userId };
      return {
        _id: u._id.toString(), user_id: u.user_id, user_type: u.user_type, full_name: u.full_name,
        phone_number: u.phone_number, email_address: u.email_address, wallet_balance: u.wallet_balance,
        profile_image: await Media.resolveProfileImage(u, baseUrl),
      };
    };
    const [customer, astrologer, transactions, messages] = await Promise.all([
      person(session.user_id),
      person(session.astrologer_id),
      (await DatabaseService.getCollection('transactions')).find({ session_id: key }).sort({ created_at: 1 }).toArray(),
      session.session_type === 'chat'
        ? (await DatabaseService.getCollection('chat_messages')).find({ $or: [{ chat_session_id: key }, { session_id: key }] }).sort({ created_at: 1 }).limit(2000).toArray()
        : Promise.resolve([]),
    ]);
    const iso = (d: unknown) => (d instanceof Date ? d.toISOString() : d);

    return NextResponse.json({
      success: true,
      session: {
        ...session,
        _id: key,
        start_time: iso(session.start_time),
        end_time: iso(session.end_time ?? session.ended_at),
        created_at: iso(session.created_at),
        updated_at: iso(session.updated_at),
        last_message_time: iso(session.last_message_time),
        billing_updated_at: iso(session.billing_updated_at),
        customer,
        astrologer,
      },
      transactions: transactions.map(t => ({
        _id: t._id.toString(), transaction_id: t.transaction_id, transaction_type: t.transaction_type, amount: t.amount, gst_amount: t.gst_amount, gst_mode: t.gst_mode,
        status: t.status, description: t.description, created_at: iso(t.created_at),
      })),
      messages: messages.map(m => ({
        _id: m._id.toString(), sender_type: m.sender_type, type: m.type ?? m.message_type, content: m.content, image_url: m.image_url,
        created_at: iso(m.created_at ?? m.timestamp),
      })),
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}

export async function DELETE(
  request: NextRequest,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    // Verify authentication
    const token = request.cookies.get('auth-token')?.value;
    if (!token) {
      return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
    }

    try {
      const { payload } = await jwtVerify(token, JWT_SECRET);
      if (!['administrator', 'admin', 'manager'].includes(String(payload.user_type))) {
        return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
      }
    } catch {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }

    const { id } = await params;
    
    // Validate ObjectId
    if (!ObjectId.isValid(id)) {
      return NextResponse.json(
        { error: 'Invalid session ID' },
        { status: 400 }
      );
    }

    // Connect to MongoDB
    const sessionsCollection = await DatabaseService.getCollection('sessions');

    const result = await sessionsCollection.deleteOne({ _id: new ObjectId(id) });
    if (result.deletedCount === 0) {
      return NextResponse.json(
        { error: 'Session not found' },
        { status: 404 }
      );
    }

    return NextResponse.json({
      message: 'Session deleted successfully'
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}