import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '../../../../lib/database';
import {
  SecurityMiddleware,
  InputSanitizer
} from '../../../../lib/security';
import { EARNER_ROLES, moneyRules } from '../../../../lib/earnings';

// Astrologers, pandits and sellers ask for a payout of their balance here (the path is historical).
// The amount is reserved until an admin approves (sent) or rejects it in Money → Payouts.
const canWithdraw = (t: unknown) => (EARNER_ROLES as readonly string[]).includes(String(t));
/** His design: pandits ₹50,000 and sellers ₹1,00,000 a day; astrologers keep ₹50,000 per request. */
const DAILY_MAX: Record<string, number> = { pandit: 50000, merch: 100000 };

// GET - Get pending payout status for astrologer
export async function GET(request: NextRequest) {
  try {
    // Authenticate astrologer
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

    if (!canWithdraw(authenticatedUser.user_type)) {
      return NextResponse.json({
        success: false,
        error: 'ACCESS_DENIED',
        message: 'Only astrologers, pandits and sellers have payouts'
      }, { status: 403 });
    }

    const astrologerId = authenticatedUser.userId as string;
    const transactionsCollection = await DatabaseService.getCollection('transactions');

    // Check for pending payout request
    const pendingPayout = await transactionsCollection.findOne({
      user_id: astrologerId,
      transaction_type: 'withdrawal',
      status: 'pending'
    });

    if (pendingPayout) {
      return NextResponse.json({
        success: true,
        data: {
          pending_payout: {
            request_id: pendingPayout.transaction_id || pendingPayout._id?.toString(),
            amount: pendingPayout.amount,
            status: pendingPayout.status,
            payment_method: pendingPayout.payment_method,
            requested_at: pendingPayout.created_at,
            on_hold: !!pendingPayout.on_hold
          }
        }
      });
    }

    return NextResponse.json({
      success: true,
      data: {
        pending_payout: null
      }
    });

  } catch (error) {
    console.error('Error fetching payout status:', error);
    return NextResponse.json({
      success: false,
      error: 'INTERNAL_SERVER_ERROR',
      message: 'An error occurred while fetching payout status'
    }, { status: 500 });
  }
}

// POST - Submit payout request
export async function POST(request: NextRequest) {
  try {
    const ip = request.headers.get('x-forwarded-for') || request.headers.get('x-real-ip') || 'unknown';

    // Authenticate astrologer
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

    if (!canWithdraw(authenticatedUser.user_type)) {
      return NextResponse.json({
        success: false,
        error: 'ACCESS_DENIED',
        message: 'Only astrologers, pandits and sellers can request payouts'
      }, { status: 403 });
    }

    // Parse and sanitize request body
    const body = await request.json();
    const sanitizedBody = InputSanitizer.sanitizeMongoQuery(body);

    const { amount, method, note } = sanitizedBody;
    const role = String(authenticatedUser.user_type);

    // Validate amount
    const withdrawalAmount = Number(amount);
    const minPayout = (await moneyRules()).minimumPayout; // Settings → General
    if (isNaN(withdrawalAmount) || withdrawalAmount < minPayout) {
      return NextResponse.json({
        success: false,
        error: 'INVALID_AMOUNT',
        message: `Minimum payout amount is ₹${minPayout}`
      }, { status: 400 });
    }

    if (!DAILY_MAX[role] && withdrawalAmount > 50000) {
      return NextResponse.json({
        success: false,
        error: 'AMOUNT_TOO_HIGH',
        message: 'Maximum payout amount is ₹50,000 per request'
      }, { status: 400 });
    }

    const astrologerId = authenticatedUser.userId as string;
    const usersCollection = await DatabaseService.getCollection('users');
    const transactionsCollection = await DatabaseService.getCollection('transactions');

    const astrologer = await usersCollection.findOne({ user_id: astrologerId, user_type: role });
    if (!astrologer) {
      return NextResponse.json({ success: false, error: 'ASTROLOGER_NOT_FOUND', message: 'Profile not found' }, { status: 404 });
    }
    // pandits and sellers must be approved first (astrologers are checked by the app as before)
    if (role !== 'astrologer' && (astrologer.verification_status !== 'verified' || astrologer.account_status !== 'active')) {
      return NextResponse.json({ success: false, error: 'NOT_APPROVED', message: 'Your account must be approved before you can withdraw' }, { status: 403 });
    }
    if (DAILY_MAX[role]) {
      const since = new Date(); since.setHours(0, 0, 0, 0); // ponytail: server day (IST on the VPS)
      const [today] = await transactionsCollection.aggregate([
        { $match: { user_id: astrologerId, transaction_type: 'withdrawal', status: { $in: ['pending', 'completed'] }, created_at: { $gte: since } } },
        { $group: { _id: null, sum: { $sum: '$amount' } } },
      ]).toArray();
      const left = DAILY_MAX[role] - (Number(today?.sum) || 0);
      if (withdrawalAmount > left) {
        return NextResponse.json({ success: false, error: 'AMOUNT_TOO_HIGH', message: `Daily limit is ₹${DAILY_MAX[role].toLocaleString('en-IN')}. You can withdraw up to ₹${Math.max(0, left).toLocaleString('en-IN')} more today.` }, { status: 400 });
      }
    }

    // Check for saved payment method
    const hasUpi = astrologer.upi_id && astrologer.upi_id.trim() !== '';
    // Bank details are saved in bank_details.*; very old accounts have them at the top level
    const bank = (k: string) => String(astrologer.bank_details?.[k] ?? astrologer[k] ?? '').trim();
    const hasBank = bank('account_number') && bank('bank_name') && bank('ifsc_code');

    if (!hasUpi && !hasBank) {
      return NextResponse.json({
        success: false,
        error: 'NO_PAYMENT_METHOD',
        message: 'Please add UPI ID or bank account details in your profile before requesting payout'
      }, { status: 400 });
    }

    // Check available balance
    const availableBalance = Number(astrologer.wallet_balance) || 0;
    const reservedBalance = Number(astrologer.reserved_balance) || 0;
    const effectiveBalance = availableBalance - reservedBalance;

    if (withdrawalAmount > effectiveBalance) {
      return NextResponse.json({
        success: false,
        error: 'INSUFFICIENT_BALANCE',
        message: `Insufficient balance. Available: ₹${effectiveBalance.toFixed(2)}`
      }, { status: 400 });
    }

    // Check for existing pending payout
    const pendingPayout = await transactionsCollection.findOne({
      user_id: astrologerId,
      transaction_type: 'withdrawal',
      status: 'pending'
    });

    if (pendingPayout) {
      return NextResponse.json({
        success: false,
        error: 'PENDING_PAYOUT_EXISTS',
        message: 'You already have a pending payout request. Please wait for it to be processed.'
      }, { status: 400 });
    }

    // The method they picked, if saved; otherwise UPI first, then bank
    if ((method === 'upi' && !hasUpi) || (method === 'bank_transfer' && !hasBank)) {
      return NextResponse.json({ success: false, error: 'NO_PAYMENT_METHOD', message: method === 'upi' ? 'Add your UPI ID in your profile first' : 'Add your bank account in your profile first' }, { status: 400 });
    }
    const paymentMethod = method === 'bank_transfer' || (method !== 'upi' && !hasUpi) ? 'bank_transfer' : 'upi';
    const accountDetails = paymentMethod === 'upi'
      ? { upi_id: astrologer.upi_id }
      : {
          account_holder_name: bank('account_holder_name'),
          account_number: bank('account_number'),
          bank_name: bank('bank_name'),
          ifsc_code: bank('ifsc_code')
        };

    // Create transaction record
    const timestamp = Date.now();
    const transactionId = `txn_${timestamp}_${Math.random().toString(36).substr(2, 9)}`;
    const referenceId = `WD${timestamp}`;
    const now = new Date();

    // Format payment method for description
    const paymentMethodLabel = paymentMethod === 'upi' ? 'UPI' : 'Bank Transfer';
    const paymentTarget = paymentMethod === 'upi'
      ? astrologer.upi_id
      : `${bank('bank_name')} - ****${bank('account_number').slice(-4)}`;

    const transaction = {
      transaction_id: transactionId,
      reference_id: referenceId,
      user_id: astrologerId,
      user_type: role,
      transaction_type: 'withdrawal',
      ...(typeof note === 'string' && note.trim() && { notes: note.trim().slice(0, 300) }),
      amount: withdrawalAmount,
      status: 'pending',
      payment_method: paymentMethod,
      account_details: InputSanitizer.sanitizeMongoQuery(accountDetails),
      description: `Payout to ${paymentMethodLabel} (${paymentTarget})`,
      created_at: now,
      updated_at: now,
      request_ip: ip,
      metadata: {
        user_agent: request.headers.get('user-agent') || '',
        astrologer_name: astrologer.full_name,
        astrologer_email: astrologer.email_address
      }
    };

    // Reserve atomically: only succeeds if (wallet - already reserved) still covers it, so two quick
    // taps can never reserve more than the astrologer has.
    // ponytail: a double tap can still create two pending requests (each covered); add a partial unique index if that matters
    const reserved = await usersCollection.updateOne(
      { user_id: astrologerId, $expr: { $gte: [{ $subtract: [{ $ifNull: ['$wallet_balance', 0] }, { $ifNull: ['$reserved_balance', 0] }] }, withdrawalAmount] } },
      { $inc: { reserved_balance: withdrawalAmount }, $set: { updated_at: now } },
    );
    if (reserved.modifiedCount === 0) {
      return NextResponse.json({ success: false, error: 'INSUFFICIENT_BALANCE', message: 'Insufficient balance' }, { status: 400 });
    }
    try {
      await transactionsCollection.insertOne(transaction);
    } catch (e) {
      await usersCollection.updateOne({ user_id: astrologerId }, { $inc: { reserved_balance: -withdrawalAmount } });
      throw e;
    }

    return NextResponse.json({
      success: true,
      message: 'Payout request submitted successfully',
      data: {
        request_id: transactionId,
        amount: withdrawalAmount,
        status: 'pending',
        payment_method: paymentMethod,
        estimated_processing_time: '2-3 business days',
        remaining_balance: effectiveBalance - withdrawalAmount
      }
    });

  } catch (error) {
    console.error('Payout request error:', error);
    return NextResponse.json({
      success: false,
      error: 'INTERNAL_SERVER_ERROR',
      message: 'An error occurred while processing payout request'
    }, { status: 500 });
  }
}
