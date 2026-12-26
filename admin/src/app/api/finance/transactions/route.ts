import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { ObjectId } from 'mongodb';
import { SecurityMiddleware } from '@/lib/security';

export async function GET(request: NextRequest) {
  try {
    // Authenticate user (only admins can view all transactions)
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

    // Only administrators can view all transactions
    if (!['administrator', 'manager'].includes(String(authenticatedUser.user_type))) { // managers: middleware checks their access
      return NextResponse.json({
        success: false,
        error: 'ACCESS_DENIED',
        message: 'Only administrators can access transaction data'
      }, { status: 403 });
    }

    const url = new URL(request.url);
    const page = parseInt(url.searchParams.get('page') || '1');
    const limit = parseInt(url.searchParams.get('limit') || '30');
    const search = url.searchParams.get('search') || '';
    const userId = url.searchParams.get('user_id') || '';
    const transactionType = url.searchParams.get('type') || '';
    const status = url.searchParams.get('status') || '';
    const dateFrom = url.searchParams.get('date_from') || '';
    const dateTo = url.searchParams.get('date_to') || '';
    
    const skip = (page - 1) * limit;
    
    const transactionsCollection = await DatabaseService.getCollection('transactions');
    const usersCollection = await DatabaseService.getCollection('users'); // All users are here
    
    // Build query for filtering
    const and: Record<string, unknown>[] = [];

    if (userId) {
      // Transactions store either the custom user_id (user_xxx) or the ObjectId string; match both.
      const ids = [userId];
      const u = await usersCollection.findOne(ObjectId.isValid(userId) ? { _id: new ObjectId(userId) } : { user_id: userId });
      if (u) ids.push(u._id.toString(), ...(u.user_id ? [String(u.user_id)] : []));
      and.push({ user_id: { $in: ids } });
    }

    if (transactionType) {
      and.push({ transaction_type: transactionType });
    }

    if (status) {
      and.push({ status });
    }

    if (dateFrom || dateTo) {
      // created_at is stored as an ISO string by some writers and as a Date by others; match both.
      const s: Record<string, string> = {};
      const d: Record<string, Date> = {};
      if (dateFrom) { s.$gte = dateFrom; d.$gte = new Date(dateFrom); }
      if (dateTo) { s.$lte = `${dateTo}T23:59:59.999Z`; d.$lte = new Date(`${dateTo}T23:59:59.999Z`); }
      and.push({ $or: [{ created_at: s }, { created_at: d }] });
    }
    const mongoQuery: Record<string, unknown> = and.length ? { $and: and } : {};

    // Get transactions
    const transactions = await transactionsCollection
      .find(mongoQuery)
      .sort({ created_at: -1 })
      .skip(skip)
      .limit(limit)
      .toArray();
    
    // Enrich transactions with user data
    const enrichedTransactions = [];

    for (const transaction of transactions) {
      let userData = null;

      // Get user data from users collection - try user_id field first (for user_xxx format)
      userData = await usersCollection.findOne({ user_id: transaction.user_id });

      // Fallback: try as ObjectId
      if (!userData && transaction.user_id) {
        try {
          userData = await usersCollection.findOne({ _id: new ObjectId(transaction.user_id) });
        } catch {
          // Not a valid ObjectId, skip
        }
      }

      if (!userData) {
        console.error(`❌ User not found for transaction ${transaction._id}: ${transaction.user_id}`);
      }
      
      // Apply search filter if provided
      if (search && userData) {
        const searchLower = search.toLowerCase();
        const nameMatch = userData.full_name?.toLowerCase().includes(searchLower);
        const emailMatch = userData.email_address?.toLowerCase().includes(searchLower);
        const refMatch = transaction.reference_id?.toLowerCase().includes(searchLower);
        
        if (!nameMatch && !emailMatch && !refMatch) {
          continue;
        }
      } else if (search && !userData) {
        const refMatch = transaction.reference_id?.toLowerCase().includes(search.toLowerCase());
        if (!refMatch) {
          continue;
        }
      }
      
      enrichedTransactions.push({
        ...transaction,
        user_name: userData?.full_name || `User ${transaction.user_id?.slice(-4)}`,
        user_email: userData?.email_address || userData?.email || null,
        user_phone: userData?.phone_number || null,
        user_type: transaction.user_type || userData?.user_type || null
      });
    }
    
    // Get total count for pagination (approximate for search)
    const totalCount = search ? enrichedTransactions.length : await transactionsCollection.countDocuments(mongoQuery);
    const totalPages = Math.ceil(totalCount / limit);
    const hasNextPage = page < totalPages;
    const hasPrevPage = page > 1;

    // Totals by status for the current filters (search is not applied here)
    const byStatus = await transactionsCollection.aggregate([
      { $match: mongoQuery },
      { $group: { _id: '$status', count: { $sum: 1 }, amount: { $sum: { $ifNull: ['$amount', 0] } } } }
    ]).toArray();
    const summary = { totalAmount: 0, completedAmount: 0, pendingAmount: 0, pendingCount: 0 };
    for (const g of byStatus) {
      summary.totalAmount += g.amount;
      if (g._id === 'completed') summary.completedAmount = g.amount;
      if (g._id === 'pending') { summary.pendingAmount = g.amount; summary.pendingCount = g.count; }
    }

    return NextResponse.json({
      success: true,
      data: {
        summary,
        transactions: enrichedTransactions,
        pagination: {
          currentPage: page,
          totalPages,
          totalCount,
          hasNextPage,
          hasPrevPage
        }
      }
    });
    
  } catch (error) {
    console.error(error);
    return NextResponse.json(
      { success: false, error: 'Failed to fetch transactions' },
      { status: 500 }
    );
  }
}