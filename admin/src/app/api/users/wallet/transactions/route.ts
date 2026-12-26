import { NextRequest, NextResponse } from 'next/server';
import { expireAbandonedRazorpayOrders } from '@/lib/razorpay';
import DatabaseService from '@/lib/database';

import { jwtVerify } from 'jose';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

export async function GET(request: NextRequest) {
  try {
    // Get token from header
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

    // Get query parameters
    const url = new URL(request.url);
    const limit = parseInt(url.searchParams.get('limit') || '20');
    const offset = parseInt(url.searchParams.get('offset') || '0');
    const type = url.searchParams.get('type'); // 'credit' or 'debit'

    // Connect to MongoDB
    const transactionsCollection = await DatabaseService.getCollection('transactions');

    // Build query for user transactions (debits from user_id or credits to user_id)
    const query: Record<string, unknown> = {
      $or: [
        { user_id: payload.userId as string },
        { recipient_user_id: payload.userId as string }
      ]
    };

    if (type) {
      query.transaction_type = type;
    }

    // Abandoned Razorpay checkouts: cancel after 30 min and keep them out of the user's history
    await expireAbandonedRazorpayOrders(payload.userId as string);
    query.status = { $ne: 'cancelled' };

    // Get transactions
    const transactions = await transactionsCollection
      .find(query)
      .sort({ created_at: -1 })
      .skip(offset)
      .limit(limit)
      .toArray();

    // Get total count
    const totalCount = await transactionsCollection.countDocuments(query);
    const hasMore = (offset + limit) < totalCount;
    // Format transactions for mobile app
    const formattedTransactions = transactions.map(transaction => ({
      id: transaction._id.toString(),
      type: transaction.transaction_type,
      amount: transaction.amount,
      // the app prints this line as it is, so GST shows there without an app update
      // The app shows only this line, so the GST goes in it
      description: transaction.gst_mode === 'exclusive'
        ? `${transaction.description} · ₹${Number(transaction.base_amount).toFixed(2)} + ₹${Number(transaction.gst_amount).toFixed(2)} GST (${transaction.gst_rate}%) = ₹${Number(transaction.total_amount).toFixed(2)} paid`
        : transaction.gst_mode === 'wallet' ? `${transaction.description} · GST paid at recharge`
        : transaction.gst_amount > 0 ? `${transaction.description} · incl. ₹${Number(transaction.gst_amount).toFixed(2)} GST` : transaction.description,
      gst_rate: transaction.gst_rate,
      gst_amount: transaction.gst_amount,
      gst_mode: transaction.gst_mode,
      base_amount: transaction.base_amount,
      total_amount: transaction.total_amount,
      created_at: transaction.created_at,
      payment_id: transaction.payment_id,
      payment_method: transaction.payment_method,
      status: transaction.status
    }));

    return NextResponse.json({
      success: true,
      data: {
        transactions: formattedTransactions,
        has_more: hasMore,
        total_count: totalCount
      }
    });

  } catch(error) {
    console.error('Error fetching wallet transactions:', error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while retrieving wallet transactions'
    }, { status: 500 });
  }
}