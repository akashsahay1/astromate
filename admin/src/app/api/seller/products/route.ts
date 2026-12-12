import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '@/lib/database';
import { generateProductId } from '@/lib/custom-id';
import { sellerAuth, fail, mediaUrls, sellerProduct, sellerProductInput } from '@/lib/seller';
import { alertTeam } from '@/lib/alerts';

// Seller app: GET own products (?approval=pending|approved|rejected, ?page, ?limit), POST a new one (starts pending review).

export async function GET(request: NextRequest) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const sp = request.nextUrl.searchParams;
  const page = Math.max(1, parseInt(sp.get('page') || '1') || 1);
  const limit = Math.min(100, Math.max(1, parseInt(sp.get('limit') || '20') || 20));
  const q: Record<string, unknown> = { seller_id: auth.seller.user_id };
  const approval = sp.get('approval');
  if (approval === 'pending' || approval === 'approved' || approval === 'rejected') q.approval_status = approval;

  const col = await DatabaseService.getCollection('products');
  const [rows, total] = await Promise.all([
    col.find(q).sort({ created_at: -1 }).skip((page - 1) * limit).limit(limit).toArray(),
    col.countDocuments(q),
  ]);
  const urls = await mediaUrls(request, rows.flatMap(p => [p.image_id, ...(Array.isArray(p.images) ? p.images : [])]));
  return NextResponse.json({
    success: true,
    data: { products: rows.map(p => sellerProduct(p, urls)), pagination: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) } },
  });
}

export async function POST(request: NextRequest) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== 'object') return fail(400, 'INVALID_INPUT', 'Invalid request body');

  const sellerId = String(auth.seller.user_id);
  const input = await sellerProductInput(body, sellerId, false);
  if ('error' in input) return fail(400, 'VALIDATION_ERROR', input.error);

  const col = await DatabaseService.getCollection('products');
  if (await col.findOne({ seller_id: sellerId, name: input.data.name })) return fail(409, 'DUPLICATE_PRODUCT', 'You already have a product with this name');

  const now = new Date();
  const doc: Record<string, unknown> = {
    ...input.data,
    product_id: generateProductId(),
    seller_id: sellerId,
    is_active: input.data.is_active ?? true,
    image_id: input.data.image_id || null,
    approval_status: 'pending',
    approval_note: '',
    approved_at: null,
    approved_by: null,
    submitted_at: now,
    created_at: now,
    updated_at: now,
  };
  const r = await col.insertOne(doc);
  alertTeam('New product to review', `A seller submitted "${doc.name}". It stays hidden from the shop until you approve it.`, { label: 'Review products', path: '/products' });
  const urls = await mediaUrls(request, [doc.image_id, ...(Array.isArray(doc.images) ? doc.images : [])]);
  return NextResponse.json({
    success: true, message: 'Product submitted for review. It appears in the shop once an admin approves it.',
    data: { product: sellerProduct({ ...doc, _id: r.insertedId }, urls) },
  }, { status: 201 });
}
