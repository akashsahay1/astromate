// Shared product rules: which fields a form may write, and which products the public shop may show.

// Fields the admin product form (and a seller, minus the merchandising flags) may write
export const PRODUCT_FIELDS = [
  'name', 'description', 'category', 'brand', 'sku', 'barcode', 'price', 'compare_price', 'original_price', 'cost_price', 'stock_quantity',
  'image_id', 'images', 'image_url', 'material', 'weight', 'dimensions', 'color', 'size', 'is_active', 'is_featured', 'is_bestseller', 'status',
  'shipping_weight', 'shipping_cost', 'free_shipping', 'shipping_class', 'tags', 'warranty', 'return_policy', 'care_instructions',
];
// Sellers can't feature themselves or set the platform-only fields
const ADMIN_ONLY = ['is_featured', 'is_bestseller', 'status', 'cost_price'];
export const SELLER_PRODUCT_FIELDS = PRODUCT_FIELDS.filter(k => !ADMIN_ONLY.includes(k));

export const pickFields = (body: Record<string, unknown>, fields = PRODUCT_FIELDS) =>
  Object.fromEntries(fields.filter(k => body[k] !== undefined).map(k => [k, body[k]]));

export type ApprovalStatus = 'pending' | 'approved' | 'rejected';

/** Public shop: active and approved. Products created before seller approval existed have no approval_status = approved. */
export const PUBLIC_PRODUCT_FILTER = {
  is_active: { $ne: false },
  approval_status: { $nin: ['pending', 'rejected'] },
};

/** Editing these on an approved seller product sends it back for review. */
export const REVIEW_FIELDS = ['name', 'price', 'image_id', 'images', 'image_url'];

/** Seller fulfilment steps for their order items, in order. */
export const FULFILMENT_STATUSES = ['pending', 'packed', 'shipped', 'delivered'] as const;
export type FulfilmentStatus = typeof FULFILMENT_STATUSES[number];
