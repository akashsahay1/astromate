import { NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '../../../../../lib/database';
import { emailService } from '../../../../../lib/email-service';
import '../../../../../lib/security';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest, getRequestBody } from '@/lib/api-security';
import { orderStatusAlert } from '@/lib/orders';
import { syncSellerEarnings } from '@/lib/earnings';

// POST - Bulk update order status (admin only)
async function handlePOST(request: AuthenticatedNextRequest) {
  try {
    const body = await getRequestBody<{ order_ids: string[]; status: string }>(request);
    if (!body) {
      return NextResponse.json({
        success: false,
        error: 'Invalid request body'
      }, { status: 400 });
    }
    const { order_ids, status } = body;

    if (!order_ids || !Array.isArray(order_ids) || order_ids.length === 0) {
      return NextResponse.json({
        success: false,
        error: 'Invalid order IDs',
        message: 'Array of order IDs is required'
      }, { status: 400 });
    }

    if (!status) {
      return NextResponse.json({
        success: false,
        error: 'Missing status',
        message: 'Status is required'
      }, { status: 400 });
    }

    const ordersCollection = await DatabaseService.getCollection('orders');

    // Convert string IDs to ObjectIds
    const objectIds = order_ids.map(id => new ObjectId(id));

    // Build update data
    const updateData: Record<string, unknown> = {
      status: status,
      updated_at: new Date()
    };

    // Set timestamps based on status
    if (status === 'shipped') {
      updateData.shipped_at = new Date();
    }
    if (status === 'delivered') {
      updateData.delivered_at = new Date();
    }

    // Get orders before updating to send notifications
    const ordersToUpdate = await ordersCollection.find({ 
      _id: { $in: objectIds } 
    }).toArray();

    // Update the orders
    const result = await ordersCollection.updateMany(
      { _id: { $in: objectIds } },
      { $set: updateData }
    );

    for (const id of objectIds) await syncSellerEarnings(id);

    // Send email notifications for status changes
    if (result.modifiedCount > 0) {
      const usersCollection = await DatabaseService.getCollection('users');
      
      // Send individual customer notifications
      const emailPromises = ordersToUpdate.map(async (order) => {
        if (order.status !== status) orderStatusAlert(order, status);
        try {
          // Get user information
          // orders store the custom user_id ("user_..."), not the Mongo _id
          const user = await usersCollection.findOne({ user_id: order.user_id });
          const email = (user?.email_address || user?.email) as string | undefined;

          if (user && email) {
            return await emailService.sendOrderStatusNotification({
              customerName: user.name || user.full_name || 'Valued Customer',
              customerEmail: email,
              orderNumber: order.order_number,
              oldStatus: order.status,
              newStatus: status,
              orderDate: new Date(order.created_at).toLocaleDateString('en-IN'),
              totalAmount: order.total_amount,
              trackingNumber: order.tracking_number,
              items: order.items || []
            });
          }
        } catch (error) {
          console.error(`Failed to send notification for order ${order.order_number}:`, error);
        }
        return false;
      });

      // Wait for all notifications to be sent
      await Promise.all(emailPromises);

      // Send bulk update notification to admin
      try {
        await emailService.sendBulkOrderUpdateNotification(result.modifiedCount, status);
      } catch (error) {
        console.error('Failed to send bulk update notification to admin:', error);
      }
    }
    
    return NextResponse.json({
      success: true,
      message: `Successfully updated ${result.modifiedCount} orders to ${status}`,
      updated_count: result.modifiedCount
    });

  } catch(error) {
    console.error('Bulk update orders error:', error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while updating orders'
    }, { status: 500 });
  }
}

// Export secured handlers with admin-only access
export const POST = withSecurity(handlePOST, SecurityPresets.admin);