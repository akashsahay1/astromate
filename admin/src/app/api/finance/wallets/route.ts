import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { SecurityMiddleware } from '@/lib/security';

export async function GET(request: NextRequest) {
  try {
    // Authenticate user (only admins can view all wallets)
    let authenticatedUser;
    try {
      authenticatedUser = await SecurityMiddleware.authenticateRequest(request);
    } catch {
      return NextResponse.json({
        success: false,
        error: 'AUTHENTICATION_REQUIRED',
        message: 'Valid authentication token is required'
      }, { status: 401 });
    }

    // Only administrators can view all wallet data
    if (!['administrator', 'manager'].includes(String(authenticatedUser.user_type))) { // managers: middleware checks their access
      return NextResponse.json({
        success: false,
        error: 'ACCESS_DENIED',
        message: 'Only administrators can access wallet data'
      }, { status: 403 });
    }

    const url = new URL(request.url);
    const page = parseInt(url.searchParams.get('page') || '1');
    const limit = parseInt(url.searchParams.get('limit') || '30');
    const search = url.searchParams.get('search') || '';
    const userType = url.searchParams.get('type') || '';
    const status = url.searchParams.get('status') || '';
    const minBalance = url.searchParams.get('min_balance') || '';
    const maxBalance = url.searchParams.get('max_balance') || '';
    
    const skip = (page - 1) * limit;

    const usersCollection = await DatabaseService.getCollection('users');
    const sessionsCollection = await DatabaseService.getCollection('sessions');
    const transactionsCollection = await DatabaseService.getCollection('transactions');
    
    const wallets = [];
    
    // Build query for search
    let mongoQuery: Record<string, unknown> = {};
    if (search) {
      mongoQuery = {
        $or: [
          { full_name: { $regex: search, $options: 'i' } },
          { email_address: { $regex: search, $options: 'i' } },
          { phone_number: { $regex: search, $options: 'i' } }
        ]
      };
    }
    
    // Build user type filter for unified users collection
    // Customers, and everyone who earns (admins/managers have no wallet)
    const WALLET_TYPES = ['customer', 'astrologer', 'pandit', 'merch'];
    mongoQuery.user_type = WALLET_TYPES.includes(userType) ? userType : { $in: WALLET_TYPES };
    if (status) mongoQuery.account_status = status;
    if (minBalance || maxBalance) {
      const range: Record<string, number> = {};
      if (minBalance) range.$gte = Number(minBalance);
      if (maxBalance) range.$lte = Number(maxBalance);
      mongoQuery.wallet_balance = range;
    }
    
    // Get users with wallet data
    const users = await usersCollection
      .find(mongoQuery)
      .limit(limit)
      .skip(skip)
      .toArray();
    
    for (const user of users) {
      const userId = user._id.toString();
      // Transactions/sessions reference either the custom user_id (user_xxx) or the ObjectId string
      const ids = user.user_id ? [userId, String(user.user_id)] : [userId];

      // Get user transactions from transactions collection
      const userTransactions = await transactionsCollection
        .find({ user_id: { $in: ids } })
        .sort({ created_at: -1 })
        .toArray();
      
      // Totals of money that really moved (pending, failed and cancelled rows don't count)
      const done = userTransactions.filter(t => !t.status || t.status === 'completed');
      const total = (...types: string[]) => done.filter(t => types.includes(t.transaction_type)).reduce((sum, t) => sum + (Number(t.amount) || 0), 0);
      const isCustomer = (user.user_type || 'customer') === 'customer';
      
      // Get sessions for session count
      const userSessions = await sessionsCollection
        .find({ 
          $or: [
            { customer_id: { $in: ids } },
            { astrologer_id: { $in: ids } }
          ]
        })
        .toArray();
      
      const lastTransaction = userTransactions.length > 0 ? 
        userTransactions[0].created_at : 
        user.created_at;
      
      wallets.push({
        _id: user._id,
        user_id: user.user_id || userId,
        user_name: user.full_name || 'Unknown User',
        user_type: user.user_type || 'customer',
        email: user.email_address,
        phone: user.phone_number,
        wallet_balance: user.wallet_balance || 0,
        reserved_balance: Number(user.reserved_balance) || 0,
        total_spent: isCustomer ? total('debit', 'payment') - total('refund') : 0,
        total_earned: isCustomer ? 0 : total('credit') - total('debit'),
        total_recharged: isCustomer ? total('credit', 'recharge') : 0,
        total_withdrawn: isCustomer ? 0 : total('withdrawal'),
        session_count: userSessions.length,
        status: user.account_status || 'active',
        last_transaction: lastTransaction,
        created_at: user.created_at,
        transaction_count: userTransactions.length
      });
    }
    
    // Sort by last transaction date
    wallets.sort((a, b) => new Date(b.last_transaction).getTime() - new Date(a.last_transaction).getTime());
    
    // Apply pagination based on the results we fetched
    // Since we already applied limit/skip to the DB query, don't slice again
    
    // Get total count for pagination
    const totalCount = await usersCollection.countDocuments(mongoQuery);
    
    const totalPages = Math.ceil(totalCount / limit);
    const hasNextPage = page < totalPages;
    const hasPrevPage = page > 1;

    // Totals across all matching wallets (not just this page)
    const [agg] = await usersCollection.aggregate([
      { $match: mongoQuery },
      { $group: {
        _id: null,
        totalBalance: { $sum: { $ifNull: ['$wallet_balance', 0] } },
        customers: { $sum: { $cond: [{ $eq: ['$user_type', 'customer'] }, 1, 0] } },
        astrologers: { $sum: { $cond: [{ $eq: ['$user_type', 'astrologer'] }, 1, 0] } },
        pandits: { $sum: { $cond: [{ $eq: ['$user_type', 'pandit'] }, 1, 0] } },
        sellers: { $sum: { $cond: [{ $eq: ['$user_type', 'merch'] }, 1, 0] } }
      } }
    ]).toArray();
    const summary = { totalBalance: agg?.totalBalance || 0, customers: agg?.customers || 0, astrologers: agg?.astrologers || 0, pandits: agg?.pandits || 0, sellers: agg?.sellers || 0 };

    return NextResponse.json({
      success: true,
      data: {
        summary,
        wallets,
        pagination: {
          currentPage: page,
          totalPages,
          totalCount,
          hasNextPage,
          hasPrevPage
        }
      }
    });
    
  } catch(error) {
    console.error(error);
    return NextResponse.json(
      { success: false, error: 'Failed to fetch wallets' },
      { status: 500 }
    );
  }
}