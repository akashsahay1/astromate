import { NextRequest, NextResponse } from 'next/server';
import { ObjectId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { REVIEW_FIELDS } from '@/lib/products';
import { sellerAuth, fail, mediaUrls, sellerProduct, sellerProductInput } from '@/lib/seller';
import { alertTeam } from '@/lib/alerts';

// Seller app: GET / PUT (partial) / DELETE (hides it) one of the seller's own products. :id is product_id or _id.
type Ctx = { params: Promise<{ id: string }> };

const ownQuery = (id: string, sellerId: string) => ({
  seller_id: sellerId,
  ...(ObjectId.isValid(id) && id.length === 24 ? { $or: [{ _id: new ObjectId(id) }, { product_id: id }] } : { product_id: id }),
});

async function respond(request: NextRequest, p: Record<string, unknown>, message?: string) {
  const urls = await mediaUrls(request, [p.image_id, ...(Array.isArray(p.images) ? p.images : [])]);
  return NextResponse.json({ success: true, ...(message && { message }), data: { product: sellerProduct(p, urls) } });
}

export async function GET(request: NextRequest, { params }: Ctx) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const { id } = await params;
  const p = await (await DatabaseService.getCollection('products')).findOne(ownQuery(id, String(auth.seller.user_id)));
  if (!p) return fail(404, 'PRODUCT_NOT_FOUND', 'Product not found');
  return respond(request, p);
}

export async function PUT(request: NextRequest, { params }: Ctx) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const { id } = await params;
  const sellerId = String(auth.seller.user_id);
  const col = await DatabaseService.getCollection('products');
  const p = await col.findOne(ownQuery(id, sellerId));
  if (!p) return fail(404, 'PRODUCT_NOT_FOUND', 'Product not found');

  const body = await request.json().catch(() => null);
  if (!body || typeof body !== 'object') return fail(400, 'INVALID_INPUT', 'Invalid request body');
  const input = await sellerProductInput(body, sellerId, true);
  if ('error' in input) return fail(400, 'VALIDATION_ERROR', input.error);
  const updates = input.data;
  if (!Object.keys(updates).length) return fail(400, 'NO_CHANGES', 'Send at least one product field to update');
  if (typeof updates.name === 'string' && updates.name !== p.name && await col.findOne({ seller_id: sellerId, name: updates.name, _id: { $ne: p._id } })) {
    return fail(409, 'DUPLICATE_PRODUCT', 'You already have a product with this name');
  }

  // Approved: back to review only when name/price/images change. Rejected: any edit resubmits it.
  const status = p.approval_status || 'approved';
  const reviewChange = REVIEW_FIELDS.some(k => k in updates && JSON.stringify(updates[k] ?? null) !== JSON.stringify(p[k] ?? null));
  const resubmit = status === 'rejected' || (status === 'approved' && reviewChange);
  const now = new Date();
  const set = { ...updates, updated_at: now, ...(resubmit && { approval_status: 'pending', approval_note: '', approved_at: null, approved_by: null, submitted_at: now }) };
  await col.updateOne({ _id: p._id }, { $set: set });
  if (resubmit) alertTeam('Product sent for review again', `A seller changed "${updates.name ?? p.name}". It is hidden from the shop until you approve it.`, { label: 'Review products', path: '/products' });
  return respond(request, { ...p, ...set }, resubmit ? 'Product updated and sent for review. It is hidden from the shop until approved.' : 'Product updated');
}

export async function DELETE(request: NextRequest, { params }: Ctx) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const { id } = await params;
  // ponytail: soft delete only — past orders keep pointing at the product
  const r = await (await DatabaseService.getCollection('products')).updateOne(ownQuery(id, String(auth.seller.user_id)), { $set: { is_active: false, updated_at: new Date() } });
  if (!r.matchedCount) return fail(404, 'PRODUCT_NOT_FOUND', 'Product not found');
  return NextResponse.json({ success: true, message: 'Product removed from the shop' });
}
