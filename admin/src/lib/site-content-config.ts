// Website/app content sections edited in the admin (collections site_<table>, read publicly via /api/site/<table>).
// Client-safe (no DB imports): the admin page renders forms from it and the admin API whitelists fields with it.

export type FieldType = 'text' | 'textarea' | 'number' | 'image' | 'color' | 'status' | 'active' | 'points';
export type ContentField = { key: string; label: string; type: FieldType; required?: boolean; hint?: string; full?: boolean };
export type ContentSection = {
  slug: string; table: string; title: string; singular: string; icon: string; subtitle: string;
  titleKey: string; subKey?: string; imageKey?: string; priceKey?: string; sortKey?: string;
  statusKey: 'status' | 'is_active'; statusValues?: [string, string]; // [on, off] for status strings
  readonly?: string[]; fields: ContentField[];
};

const bi = (key: string, label: string, type: FieldType = 'text', required = false, full = type === 'textarea'): ContentField[] => [
  { key, label: `${label} (हिन्दी)`, type, required, full },
  { key: `${key}_en`, label: `${label} (English)`, type, required, full },
];

export const CONTENT_SECTIONS: ContentSection[] = [
  {
    slug: 'blog', table: 'blog_posts', title: 'Blog', singular: 'Post', icon: '📝', subtitle: 'Articles shown on the website blog',
    titleKey: 'title_en', subKey: 'tag_en', imageKey: 'image_url', statusKey: 'status', statusValues: ['published', 'draft'], readonly: ['views'],
    fields: [...bi('title', 'Title', 'text', true), ...bi('summary', 'Summary', 'textarea'), ...bi('body', 'Article body', 'textarea', true),
      ...bi('author', 'Author'), ...bi('tag', 'Tag'), { key: 'tag_color', label: 'Tag colour', type: 'color' },
      { key: 'read_time', label: 'Read time (minutes)', type: 'text' }, { key: 'image_url', label: 'Cover image', type: 'image', full: true },
      { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'puja-services', table: 'pooja_services', title: 'Puja Services', singular: 'Puja', icon: '🕉️', subtitle: 'Pujas customers can book; performed by pandits',
    titleKey: 'name_en', subKey: 'category_en', imageKey: 'image_url', priceKey: 'price', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('name', 'Name', 'text', true), ...bi('category', 'Category'), { key: 'category_color', label: 'Category colour', type: 'color' },
      ...bi('duration', 'Duration'), { key: 'price', label: 'Price (₹)', type: 'number', required: true },
      { key: 'original_price', label: 'Original price (₹, for strike-through)', type: 'number' }, { key: 'platform_fee', label: 'Platform fee (₹)', type: 'number' },
      { key: 'slug', label: 'URL slug', type: 'text', hint: 'Lowercase, used in the website address' },
      ...bi('description', 'Description', 'textarea'), { key: 'image_url', label: 'Image', type: 'image', full: true }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'ved-mantra', table: 'mantra_services', title: 'Ved Mantra', singular: 'Mantra jaap', icon: '🙏', subtitle: 'Mantra jaap services customers can book',
    titleKey: 'name_en', subKey: 'deity_en', imageKey: 'image_url', priceKey: 'price', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('name', 'Name', 'text', true), ...bi('subtitle', 'Subtitle'), ...bi('deity', 'Deity'), { key: 'deity_color', label: 'Deity colour', type: 'color' },
      { key: 'chants', label: 'Number of chants', type: 'text', hint: 'e.g. 11,000' }, { key: 'price', label: 'Price (₹)', type: 'number', required: true },
      { key: 'original_price', label: 'Original price (₹)', type: 'number' }, { key: 'platform_fee', label: 'Platform fee (₹)', type: 'number' },
      { key: 'slug', label: 'URL slug', type: 'text' }, ...bi('description', 'Description', 'textarea'),
      { key: 'image_url', label: 'Image', type: 'image', full: true }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'mool-yojana', table: 'mool_yojana', title: 'Subscription · Mool Yojana', singular: 'Plan', icon: '💡', subtitle: 'Consultation plans (मूल्य योजना) with fixed price and duration',
    titleKey: 'name_en', subKey: 'category_en', imageKey: 'image_url', priceKey: 'price', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('name', 'Plan name', 'text', true), ...bi('category', 'Category'), { key: 'category_color', label: 'Category colour', type: 'color' },
      ...bi('duration', 'Duration', 'text'), { key: 'price', label: 'Price (₹)', type: 'number', required: true },
      { key: 'original_price', label: 'Original price (₹)', type: 'number' }, { key: 'platform_fee', label: 'Platform fee (₹)', type: 'number', hint: 'Amount in rupees kept by Astromate; the astrologer gets the rest' },
      ...bi('description', 'Description', 'textarea'), { key: 'image_url', label: 'Image', type: 'image', full: true }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'home-steps', table: 'homepage_steps', title: 'Home Steps', singular: 'Step', icon: '🪜', subtitle: '"How it works" steps on the website homepage',
    titleKey: 'title_en', sortKey: 'sort_order', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('title', 'Title', 'text', true), ...bi('description', 'Description', 'textarea'), { key: 'sort_order', label: 'Order', type: 'number' }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'about-us', table: 'about_sections', title: 'About Us', singular: 'Section', icon: 'ℹ️', subtitle: 'Sections of the website About Us page, shown in order',
    titleKey: 'title_en', sortKey: 'sort_order', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('title', 'Heading', 'text', true), ...bi('body', 'Text', 'textarea', true), { key: 'sort_order', label: 'Order', type: 'number' }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'testimonials', table: 'testimonials', title: 'Testimonials', singular: 'Testimonial', icon: '💬', subtitle: 'Customer stories on the website homepage',
    titleKey: 'name_en', subKey: 'location_en', sortKey: 'sort_order', statusKey: 'status', statusValues: ['active', 'inactive'],
    fields: [...bi('name', 'Name', 'text', true), ...bi('location', 'Location'), ...bi('text', 'Testimonial', 'textarea', true), { key: 'sort_order', label: 'Order', type: 'number' }, { key: 'status', label: 'Status', type: 'status' }],
  },
  {
    slug: 'mano-ya-na-mano', table: 'mano_beliefs', title: 'Mano Ya Na Mano', singular: 'Card', icon: '🪔', subtitle: '"Believe it or not" remedy cards on the homepage',
    titleKey: 'title_en', sortKey: 'sort_order', statusKey: 'is_active',
    fields: [...bi('title', 'Title', 'text', true), { key: 'points', label: 'Points (हिन्दी)', type: 'points', full: true }, { key: 'points_en', label: 'Points (English)', type: 'points', full: true },
      { key: 'sort_order', label: 'Order', type: 'number' }, { key: 'is_active', label: 'Shown on website', type: 'active' }],
  },
];

export const sectionBySlug = (slug: string) => CONTENT_SECTIONS.find(s => s.slug === slug);
export const sectionByTable = (table: string) => CONTENT_SECTIONS.find(s => s.table === table);
