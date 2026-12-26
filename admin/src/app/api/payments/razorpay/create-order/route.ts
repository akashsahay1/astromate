import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '../../../../../lib/database';
import { SecurityMiddleware, InputSanitizer } from '../../../../../lib/security';
import { gstOnTop, gstRate } from '@/lib/gst';

export async function POST(request: NextRequest) {
  try {
    const ip = request.headers.get('x-forwarded-for') || request.headers.get('x-real-ip') || 'unknown';

    // Authenticate user
    let user;
    try {
      user = await SecurityMiddleware.authenticateRequest(request);
    } catch {
      return NextResponse.json({
        success: false,
        error: 'AUTHENTICATION_REQUIRED',
        message: 'Valid authentication token is required'
      }, { status: 401 });
    }

    // Parse and sanitize request body
    const body = await request.json();
    const sanitizedBody = InputSanitizer.sanitizeMongoQuery(body);
    
    const {
      currency = 'INR',
      order_id: shopOrderId,
      receipt,
      purpose = 'wallet_recharge',
      order_type = 'wallet'
    } = sanitizedBody;

    // Shop purchases are charged the order's own server-computed total, never a client amount
    let amount = sanitizedBody.amount as number;
    let shopOrder = null;
    if (purpose === 'product_purchase') {
      if (typeof shopOrderId !== 'string' || !ObjectId.isValid(shopOrderId)) {
        return NextResponse.json({ success: false, error: 'ORDER_REQUIRED', message: 'order_id is required for product purchases' }, { status: 400 });
      }
      shopOrder = await (await DatabaseService.getCollection('orders')).findOne({
        _id: new ObjectId(shopOrderId), user_id: user.userId as string, payment_status: { $ne: 'paid' }, status: { $ne: 'cancelled' },
      });
      if (!shopOrder) {
        return NextResponse.json({ success: false, error: 'ORDER_NOT_FOUND', message: 'Order not found or already paid' }, { status: 404 });
      }
      amount = Number(shopOrder.total_amount);
    } else if (purpose !== 'wallet_recharge') {
      return NextResponse.json({ success: false, error: 'INVALID_PURPOSE', message: 'Invalid payment purpose' }, { status: 400 });
    }

    // Comprehensive input validation
    if (!amount || typeof amount !== 'number' || amount <= 0) {
      return NextResponse.json({
        success: false,
        error: 'INVALID_AMOUNT',
        message: 'Amount must be a positive number greater than 0'
      }, { status: 400 });
    }

    // Validate amount limits (₹10 to ₹50,000)
    if (amount < 10 || amount > 50000) {
      return NextResponse.json({
        success: false,
        error: 'AMOUNT_OUT_OF_RANGE',
        message: 'Amount must be between ₹10 and ₹50,000'
      }, { status: 400 });
    }

    // Validate currency
    if (currency !== 'INR') {
      return NextResponse.json({
        success: false,
        error: 'INVALID_CURRENCY',
        message: 'Only INR currency is supported'
      }, { status: 400 });
    }

    // Get user from database to verify account status
    const usersCollection = await DatabaseService.getCollection('users');
    const dbUser = await usersCollection.findOne({
      user_id: user.userId as string,
      account_status: { $ne: 'banned' }
    });

    if (!dbUser) {
      return NextResponse.json({
        success: false,
        error: 'USER_NOT_FOUND',
        message: 'User account not found or suspended'
      }, { status: 404 });
    }

    if (dbUser.account_status !== 'active') {
      return NextResponse.json({
        success: false,
        error: 'ACCOUNT_INACTIVE',
        message: 'Account must be active to make payments'
      }, { status: 403 });
    }

    // Get encrypted Razorpay credentials from database
    const settingsCollection = await DatabaseService.getCollection('app_settings');
    const config = await settingsCollection.findOne({ type: 'general' });
    
    const configObj = config as Record<string, unknown>;
    const razorpayConfig = configObj?.razorpay as Record<string, unknown>;
    if (!razorpayConfig?.keyId || !razorpayConfig?.keySecret) {
      console.error('Missing Razorpay credentials in database configuration');
      return NextResponse.json({
        success: false,
        error: 'PAYMENT_SERVICE_UNAVAILABLE',
        message: 'Payment service is temporarily unavailable'
      }, { status: 503 });
    }

    // Get Razorpay credentials (stored as plain text in database)
    let RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET;
    try {
      RAZORPAY_KEY_ID = razorpayConfig.keyId as string;
      RAZORPAY_KEY_SECRET = razorpayConfig.keySecret as string;
    } catch (credentialError) {
      console.error('Failed to get Razorpay credentials:', credentialError);
      return NextResponse.json({
        success: false,
        error: 'PAYMENT_SERVICE_ERROR',
        message: 'Payment service configuration error'
      }, { status: 500 });
    }

    // Recharge: `amount` is what goes into the wallet; GST is added on top and Razorpay charges the total.
    // Shop: the order's total already has its GST (orders route).
    const tax = purpose === 'wallet_recharge' ? gstOnTop(amount, await gstRate()) : null;
    const charge = tax ? tax.total_amount : amount;
    // Convert amount to paise (Razorpay expects amount in smallest currency unit)
    const amountInPaise = Math.round(charge * 100);

    // Generate secure receipt ID
    // Razorpay rejects receipts over 40 chars (error says 56, docs say 40); user ids alone are ~27
    const secureReceipt = (typeof receipt === 'string' && receipt.length <= 40 ? receipt : '') ||
      `${String(purpose).slice(0, 3)}_${Date.now().toString(36)}_${crypto.randomUUID().slice(0, 8)}`;

    // Create Razorpay order with comprehensive data
    const orderData = {
      amount: amountInPaise,
      currency,
      receipt: secureReceipt,
      notes: {
        user_id: user.userId,
        user_email: user.email,
        user_type: user.user_type,
        purpose,
        order_type,
        created_at: new Date().toISOString(),
        ip_address: ip
      }
    };

    // Log payment attempt (excluding sensitive data)
    
    // Create the order using Razorpay API with timeout
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 30000); // 30 second timeout

    let razorpayResponse;
    try {
      razorpayResponse = await fetch('https://api.razorpay.com/v1/orders', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Basic ${Buffer.from(`${RAZORPAY_KEY_ID}:${RAZORPAY_KEY_SECRET}`).toString('base64')}`,
          'User-Agent': 'Astromate-API/1.0'
        },
        body: JSON.stringify(orderData),
        signal: controller.signal
      });
    } catch (fetchError) {
      clearTimeout(timeoutId);
      console.error('Razorpay API request failed:', fetchError);
      return NextResponse.json({
        success: false,
        error: 'PAYMENT_SERVICE_TIMEOUT',
        message: 'Payment service is currently unavailable. Please try again.'
      }, { status: 503 });
    }

    clearTimeout(timeoutId);

    if (!razorpayResponse.ok) {
      const errorData = await razorpayResponse.json().catch(() => ({}));
      console.error('❌ Razorpay order creation failed:', {
        status: razorpayResponse.status,
        statusText: razorpayResponse.statusText,
        error: errorData,
        amount: amountInPaise,
        user: user.userId,
        keyIdPrefix: RAZORPAY_KEY_ID?.substring(0, 12) || 'not-set'
      });

      // Provide more specific error messages based on Razorpay response
      let userMessage = 'Failed to create payment order. Please try again.';
      if (razorpayResponse.status === 401) {
        userMessage = 'Payment service authentication failed. Please contact support.';
        console.error('❌ Razorpay authentication failed - check Key ID and Secret');
      } else if (razorpayResponse.status === 400) {
        userMessage = 'Invalid payment request. Please try a different amount.';
      }

      return NextResponse.json({
        success: false,
        error: 'PAYMENT_ORDER_FAILED',
        message: userMessage,
        details: process.env.NODE_ENV === 'development' ? errorData : undefined
      }, { status: 500 });
    }

    const razorpayOrder = await razorpayResponse.json();

    // Use the user_id from JWT (which should be the custom user_id)
    const actualUserId = user.userId as string;

    // Store transaction in unified transactions collection
    const transactionsCollection = await DatabaseService.getCollection('transactions');
    const transactionRecord = {
      _id: new ObjectId(),
      user_id: actualUserId,
      user_type: user.user_type as string,
      transaction_type: purpose === 'wallet_recharge' ? 'credit' : 'debit',
      amount: amount,
      currency,
      status: 'pending',
      payment_method: 'razorpay',
      payment_id: null, // Will be updated after successful payment
      razorpay_order_id: razorpayOrder.id,
      reference_id: secureReceipt,
      description: (purpose as string).replace('_', ' ').replace(/\b\w/g, l => l.toUpperCase()),
      purpose,
      order_type,
      // Real dates, not strings: the wallet sorts by created_at and strings sort after every date
      created_at: new Date(),
      updated_at: new Date(),
      created_by_ip: ip,
      user_agent: request.headers.get('user-agent') || '',
      ...(tax ?? {}), // amount = wallet credit, total_amount = charged
      ...(shopOrder && {
        order_id: String(shopOrder._id), gst_rate: shopOrder.gst_rate, gst_amount: shopOrder.tax_amount,
        ...(shopOrder.gst_mode && { gst_mode: shopOrder.gst_mode, base_amount: shopOrder.base_amount, total_amount: shopOrder.total_amount }),
      }),
      metadata: {
        user_email: user.email,
        amount_paise: amountInPaise
      }
    };

    await transactionsCollection.insertOne(transactionRecord);
    if (shopOrder) {
      await (await DatabaseService.getCollection('orders')).updateOne(
        { _id: shopOrder._id }, { $set: { razorpay_order_id: razorpayOrder.id, updated_at: new Date() } });
    }


    // Return sanitized response (no sensitive data)
    return NextResponse.json({
      success: true,
      message: 'Payment order created successfully',
      data: {
        id: razorpayOrder.id,
        amount: razorpayOrder.amount,
        currency: razorpayOrder.currency,
        receipt: razorpayOrder.receipt,
        status: razorpayOrder.status,
        created_at: razorpayOrder.created_at,
        ...(tax && { gst: tax }), // what the app / website show next to the Pay button
      }
    });

  } catch (error) {
    console.error('Payment order creation error:', error);
    return NextResponse.json({
      success: false,
      error: 'INTERNAL_SERVER_ERROR',
      message: 'An internal error occurred. Please try again later.'
    }, { status: 500 });
  }
}