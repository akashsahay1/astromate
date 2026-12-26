import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { ObjectId } from 'mongodb';
import { jwtVerify } from 'jose';
import { alertUser, inr } from '@/lib/alerts';
import { NotificationType } from '@/lib/notifications';
import { fetchCapturedPayment, getRazorpayConfig, settleRazorpayPayment } from '@/lib/razorpay';

const JWT_SECRET = new TextEncoder().encode(
  process.env.JWT_SECRET!
);

// PATCH - Update transaction status (admin only, for dispute resolution)
export async function PATCH(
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
      if (!['administrator', 'manager'].includes(String(payload.user_type))) { // managers: middleware checks their access
        return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
      }
    } catch {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }

    const body = await request.json();
    const { status, admin_action, admin_notes } = body;
    const { id: transactionId } = await params;

    if (!transactionId) {
      return NextResponse.json({
        success: false,
        error: 'Missing transaction ID'
      }, { status: 400 });
    }

    if (!status || !admin_action) {
      return NextResponse.json({
        success: false,
        error: 'Missing required fields: status, admin_action'
      }, { status: 400 });
    }

    // Hold on review (his design): a payout stays pending, flagged, with a note for the team
    if (admin_action === 'hold' || admin_action === 'unhold') {
      const hold = admin_action === 'hold';
      const r = await (await DatabaseService.getCollection('transactions')).updateOne(
        { _id: new ObjectId(transactionId), transaction_type: 'withdrawal', status: 'pending' },
        hold ? { $set: { on_hold: true, hold_note: String(admin_notes || '').slice(0, 500), held_at: new Date(), updated_at: new Date() } }
          : { $unset: { on_hold: '', hold_note: '', held_at: '' }, $set: { updated_at: new Date() } });
      if (!r.matchedCount) return NextResponse.json({ success: false, error: 'Only a pending payout can be held' }, { status: 400 });
      return NextResponse.json({ success: true, message: hold ? 'Payout put on hold' : 'Hold removed', transaction_id: transactionId, new_status: 'pending', admin_action });
    }

    // Validate status
    if (!['completed', 'failed', 'cancelled'].includes(status)) {
      return NextResponse.json({
        success: false,
        error: 'Invalid status. Must be: completed, failed, or cancelled'
      }, { status: 400 });
    }

    // Connect to MongoDB
    const transactionsCollection = await DatabaseService.getCollection('transactions');

    // Get the current transaction
    const currentTransaction = await transactionsCollection.findOne({
      _id: new ObjectId(transactionId)
    });

    if (!currentTransaction) {
      return NextResponse.json({
        success: false,
        error: 'Transaction not found'
      }, { status: 404 });
    }

    // Only allow updates for pending transactions
    if (currentTransaction.status !== 'pending') {
      return NextResponse.json({
        success: false,
        error: 'Only pending transactions can be updated'
      }, { status: 400 });
    }

    // Approving anything but a payout never invents money: a Razorpay payment is completed (wallet credited / order
    // paid) only when Razorpay itself confirms it was captured, through the same settle step as the app and webhook.
    if (status === 'completed' && currentTransaction.transaction_type !== 'withdrawal') {
      const orderId = currentTransaction.payment_method === 'razorpay' && currentTransaction.razorpay_order_id;
      const cfg = orderId ? await getRazorpayConfig() : null;
      if (!orderId || !cfg) {
        return NextResponse.json({ success: false, error: 'This transaction can\'t be approved by hand' }, { status: 400 });
      }
      const payment = await fetchCapturedPayment(String(orderId), cfg);
      if (payment === null) return NextResponse.json({ success: false, error: 'Could not reach Razorpay. Please try again.' }, { status: 502 });
      if (!payment) return NextResponse.json({ success: false, error: 'Razorpay has not received this payment, so nothing was credited' }, { status: 400 });
      const r = await settleRazorpayPayment({ razorpayOrderId: String(orderId), paymentId: payment.id, paidAmountPaise: Number(payment.amount), details: payment });
      if (!r.ok) return NextResponse.json({ success: false, error: r.message }, { status: r.status });
      await transactionsCollection.updateOne({ _id: currentTransaction._id }, { $set: { admin_action, admin_notes, admin_updated_at: new Date() } });
      return NextResponse.json({ success: true, message: 'Payment confirmed with Razorpay', transaction_id: transactionId, new_status: 'completed', admin_action });
    }

    // A refund taken back since the request may have left less than the payout
    if (status === 'completed' && currentTransaction.transaction_type === 'withdrawal') {
      const u = await (await DatabaseService.getCollection('users')).findOne({ user_id: currentTransaction.user_id }, { projection: { wallet_balance: 1 } });
      if ((Number(u?.wallet_balance) || 0) < Number(currentTransaction.amount)) {
        return NextResponse.json({ success: false, error: `Their balance is now ${inr(u?.wallet_balance)}, less than this payout. Reject it so they can ask again.` }, { status: 400 });
      }
    }

    // Build update data
    const updateData = {
      status: status,
      admin_action: admin_action,
      admin_notes: admin_notes,
      admin_updated_at: new Date(),
      updated_at: new Date()
    };
    const unhold = { on_hold: '', hold_note: '', held_at: '' };

    // Claim it first (pending → decided once), so two clicks or two admins can't move the balance twice
    const claimed = await transactionsCollection.updateOne({ _id: currentTransaction._id, status: 'pending' }, { $set: updateData, $unset: unhold });
    if (claimed.modifiedCount === 0) {
      return NextResponse.json({ success: false, error: 'This transaction was already processed' }, { status: 409 });
    }

    // Handle wallet balance updates for withdrawal transactions
    if (currentTransaction.transaction_type === 'withdrawal') {
      const usersCollection = await DatabaseService.getCollection('users');
      const withdrawalAmount = currentTransaction.amount || 0;

      if (status === 'completed') {
        // Approved: Deduct from wallet_balance and clear reserved_balance
        await usersCollection.updateOne(
          { user_id: currentTransaction.user_id },
          [
            {
              $set: {
                wallet_balance: {
                  $subtract: [
                    { $ifNull: ['$wallet_balance', 0] },
                    withdrawalAmount
                  ]
                },
                reserved_balance: {
                  $subtract: [
                    { $ifNull: ['$reserved_balance', 0] },
                    withdrawalAmount
                  ]
                },
                total_withdrawn: {
                  $add: [
                    { $ifNull: ['$total_withdrawn', 0] },
                    withdrawalAmount
                  ]
                },
                last_payout_at: new Date(),
                updated_at: new Date()
              }
            }
          ]
        );
      } else if (status === 'failed' || status === 'cancelled') {
        // Rejected: Release the reserved_balance (don't deduct from wallet)
        await usersCollection.updateOne(
          { user_id: currentTransaction.user_id },
          [
            {
              $set: {
                reserved_balance: {
                  $subtract: [
                    { $ifNull: ['$reserved_balance', 0] },
                    withdrawalAmount
                  ]
                },
                updated_at: new Date()
              }
            }
          ]
        );
      }
    }

    if (currentTransaction.transaction_type === 'withdrawal') {
      alertUser(String(currentTransaction.user_id), status === 'completed' ? 'Payout sent' : 'Payout not processed',
        status === 'completed' ? `${inr(currentTransaction.amount)} has been sent to your ${currentTransaction.payment_method === 'upi' ? 'UPI ID' : 'bank account'}.` : `Your payout of ${inr(currentTransaction.amount)} was ${status}.${admin_notes ? ` Note: ${admin_notes}` : ''} The amount is back in your balance.`,
        { transaction_id: transactionId, status }, NotificationType.WITHDRAWAL_PROCESSED);
    }
    return NextResponse.json({
      success: true,
      message: `Transaction ${admin_action}d successfully`,
      transaction_id: transactionId,
      new_status: status,
      admin_action: admin_action
    });

  } catch (error) {
    console.error('Transaction update error:', error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error'
    }, { status: 500 });
  }
}

// GET - Get individual transaction details (admin only)
export async function GET(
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
      if (!['administrator', 'manager'].includes(String(payload.user_type))) { // managers: middleware checks their access
        return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
      }
    } catch {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }

    const { id: transactionId } = await params;

    if (!transactionId) {
      return NextResponse.json({
        success: false,
        error: 'Missing transaction ID'
      }, { status: 400 });
    }

    // Connect to MongoDB
    const transactionsCollection = await DatabaseService.getCollection('transactions');

    // Get the transaction with user details
    const transaction = await transactionsCollection.findOne({
      _id: new ObjectId(transactionId)
    });
    if (!transaction) {
      return NextResponse.json({
        success: false,
        error: 'Transaction not found'
      }, { status: 404 });
    }

    // Format response
    const formattedTransaction = {
      ...transaction,
      _id: transaction._id.toString(),
      user_id: transaction.user_id?.toString(),
      created_at: transaction.created_at.toISOString(),
      updated_at: transaction.updated_at?.toISOString()
    };

    return NextResponse.json({
      success: true,
      data: {
        transaction: formattedTransaction
      }
    });

  } catch (error) {
    console.error('Get transaction error:', error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error'
    }, { status: 500 });
  }
}