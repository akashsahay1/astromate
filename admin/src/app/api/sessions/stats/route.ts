import { NextRequest, NextResponse } from 'next/server';
import { connectToDatabase } from '@/lib/mongodb';
import { SESSION_TYPES } from '@/lib/session-types';

// Admin-only (see middleware). Counts for the sessions list hero + status cards.
export async function GET(request: NextRequest) {
  try {
    const type = new URL(request.url).searchParams.get('type') || 'call'; // call, chat, video
    const { db } = await connectToDatabase();
    const sessions = db.collection('sessions');
    const match = { session_type: { $in: SESSION_TYPES[type] || [type] } };

    const now = new Date();
    const startOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    const [byStatusRows, todayRows] = await Promise.all([
      sessions.aggregate([
        { $match: match },
        { $group: { _id: '$status', count: { $sum: 1 }, revenue: { $sum: { $ifNull: ['$total_amount', 0] } } } },
      ]).toArray(),
      sessions.aggregate([
        { $match: { ...match, created_at: { $gte: startOfDay } } },
        { $group: {
          _id: null,
          count: { $sum: 1 },
          revenue: { $sum: { $ifNull: ['$total_amount', 0] } },
          completed: { $sum: { $cond: [{ $eq: ['$status', 'completed'] }, 1, 0] } },
          completedMinutes: { $sum: { $cond: [{ $eq: ['$status', 'completed'] }, { $ifNull: ['$duration_minutes', 0] }, 0] } },
        } },
      ]).toArray(),
    ]);

    const byStatus: Record<string, number> = {};
    let total = 0;
    let revenue = 0;
    for (const r of byStatusRows) {
      byStatus[String(r._id ?? 'unknown')] = r.count;
      total += r.count;
      revenue += r.revenue;
    }
    const t = todayRows[0] || { count: 0, revenue: 0, completed: 0, completedMinutes: 0 };

    // Chat only: average messages per chat started today.
    let avgMessagesToday = 0;
    if (type === 'chat' && t.count) {
      const ids = (await sessions.find({ ...match, created_at: { $gte: startOfDay } }, { projection: { _id: 1 } }).toArray()).map(s => s._id.toString());
      avgMessagesToday = Math.round((await db.collection('chat_messages').countDocuments({ $or: [{ chat_session_id: { $in: ids } }, { session_id: { $in: ids } }] })) / t.count);
    }

    return NextResponse.json({
      success: true,
      data: {
        total,
        revenue,
        byStatus,
        activeNow: (byStatus.active || 0) + (byStatus.connected || 0),
        totalToday: t.count,
        revenueToday: t.revenue,
        completedToday: t.completed,
        avgDurationToday: t.completed ? Math.round(t.completedMinutes / t.completed) : 0, // minutes
        avgMessagesToday,
      },
    });
  } catch (error) {
    console.error('Error fetching session statistics:', error);
    return NextResponse.json({ success: false, error: 'Failed to fetch session statistics' }, { status: 500 });
  }
}
