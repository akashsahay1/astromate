import { useQuery } from "@tanstack/react-query";
import { useLang } from "@/hooks/useLang";

// Website content from the Astromate API (MongoDB). File name kept so existing imports work.
export const API = import.meta.env.VITE_API_URL || "https://api.astromate.online/api";

// Row shapes of the public /site/<table> collections (fields as edited in the admin's site-content-config).
// Bilingual fields hold Hindi in `x` and English in `x_en`; read them through usePick().
export type BlogPost = {
  id: string; title: string; title_en?: string; summary?: string; summary_en?: string; body?: string; body_en?: string;
  author?: string; author_en?: string; tag?: string; tag_en?: string; tag_color?: string; read_time?: string | number;
  image_url?: string; status?: string;
};
export type ServiceRow = {
  id: string; slug?: string; name: string; name_en?: string; description?: string; description_en?: string;
  price: number; original_price?: number; platform_fee?: number;
  image_url?: string; status?: string;
};
export type PoojaService = ServiceRow & { category?: string; category_en?: string; duration?: string; duration_en?: string };
export type MantraService = ServiceRow & { subtitle?: string; subtitle_en?: string; deity?: string; deity_en?: string; chants?: string };
export type PlanService = ServiceRow & { category?: string; category_en?: string; duration?: string; duration_en?: string };
export type HomepageStep = { id?: string; title: string; title_en?: string; description?: string; description_en?: string; sort_order?: number };
export type AboutSection = { id?: string; title: string; title_en?: string; body: string; body_en?: string; sort_order?: number };
export type Testimonial = { id?: string; name: string; name_en?: string; location?: string; location_en?: string; text: string; text_en?: string; sort_order?: number };
export type BeliefPoint = { heading: string; text: string };
export type ManoBelief = { id?: string; title: string; title_en?: string; points?: BeliefPoint[]; points_en?: BeliefPoint[]; sort_order?: number };
export type Horoscope = {
  id: string; name: string; name_en: string; symbol?: string; date_range?: string; summary?: string; about?: string;
  tags?: string[]; positive?: string[]; negative?: string[];
  love?: string; compatible?: string; career?: string; career_paths?: string; health?: string;
};
export type Nakshatra = {
  id: string; sort_order: number; name: string; name_en?: string; hindi?: string; emoji?: string; span?: string; lord?: string;
  nature?: string; element?: string; symbol?: string; quality?: string; direction?: string; deity?: string; gana?: string; yoni?: string;
  summary?: string; traits?: string[]; strengths?: string[]; growth?: string[];
  career?: string; relationships?: string; finance?: string; health?: string;
  lucky_num?: string | number; lucky_color?: string; lucky_gem?: string; spiritual?: string;
};
export type ArticleCard = { title: string; desc: string };
export type AstrologyArticle = {
  id: string; title: string; title_en?: string; short?: string; hero_sub?: string; intro?: string;
  section_a?: string; section_b?: string; section_c?: string; grid_cards?: ArticleCard[]; spreads?: ArticleCard[]; reveals?: string[];
  cta_title?: string; cta_sub?: string;
};
export type SiteContentRow = { key: string; value: string; value_en?: string };

export async function fetchSite<T>(table: string, id?: string): Promise<T> {
  const r = await fetch(`${API}/site/${table}${id ? `?id=${encodeURIComponent(id)}` : ""}`);
  if (!r.ok) throw new Error(`${table} ${r.status}`);
  return (await r.json()).data;
}

const useSite = <T>(table: string) => {
  const q = useQuery({ queryKey: ["site", table], queryFn: () => fetchSite<T[]>(table), staleTime: 5 * 60_000 });
  return { data: q.data ?? [], loading: q.isLoading, refetch: q.refetch };
};

export const usePoojaServices = () => useSite<PoojaService>("pooja_services");
export const useMantraServices = () => useSite<MantraService>("mantra_services");
export const usePlans = () => useSite<PlanService>("mool_yojana");
export const useBlogPosts = () => useSite<BlogPost>("blog_posts");
export const useHomepageSteps = () => useSite<HomepageStep>("homepage_steps");
export const useTestimonials = () => useSite<Testimonial>("testimonials");
export const useAboutSections = () => useSite<AboutSection>("about_sections");
export const useHoroscopes = () => useSite<Horoscope>("horoscopes");
export const useNakshatras = () => useSite<Nakshatra>("nakshatras");
export const useAstrologyArticles = () => useSite<AstrologyArticle>("astrology_articles");
export const useManoBeliefs = () => useSite<ManoBelief>("mano_beliefs");

// Editable section titles (site_content key/value rows)
export function useSiteContent() {
  const { data, loading, refetch } = useSite<SiteContentRow>("site_content");
  const { lang } = useLang();
  const content: Record<string, string> = {};
  data.forEach((r) => { content[r.key] = (lang === "en" && r.value_en) || r.value; });
  return { content, loading, refetch };
}
