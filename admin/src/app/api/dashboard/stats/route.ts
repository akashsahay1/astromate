import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '../../../../lib/database';
import { QueryOptimizer, PerformanceMonitor } from '../../../../lib/performance-cache';
import { jwtVerify } from 'jose';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

export async function GET(request: NextRequest) {
  const endTimer = PerformanceMonitor.startTimer('dashboard-stats');
  
  try {
    // Verify authentication
    const token = request.cookies.get('auth-token')?.value;
    if (!token) {
      return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
    }

    try {
      const { payload } = await jwtVerify(token, JWT_SECRET);
      if (payload.user_type !== 'administrator') {
        return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
      }
    } catch {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }

    // Use cached aggregation for better performance
    const stats = await QueryOptimizer.getCachedAggregation(
      'dashboard-stats',
      async () => {
        const usersCollection = await DatabaseService.getCollection('users');
        const sessionsCollection = await DatabaseService.getCollection('sessions');

        // Optimized aggregation pipeline for users
        const [statsResult] = await usersCollection.aggregate([
          {
            $facet: {
              customerCount: [
                { $match: { user_type: 'customer', account_status: { $nin: ['banned', 'deleted'] } } },
                { $count: 'total' }
              ],
              astrologerCount: [
                { $match: { user_type: 'astrologer', account_status: { $nin: ['banned', 'deleted'] } } },
                { $count: 'total' }
              ],
              panditCount: [
                { $match: { user_type: 'pandit', account_status: { $nin: ['banned', 'deleted'] } } },
                { $count: 'total' }
              ],
              sellerCount: [
                { $match: { user_type: 'merch', account_status: { $nin: ['banned', 'deleted'] } } },
                { $count: 'total' }
              ],
              // astrologers, pandits and merch sellers share one approval queue
              pendingApprovals: [
                { $match: { user_type: { $in: ['astrologer', 'pandit', 'merch'] }, account_status: { $nin: ['banned', 'deleted'] }, verification_status: { $in: ['pending', 'unverified'] }, profile_submitted_at: { $exists: true } } },
                { $count: 'total' }
              ],
              onlineAstrologers: [
                { $match: { user_type: 'astrologer', account_status: 'active', is_online: true } },
                { $count: 'total' }
              ],
              newUsersToday: [
                { $match: { user_type: { $in: ['customer', 'astrologer', 'pandit', 'merch'] }, account_status: { $ne: 'deleted' }, created_at: { $gte: new Date(new Date().setHours(0, 0, 0, 0)) } } },
                { $count: 'total' }
              ],
              recentCustomers: [
                { $match: { user_type: 'customer', account_status: { $nin: ['banned', 'deleted'] } } },
                { $sort: { created_at: -1 } },
                { $limit: 15 },
                {
                  $project: {
                    full_name: 1,
                    email_address: 1,
                    phone_number: 1,
                    account_status: 1,
                    created_at: 1
                  }
                }
              ]
            }
          }
        ]).toArray();

        // Get session stats
        const [sessionStats] = await sessionsCollection.aggregate([
          {
            $facet: {
              totalSessions: [
                { $match: { status: 'completed' } },
                { $count: 'total' }
              ],
              totalRevenue: [
                { $match: { status: 'completed' } },
                { $group: { _id: null, total: { $sum: '$total_amount' } } }
              ],
              byType: [
                { $match: { status: 'completed' } },
                { $group: { _id: '$session_type', total: { $sum: 1 } } }
              ],
              todaySessions: [
                {
                  $match: {
                    status: 'completed',
                    // sessions store created_at as a Date (older rows as ISO strings); match both
                    $or: [{ created_at: { $gte: new Date(new Date().setHours(0, 0, 0, 0)) } }, { created_at: { $gte: new Date(new Date().setHours(0, 0, 0, 0)).toISOString() } }]
                  }
                },
                { $count: 'total' }
              ],
              todayRevenue: [
                {
                  $match: {
                    status: 'completed',
                    // sessions store created_at as a Date (older rows as ISO strings); match both
                    $or: [{ created_at: { $gte: new Date(new Date().setHours(0, 0, 0, 0)) } }, { created_at: { $gte: new Date(new Date().setHours(0, 0, 0, 0)).toISOString() } }]
                  }
                },
                { $group: { _id: null, total: { $sum: '$total_amount' } } }
              ]
            }
          }
        ]).toArray();

        return {
          totalCustomers: statsResult.customerCount[0]?.total || 0,
          totalAstrologers: statsResult.astrologerCount[0]?.total || 0,
          totalPandits: statsResult.panditCount[0]?.total || 0,
          totalSellers: statsResult.sellerCount[0]?.total || 0,
          pendingProductApprovals: await (await DatabaseService.getCollection('products')).countDocuments({ approval_status: 'pending' }),
          totalSessions: sessionStats.totalSessions[0]?.total || 0,
          totalRevenue: sessionStats.totalRevenue[0]?.total || 0,
          todaySessions: sessionStats.todaySessions[0]?.total || 0,
          todayRevenue: sessionStats.todayRevenue[0]?.total || 0,
          recentCustomers: statsResult.recentCustomers,
          pendingApprovals: statsResult.pendingApprovals[0]?.total || 0,
          onlineAstrologers: statsResult.onlineAstrologers[0]?.total || 0,
          newUsersToday: statsResult.newUsersToday[0]?.total || 0,
          sessionsByType: Object.fromEntries((sessionStats.byType || []).map((t: { _id: string; total: number }) => [t._id || 'other', t.total])),
          pendingOrders: await (await DatabaseService.getCollection('orders')).countDocuments({ status: { $in: ['pending', 'confirmed', 'processing'] } }),
        };
      },
      2 * 60 * 1000 // Cache for 2 minutes
    );

    endTimer();

    return NextResponse.json({
      success: true,
      ...(stats as Record<string, unknown>)
    });

  } catch (error) {
    endTimer();
    console.error('Dashboard stats error:', error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}