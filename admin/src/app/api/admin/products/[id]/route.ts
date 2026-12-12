import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest, getRequestBody } from '@/lib/api-security';
import DatabaseService from '@/lib/database';
import { pickFields } from '@/lib/products';
import { emailService } from '@/lib/email-service';
import { alertUser } from '@/lib/alerts';
import { NotificationType } from '@/lib/notifications';

// Helper function to convert relative image URLs to full URLs
function getFullImageUrl(imageUrl: string | null | undefined, request: NextRequest): string | null {
  if (!imageUrl || imageUrl.trim() === '') {
    return null;
  }
  
  // If it's already a full URL (starts with http/https), return as is
  if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
    return imageUrl;
  }
  
  // Dynamically get the base URL from the request
  const url = new URL(request.url);
  let host = url.host;
  
  // Replace 0.0.0.0 with localhost for better compatibility
  if (host.startsWith('0.0.0.0:')) {
    host = host.replace('0.0.0.0:', 'localhost:');
  }
  
  // Use the same protocol as the request (http in dev, https in prod)
  const protocol = url.protocol;
  const baseUrl = `${protocol}//${host}`;
  
  // If it's a relative path, construct full URL
  if (imageUrl.startsWith('/')) {
    return `${baseUrl}${imageUrl}`;
  }
  
  // If it doesn't start with /, add / prefix and then construct full URL  
  return `${baseUrl}/${imageUrl}`;
}


// GET - Fetch single product
async function handleGET(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const { params } = context;
  try {
    const { id } = await params;

    if (!ObjectId.isValid(id)) {
      return NextResponse.json({
        success: false,
        error: 'Invalid product ID'
      }, { status: 400 });
    }

    const productsCollection = await DatabaseService.getCollection('products');

    const product = await productsCollection.findOne({ _id: new ObjectId(id) });

    if (!product) {
      return NextResponse.json({
        success: false,
        error: 'Product not found'
      }, { status: 404 });
    }

    // Resolve media ids (image_id + images[]) to URLs for the form previews
    const ids: string[] = [product.image_id, ...(Array.isArray(product.images) ? product.images : [])].filter(Boolean).map(String);
    const files = ids.length ? await (await DatabaseService.getCollection('media')).find({
      $or: [{ media_id: { $in: ids } }, { _id: { $in: ids.filter(i => ObjectId.isValid(i) && i.length === 24).map(i => new ObjectId(i)) } }]
    }).toArray() : [];
    const urlOf = (mid: unknown) => {
      const f = files.find(m => m.media_id === String(mid) || String(m._id) === String(mid));
      return f?.file_path ? getFullImageUrl(f.file_path, request) : null;
    };
    const seller = product.seller_id ? await (await DatabaseService.getCollection('users')).findOne(
      { user_id: product.seller_id }, { projection: { user_id: 1, display_id: 1, business_name: 1, full_name: 1, email_address: 1, phone_number: 1 } }) : null;
    const productWithFullUrl = {
      ...product,
      approval_status: product.approval_status || 'approved',
      seller: product.seller_id ? {
        user_id: product.seller_id, display_id: seller?.display_id || '', business_name: seller?.business_name || seller?.full_name || '',
        email_address: seller?.email_address || '', phone_number: seller?.phone_number || '',
      } : null,
      image_url: getFullImageUrl(product.image_url, request),
      featured_image: product.image_id ? urlOf(product.image_id) : getFullImageUrl(product.image_url, request),
      gallery: (Array.isArray(product.images) ? product.images : []).map((mid: unknown) => ({ id: String(mid), url: urlOf(mid) })),
    };

    return NextResponse.json({
      success: true,
      product: productWithFullUrl
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while fetching the product'
    }, { status: 500 });
  }
}

// PUT - Update product
async function handlePUT(
  request: AuthenticatedNextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const { params } = context;
  try {
    const { id } = await params;
    const body = await getRequestBody<Record<string, unknown>>(request);
    if (!body) {
      return NextResponse.json({
        success: false,
        error: 'Invalid request body'
      }, { status: 400 });
    }

    if (!ObjectId.isValid(id)) {
      return NextResponse.json({
        success: false,
        error: 'Invalid product ID'
      }, { status: 400 });
    }

    // Partial update: only whitelisted fields that were sent (the list's Hide/Show sends just is_active)
    const updates = pickFields(body);
    const { name } = updates as { name?: string };
    if (('name' in updates && !updates.name) || ('price' in updates && !updates.price) || ('category' in updates && !updates.category) || updates.stock_quantity === null) {
      return NextResponse.json({
        success: false,
        error: 'Missing required fields',
        message: 'Name, price, category, and stock quantity are required'
      }, { status: 400 });
    }

    const productsCollection = await DatabaseService.getCollection('products');

    // Check if product exists
    const existingProduct = await productsCollection.findOne({ _id: new ObjectId(id) });
    if (!existingProduct) {
      return NextResponse.json({
        success: false,
        error: 'Product not found'
      }, { status: 404 });
    }

    // Check if another product with same name exists (excluding current product)
    const duplicateProduct = name ? await productsCollection.findOne({
      name,
      _id: { $ne: new ObjectId(id) }
    }) : null;

    if (duplicateProduct) {
      return NextResponse.json({
        success: false,
        error: 'Product name already exists',
        message: 'Another product with this name already exists'
      }, { status: 409 });
    }

    const updateData = { ...updates, updated_at: new Date() };

    const result = await productsCollection.updateOne(
      { _id: new ObjectId(id) },
      { $set: updateData }
    );

    if (result.modifiedCount === 0) {
      return NextResponse.json({
        success: false,
        error: 'No changes made',
        message: 'Product was not updated'
      }, { status: 400 });
    }

    return NextResponse.json({
      success: true,
      message: 'Product updated successfully'
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while updating the product'
    }, { status: 500 });
  }
}

// DELETE - Delete product
async function handleDELETE(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const { params } = context;
  try {
    const { id } = await params;

    if (!ObjectId.isValid(id)) {
      return NextResponse.json({
        success: false,
        error: 'Invalid product ID'
      }, { status: 400 });
    }

    const productsCollection = await DatabaseService.getCollection('products');

    // Check if product exists
    const existingProduct = await productsCollection.findOne({ _id: new ObjectId(id) });
    if (!existingProduct) {
      return NextResponse.json({
        success: false,
        error: 'Product not found'
      }, { status: 404 });
    }

    // TODO: Check if product is in any orders before deleting
    // For now, we'll allow deletion

    const result = await productsCollection.deleteOne({ _id: new ObjectId(id) });

    if (result.deletedCount === 0) {
      return NextResponse.json({
        success: false,
        error: 'Failed to delete',
        message: 'Product could not be deleted'
      }, { status: 400 });
    }

    return NextResponse.json({
      success: true,
      message: 'Product deleted successfully'
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while deleting the product'
    }, { status: 500 });
  }
}

// PATCH - Approve or reject a seller product: { action: 'approve' } | { action: 'reject', reason }
async function handlePATCH(
  request: AuthenticatedNextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  if (!ObjectId.isValid(id)) return NextResponse.json({ success: false, error: 'Invalid product ID' }, { status: 400 });
  const body = await getRequestBody<{ action?: string; reason?: string }>(request);
  const action = body?.action;
  const reason = String(body?.reason || '').trim();
  if (action !== 'approve' && action !== 'reject') {
    return NextResponse.json({ success: false, error: 'Invalid action', message: 'action must be approve or reject' }, { status: 400 });
  }
  if (action === 'reject' && !reason) {
    return NextResponse.json({ success: false, error: 'Reason required', message: 'A reason is required to reject a product' }, { status: 400 });
  }

  const products = await DatabaseService.getCollection('products');
  const product = await products.findOne({ _id: new ObjectId(id) });
  if (!product) return NextResponse.json({ success: false, error: 'Product not found' }, { status: 404 });

  const status = action === 'approve' ? 'approved' : 'rejected';
  const by = request.user?.name || request.user?.email || 'admin';
  await products.updateOne({ _id: product._id }, { $set: {
    approval_status: status, approval_note: action === 'reject' ? reason : '',
    approved_at: action === 'approve' ? new Date() : null, approved_by: action === 'approve' ? by : null,
    reviewed_at: new Date(), reviewed_by: by, updated_at: new Date(),
  } });

  // Tell the seller (platform products have none)
  if (product.seller_id) {
    alertUser(String(product.seller_id), status === 'approved' ? 'Product approved' : 'Product not approved',
      status === 'approved' ? `${product.name} is now live in the Astromate shop.` : `${product.name} needs changes.${reason ? ` Reason: ${reason}.` : ''} Edit it in the app to resubmit.`,
      { product_id: String(product.product_id || product._id), status }, NotificationType.PRODUCT_REVIEWED);
    const seller = await (await DatabaseService.getCollection('users')).findOne({ user_id: product.seller_id }, { projection: { full_name: 1, business_name: 1, email_address: 1 } });
    if (seller?.email_address) {
      emailService.sendProductReviewNotification({ name: seller.business_name || seller.full_name, email: seller.email_address }, { name: product.name }, status, reason)
        .catch(e => console.error('product review email failed:', e));
    }
  }

  return NextResponse.json({ success: true, message: `Product ${status}`, approval_status: status });
}

// Export secured handlers with admin-only access
// Wrapper to handle Next.js context parameter
export async function GET(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const securedHandler = withSecurity(
    async (req: NextRequest) => handleGET(req, context),
    SecurityPresets.admin
  );
  return securedHandler(request);
}

export async function PUT(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const securedHandler = withSecurity(
    async (req: NextRequest) => handlePUT(req, context),
    SecurityPresets.admin
  );
  return securedHandler(request);
}

export async function DELETE(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const securedHandler = withSecurity(
    async (req: NextRequest) => handleDELETE(req, context),
    SecurityPresets.admin
  );
  return securedHandler(request);
}

export async function PATCH(
  request: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const securedHandler = withSecurity(
    async (req: NextRequest) => handlePATCH(req as AuthenticatedNextRequest, context),
    SecurityPresets.admin
  );
  return securedHandler(request);
}
