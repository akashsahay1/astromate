import { NextRequest, NextResponse } from 'next/server';
import type { Document, WithId } from 'mongodb';
import DatabaseService from '@/lib/database';
import { SecurityMiddleware, InputSanitizer } from '@/lib/security';
import { SELLER_PRODUCT_FIELDS, pickFields } from '@/lib/products';

// Seller (user_type 'merch') app API helpers: auth gate + response shapes shared by /api/seller/*.

export const fail = (status: number, error: string, message: string) => NextResponse.json({ success: false, error, message }, { status });

/** The calling seller, or the error response to return. Only approved, active merch accounts get through. */
export async function sellerAuth(request: NextRequest): Promise<{ seller: WithId<Document> } | { res: NextResponse }> {
  let user: Record<string, unknown>;
  try {
    ({ user } = await SecurityMiddleware.authenticateAndVerifyUser(request));
  } catch {
    return { res: fail(401, 'UNAUTHORIZED', 'Valid authentication token is required') };
  }
  if (user.user_type !== 'merch') return { res: fail(403, 'NOT_A_SELLER', 'Only seller accounts can use the seller API') };
  if (user.verification_status !== 'verified' || user.account_status !== 'active') {
    return {
      res: fail(403, 'SELLER_NOT_APPROVED', user.verification_status === 'rejected'
        ? `Your seller application was not approved${user.verification_status_message ? `: ${user.verification_status_message}` : ''}. Update your details to be reviewed again.`
        : user.account_status !== 'active' && user.verification_status === 'verified'
          ? 'Your seller account is not active. Please contact support.'
          : 'Your seller account is waiting for admin approval.'),
    };
  }
  return { seller: user as WithId<Document> };
}

export const baseUrl = (request: NextRequest) => {
  const host = request.headers.get('host') || 'api.astromate.online';
  const proto = request.headers.get('x-forwarded-proto') || (host.includes('localhost') ? 'http' : 'https');
  return `${proto}://${host}`;
};

/** media_id → absolute URL map for the given ids (one query). */
export async function mediaUrls(request: NextRequest, ids: unknown[]): Promise<Map<string, string>> {
  const list = [...new Set(ids.filter(Boolean).map(String))];
  if (!list.length) return new Map();
  const files = await (await DatabaseService.getCollection('media')).find({ media_id: { $in: list } }, { projection: { media_id: 1, file_path: 1 } }).toArray();
  const base = baseUrl(request);
  return new Map(files.filter(f => f.file_path).map(f => [String(f.media_id), String(f.file_path).startsWith('http') ? String(f.file_path) : `${base}${f.file_path}`]));
}

/** Seller-facing product shape (internal review fields kept, images resolved). */
export function sellerProduct(p: Document, urls: Map<string, string>) {
  const { _id, ...rest } = p;
  const images = Array.isArray(p.images) ? p.images.map(String) : [];
  return {
    ...rest,
    _id: String(_id),
    approval_status: p.approval_status || 'approved',
    approval_note: p.approval_note || '',
    featured_image: (p.image_id && urls.get(String(p.image_id))) || p.image_url || null,
    gallery_images: images.map(i => urls.get(i) ?? null), // aligned with `images`: null where a file is missing
  };
}

const ORDER_VISIBLE = ['paid', 'completed', 'refunded']; // unpaid / failed checkouts never reach sellers
export const sellerOrderQuery = (sellerId: string) => ({ 'items.seller_id': sellerId, payment_status: { $in: ORDER_VISIBLE } });

/** One order as the seller sees it: only their items, the ship-to address and who to contact. */
export function sellerOrder(o: Document, sellerId: string, customer?: Document) {
  const items = (o.items || []).filter((i: Document) => i.seller_id === sellerId).map((i: Document) => ({
    product_id: i.product_id, product_name: i.product_name || '', quantity: i.quantity,
    price: Number(i.price_at_time ?? i.price ?? 0), total_price: Number(i.total_price ?? 0),
    fulfilment_status: i.fulfilment_status || 'pending', tracking_number: i.tracking_number || null, courier: i.courier || null,
    packed_at: i.packed_at || null, shipped_at: i.shipped_at || null, delivered_at: i.delivered_at || null,
  }));
  const a = o.shipping_address || {};
  return {
    _id: String(o._id), order_number: o.order_number, status: o.status, payment_status: o.payment_status, created_at: o.created_at,
    can_fulfil: !['cancelled', 'refunded'].includes(o.status) && o.payment_status !== 'refunded',
    customer: { name: a.full_name || customer?.full_name || '', phone: a.phone_number || customer?.phone_number || '' },
    shipping_address: a,
    items,
    seller_total: items.reduce((s: number, i: { total_price: number }) => s + i.total_price, 0),
  };
}

/**
 * Clean + validate a seller's product body (whitelisted fields only). `partial` for PUT: only sent fields are checked.
 * Images must be media the seller uploaded via /api/seller/upload (or a plain http(s) image_url).
 */
export async function sellerProductInput(body: Record<string, unknown>, sellerId: string, partial: boolean):
  Promise<{ data: Record<string, unknown> } | { error: string }> {
  const d = pickFields(InputSanitizer.sanitizeMongoQuery(body), SELLER_PRODUCT_FIELDS);
  const has = (k: string) => !partial || d[k] !== undefined;

  if (has('name') && (typeof d.name !== 'string' || d.name.trim().length < 2 || d.name.trim().length > 200)) return { error: 'name must be 2–200 characters' };
  if (has('price') && !(Number(d.price) > 0)) return { error: 'price must be greater than 0' };
  if (has('category') && (typeof d.category !== 'string' || !d.category.trim())) return { error: 'category is required' };
  if (has('stock_quantity') && !(Number.isInteger(Number(d.stock_quantity)) && Number(d.stock_quantity) >= 0)) return { error: 'stock_quantity must be a whole number, 0 or more' };
  if (d.description !== undefined && (typeof d.description !== 'string' || d.description.length > 5000)) return { error: 'description must be text up to 5000 characters' };
  if (d.is_active !== undefined && typeof d.is_active !== 'boolean') return { error: 'is_active must be true or false' };
  if (d.image_url !== undefined && d.image_url !== null && d.image_url !== '' && !/^https?:\/\/\S+$/i.test(String(d.image_url))) return { error: 'image_url must be an http(s) URL' };
  if (d.images !== undefined && (!Array.isArray(d.images) || d.images.length > 10)) return { error: 'images must be a list of up to 10 media ids' };

  for (const k of ['name', 'category']) if (typeof d[k] === 'string') d[k] = (d[k] as string).trim();
  for (const k of ['price', 'compare_price', 'original_price', 'stock_quantity', 'weight', 'shipping_weight', 'shipping_cost']) {
    if (d[k] !== undefined && d[k] !== null && d[k] !== '') d[k] = Number(d[k]);
  }

  // every referenced media id must be one this seller uploaded
  const ids = [d.image_id, ...(Array.isArray(d.images) ? d.images : [])].filter(Boolean).map(String);
  if (ids.length) {
    const owned = await (await DatabaseService.getCollection('media')).countDocuments({ media_id: { $in: [...new Set(ids)] }, uploaded_by: sellerId });
    if (owned !== new Set(ids).size) return { error: 'image_id / images must be media you uploaded via /api/seller/upload' };
  }
  return { data: d };
}
