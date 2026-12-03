import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { ObjectId } from 'mongodb';
import { jwtVerify } from 'jose';
import { chargeSessionTo } from '@/lib/session-billing';
import { SESSION_TYPES } from '@/lib/session-types';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

export async function GET(request: NextRequest) {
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

    const { searchParams } = new URL(request.url);
    const page = Math.max(1, parseInt(searchParams.get('page') || '1'));
    const limit = Math.min(1000, Math.max(1, parseInt(searchParams.get('limit') || '30')));
    const sessionType = searchParams.get('type'); // call, chat, video
    const status = searchParams.get('status');
    const search = (searchParams.get('search') || '').trim();
    const astrologer = (searchParams.get('astrologer') || '').trim();
    const fromDate = searchParams.get('fromDate') || '';
    const toDate = searchParams.get('toDate') || '';
    const minAmount = searchParams.get('minAmount') || '';
    const maxAmount = searchParams.get('maxAmount') || '';
    const rating = searchParams.get('rating') || '';
    const skip = (page - 1) * limit;

    const sessionsCollection = await DatabaseService.getCollection('sessions');
    const usersCollection = await DatabaseService.getCollection('users');
    const rx = (v: string) => ({ $regex: v.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), $options: 'i' });
    // Users are referenced by their custom user_id; find the ids whose name/phone/email match.
    const matchingUserIds = async (q: string, userType?: string) =>
      (await usersCollection.find(
        { ...(userType && { user_type: userType }), $or: [{ full_name: rx(q) }, { phone_number: rx(q) }, { email_address: rx(q) }, { user_id: q }] },
        { projection: { user_id: 1 } },
      ).limit(500).toArray()).map(u => u.user_id as string);

    const and: Record<string, unknown>[] = [];
    if (sessionType) and.push({ session_type: { $in: SESSION_TYPES[sessionType] || [sessionType] } });
    if (status) and.push({ status });
    if (search) {
      const ids = await matchingUserIds(search);
      and.push({ $or: [
        { session_id: rx(search) },
        ...(ObjectId.isValid(search) ? [{ _id: new ObjectId(search) }] : []),
        { user_id: { $in: ids } },
        { astrologer_id: { $in: ids } },
      ] });
    }
    if (astrologer) and.push({ astrologer_id: { $in: await matchingUserIds(astrologer, 'astrologer') } });
    if (fromDate || toDate) {
      const dateQuery: Record<string, Date> = {};
      if (fromDate) dateQuery.$gte = new Date(fromDate);
      if (toDate) {
        const endDate = new Date(toDate);
        endDate.setDate(endDate.getDate() + 1); // include the whole toDate
        dateQuery.$lt = endDate;
      }
      and.push({ created_at: dateQuery });
    }
    if (minAmount || maxAmount) {
      const amountQuery: Record<string, number> = {};
      if (minAmount) amountQuery.$gte = parseFloat(minAmount);
      if (maxAmount) amountQuery.$lte = parseFloat(maxAmount);
      and.push({ total_amount: amountQuery });
    }
    if (rating) {
      const r = { $gte: parseInt(rating) };
      and.push({ $or: [{ customer_rating: r }, { call_quality_rating: r }] });
    }
    const mongoQuery = and.length ? { $and: and } : {};

    const [totalCount, sessions] = await Promise.all([
      sessionsCollection.countDocuments(mongoQuery),
      sessionsCollection.find(mongoQuery).sort({ created_at: -1 }).skip(skip).limit(limit).toArray(),
    ]);

    // Join customer/astrologer names and (for chat) message counts for this page only.
    const userIds = [...new Set(sessions.flatMap(s => [s.user_id, s.astrologer_id]).filter(Boolean))];
    const users = userIds.length ? await usersCollection.find(
      { user_id: { $in: userIds } }, { projection: { user_id: 1, full_name: 1, phone_number: 1, email_address: 1 } },
    ).toArray() : [];
    const byId = new Map(users.map(u => [u.user_id as string, u]));
    const chatIds = sessions.filter(s => s.session_type === 'chat').map(s => s._id.toString());
    const counts = chatIds.length ? await (await DatabaseService.getCollection('chat_messages')).aggregate([
      // socket messages carry chat_session_id, REST messages session_id
      { $match: { $or: [{ chat_session_id: { $in: chatIds } }, { session_id: { $in: chatIds } }] } },
      { $group: { _id: { $ifNull: ['$chat_session_id', '$session_id'] }, n: { $sum: 1 } } },
    ]).toArray() : [];
    const msgCount = new Map(counts.map(c => [c._id as string, c.n as number]));
    const iso = (d: unknown) => (d instanceof Date ? d.toISOString() : d);

    const formattedSessions = sessions.map(session => {
      const c = byId.get(session.user_id);
      const a = byId.get(session.astrologer_id);
      return {
        ...session,
        _id: session._id.toString(),
        user_id: session.user_id ? session.user_id.toString() : session.user_id,
        astrologer_id: session.astrologer_id ? session.astrologer_id.toString() : session.astrologer_id,
        customer_name: c?.full_name || null,
        customer_phone: c?.phone_number || c?.email_address || null,
        astrologer_name: a?.full_name || null,
        astrologer_phone: a?.phone_number || a?.email_address || null,
        message_count: session.session_type === 'chat' ? msgCount.get(session._id.toString()) || 0 : undefined,
        start_time: iso(session.start_time),
        end_time: iso(session.end_time ?? session.ended_at),
        last_message_time: iso(session.last_message_time),
        created_at: iso(session.created_at),
        updated_at: iso(session.updated_at),
      };
    });

    const totalPages = Math.ceil(totalCount / limit);
    return NextResponse.json({
      success: true,
      data: {
        sessions: formattedSessions,
        pagination: { currentPage: page, totalPages, totalCount, limit, hasNextPage: page < totalPages, hasPrevPage: page > 1 },
      },
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}

export async function POST(request: NextRequest) {
  try {
    // Verify authentication
    const authHeader = request.headers.get('Authorization');
    const token = authHeader?.replace('Bearer ', '');

    if (!token) {
      return NextResponse.json({ 
        success: false,
        error: 'Unauthorized',
        message: 'No authentication token provided' 
      }, { status: 401 });
    }

    let payload;
    try {
      const result = await jwtVerify(token, JWT_SECRET);
      payload = result.payload;
    } catch {
      return NextResponse.json({ 
        success: false,
        error: 'Invalid token',
        message: 'Authentication token is invalid or expired' 
      }, { status: 401 });
    }

    // Verify user is either a customer or astrologer
    if (payload.user_type !== 'customer' && payload.user_type !== 'astrologer') {
      return NextResponse.json({ 
        success: false,
        error: 'Forbidden',
        message: 'Access denied. Valid user account required.' 
      }, { status: 403 });
    }

    // Parse request body
    const body = await request.json();
    const { sessionId, sessionType, astrologerId, userId } = body;

    if (!sessionId || !sessionType || !astrologerId || !userId) {
      return NextResponse.json({ 
        success: false,
        error: 'Missing required fields: sessionId, sessionType, astrologerId, userId' 
      }, { status: 400 });
    }

    const me = (payload.userId || payload.user_id) as string;
    if (userId !== me && astrologerId !== me) {
      return NextResponse.json({ success: false, error: 'Forbidden', message: 'You can only create your own sessions' }, { status: 403 });
    }

    // Connect to MongoDB
    const sessionsCollection = await DatabaseService.getCollection('sessions');

    // Check if session already exists to prevent duplicates
    // Chats/calls are created by the socket server, whose id is the record's _id (its session_id
    // field is a different value). Matching only session_id made a second "active" copy of every
    // chat, which a later chat request then "resumed" instead of ringing the expert.
    const { ObjectId } = await import('mongodb');
    const existingSession = await sessionsCollection.findOne(
      ObjectId.isValid(sessionId) ? { $or: [{ session_id: sessionId }, { _id: new ObjectId(sessionId) }] } : { session_id: sessionId }
    );
    if (existingSession) {
      return NextResponse.json({
        success: true,
        message: 'Session already exists',
        session: existingSession
      });
    }

    // Create session record
    
    const session = {
      session_id: sessionId,
      session_type: sessionType, // 'call', 'video', or 'chat'
      user_id: userId,
      astrologer_id: astrologerId,
      status: 'active',
      duration_minutes: 0,
      total_amount: 0.0,
      created_at: new Date(),
      updated_at: new Date(),
      billing_updated_at: null
    };

    const _result = await sessionsCollection.insertOne(session);
    return NextResponse.json({
      success: true,
      message: 'Session created successfully',
      sessionId
    });

  } catch(error) {
    console.error('Error creating session:', error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while creating the session'
    }, { status: 500 });
  }
}

export async function PATCH(request: NextRequest) {
  try {
    // Verify authentication
    const authHeader = request.headers.get('Authorization');
    const token = authHeader?.replace('Bearer ', '');

    if (!token) {
      return NextResponse.json({ 
        success: false,
        error: 'Unauthorized',
        message: 'No authentication token provided' 
      }, { status: 401 });
    }

    let payload;
    try {
      const result = await jwtVerify(token, JWT_SECRET);
      payload = result.payload;
    } catch {
      return NextResponse.json({ 
        success: false,
        error: 'Invalid token',
        message: 'Authentication token is invalid or expired' 
      }, { status: 401 });
    }

    // Verify user is either a customer or astrologer (only they can update billing)
    const userType = payload.user_type;
    if (userType !== 'customer' && userType !== 'astrologer') {
      return NextResponse.json({
        success: false,
        error: 'Forbidden',
        message: 'Access denied. Valid user account required.'
      }, { status: 403 });
    }

    // Parse request body
    const body = await request.json();
    const { sessionId, sessionType, durationMinutes, totalAmount } = body;

    if (!sessionId || !sessionType || durationMinutes === undefined || totalAmount === undefined) {
      return NextResponse.json({ 
        success: false,
        error: 'Missing required fields: sessionId, sessionType, durationMinutes, totalAmount' 
      }, { status: 400 });
    }

    // Connect to MongoDB
    const sessionsCollection = await DatabaseService.getCollection('sessions');

    // Get the session to find the user_id (customer who should be charged)
    // Try to find by _id first (mobile app sends _id), then by session_id
    let session = null;

    // Try finding by _id (ObjectId)
    try {
      const { ObjectId } = await import('mongodb');
      if (ObjectId.isValid(sessionId)) {
        session = await sessionsCollection.findOne({
          _id: new ObjectId(sessionId),
          session_type: sessionType
        });
      }
    } catch (_e) {
      // Not a valid ObjectId, try session_id
    }

    // If not found by _id, try session_id field
    if (!session) {
      session = await sessionsCollection.findOne({
        session_id: sessionId,
        session_type: sessionType
      });
    }

    if (!session) {
      console.log(`❌ [BILLING] Session not found: ${sessionId} with type ${sessionType}`);
      return NextResponse.json({
        success: false,
        error: `Session not found: ${sessionId} with type ${sessionType}`
      }, { status: 404 });
    }

    // Get user ID from JWT payload (handle both field naming conventions)
    const requestUserId = (payload.userId || payload.user_id) as string;
    console.log(`💰 [BILLING] Found session: ${session._id}, user_id: ${session.user_id}, request userId: ${requestUserId}`);

    // Billing runs on the customer's device only. Astrologers never bill sessions.
    if (userType !== 'customer' || session.user_id !== requestUserId) {
      return NextResponse.json({
        success: false,
        error: 'Forbidden',
        message: 'You can only update your own sessions'
      }, { status: 403 });
    }

    const charge = await chargeSessionTo(session, Number(totalAmount), Number(durationMinutes));
    if (!charge.ok) {
      return NextResponse.json({
        success: false,
        error: charge.reason === 'insufficient_balance' ? 'Insufficient balance' : charge.reason,
        error_code: charge.reason.toUpperCase(),
        message: charge.reason === 'insufficient_balance'
          ? `Insufficient wallet balance. Required: ₹${charge.required}, Current: ₹${charge.balance}`
          : 'Billing update rejected',
      }, { status: charge.reason === 'concurrent_update' ? 409 : 400 });
    }

    return NextResponse.json({
      success: true,
      message: 'Session billing updated successfully',
      sessionId,
      durationMinutes,
      totalAmount,
      amountDeducted: charge.amountDeducted
    });

  } catch(error) {
    console.error('Error updating session billing:', error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}

export async function DELETE(request: NextRequest) {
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

    const body = await request.json();
    const { sessionIds, deleteAll } = body;

    // Connect to MongoDB
    const sessionsCollection = await DatabaseService.getCollection('sessions');

    let result;
    if (deleteAll) {
      // Delete all sessions (be careful with this!)
      result = await sessionsCollection.deleteMany({});
    } else if (sessionIds && Array.isArray(sessionIds)) {
      // Delete specific sessions
      result = await sessionsCollection.deleteMany({
        _id: { $in: sessionIds.map((id: string) => new ObjectId(id)) }
      });
    } else {
      return NextResponse.json({ error: 'Invalid request' }, { status: 400 });
    }
    return NextResponse.json({
      message: `Successfully deleted ${result.deletedCount} sessions`,
      deletedCount: result.deletedCount
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}