import { Link, Navigate, useNavigate, useParams, useSearchParams } from "react-router-dom";
import { ChevronRight, Search, ShoppingCart, Star, X } from "lucide-react";
import Navbar from "@/components/Navbar";
import Footer from "@/components/Footer";
import PageBanner from "@/components/PageBanner";
import CategoryHeading from "@/components/CategoryHeading";
import { FilterLink } from "@/components/SlideRow";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { useT } from "@/hooks/useLang";
import { usePageMeta } from "@/hooks/usePageMeta";
import { useToast } from "@/hooks/use-toast";
import { cart, categoryPath, useCategoryText, useProductText, useShopCategories, useShopProducts, type Product } from "@/lib/cart";
import { cn } from "@/lib/utils";
import NotFound from "@/pages/NotFound";
import banner from "@/assets/banners/shop-banner.jpg";

// key → [from, up to (not including)]
const PRICES: Record<string, [number, number]> = { "0-500": [0, 500], "500-1000": [500, 1000], "1000-2000": [1000, 2000], "2000+": [2000, Infinity] };
const off = (p: Product) => { const mrp = Number(p.original_price) || 0; return mrp > p.price ? Math.round(((mrp - p.price) / mrp) * 100) : 0; };
const SORTS: Record<string, (a: Product, b: Product) => number> = {
  low: (a, b) => a.price - b.price,
  high: (a, b) => b.price - a.price,
  discount: (a, b) => off(b) - off(a),
  rating: (a, b) => Number(b.rating || 0) - Number(a.rating || 0),
};
const rupees = (n: number) => `₹${n.toLocaleString("en-IN")}`;

const ProductCard = ({ product }: { product: Product }) => {
  const t = useT();
  const text = useProductText();
  const navigate = useNavigate();
  const { toast } = useToast();
  const name = text(product, "name");
  const soldOut = product.stock_quantity <= 0;
  const add = () => {
    cart.add(product.product_id);
    toast({ title: t("Added to cart", "कार्ट में जोड़ा गया"), description: name });
  };
  return (
    <article className="group flex flex-col rounded-2xl border border-border bg-card p-2 transition-shadow hover:shadow-lg sm:p-2.5">
      <Link to={`/shop/${product.product_id}`} className="flex flex-1 flex-col">
        <div className="relative aspect-square overflow-hidden rounded-xl bg-secondary">
          {product.featured_image
            ? <img src={product.featured_image} alt="" loading="lazy" className="h-full w-full object-cover transition-transform duration-500 group-hover:scale-105" />
            : <span className="flex h-full items-center justify-center text-5xl" aria-hidden="true">🛍️</span>}
          {product.tags?.[0] && <span className="absolute left-2 top-2 max-w-[85%] truncate rounded bg-primary px-2 py-0.5 text-[10px] font-semibold text-primary-foreground">{product.tags[0]}</span>}
          {Number(product.rating) > 0 && (
            <span className="absolute bottom-2 right-2 flex items-center gap-1 rounded bg-white/95 px-1.5 py-0.5 text-xs font-semibold text-foreground">
              <Star className="h-3 w-3 fill-rating text-rating" aria-hidden="true" /><span className="sr-only">{t("Rating", "रेटिंग")}</span>{product.rating}
            </span>
          )}
          {soldOut && <span className="absolute inset-0 flex items-center justify-center bg-white/70 text-sm font-bold text-foreground">{t("Out of stock", "स्टॉक में नहीं")}</span>}
        </div>
        <div className="flex-1 px-1 pt-3">
          <p className="text-xs text-muted-foreground">{product.category}</p>
          <h3 className="mt-0.5 line-clamp-2 font-sans text-sm font-semibold leading-snug text-foreground sm:text-[0.95rem]">{name}</h3>
        </div>
        <p className="flex flex-wrap items-baseline gap-x-1.5 px-1 pb-3 pt-2">
          <span className="text-base font-bold text-foreground sm:text-lg">{rupees(product.price)}</span>
          {off(product) > 0 && <>
            <s className="text-xs text-muted-foreground">{rupees(Number(product.original_price))}</s>
            <span className="text-xs font-semibold text-green-700">{t(`${off(product)}% off`, `${off(product)}% छूट`)}</span>
          </>}
        </p>
      </Link>
      <div className="grid gap-2 lg:grid-cols-2">
        <Button variant="outline" size="sm" disabled={soldOut} onClick={add} className="min-w-0 gap-1.5 border-foreground px-2 text-xs sm:gap-2 sm:px-3 sm:text-sm">
          <ShoppingCart aria-hidden="true" />{t("Add to cart", "कार्ट में डालें")}
        </Button>
        <Button variant="cta" size="sm" disabled={soldOut} className="min-w-0 px-2 text-xs sm:px-3 sm:text-sm" onClick={() => { cart.add(product.product_id); navigate("/cart"); }}>{t("Buy now", "अभी खरीदें")}</Button>
      </div>
    </article>
  );
};

/** /shop and /shop/category/:slug. Layout after the Astrotalk store the client likes: category buttons beside the heading, filter bar, big photo cards. */
const ShopPage = () => {
  const t = useT();
  const categoryText = useCategoryText();
  const { slug } = useParams();
  const productList = useShopProducts(), categoryList = useShopCategories();
  const { data: products = [] } = productList, { data: categories = [] } = categoryList;
  // A category page needs both lists
  const isLoading = productList.isLoading || (!!slug && categoryList.isLoading), isError = productList.isError || (!!slug && categoryList.isError);
  const refetch = () => { productList.refetch(); categoryList.refetch(); };
  const [params, setParams] = useSearchParams();
  const get = (k: string) => params.get(k) ?? "";
  const set = (k: string, v: string) => setParams((old) => { const n = new URLSearchParams(old); if (v) n.set(k, v); else n.delete(k); return n; }, { replace: true, preventScrollReset: true });

  const category = categories.find((c) => c.slug === slug);
  usePageMeta(
    category ? category.seo_title || `${category.name} Online | Astromate` : slug ? undefined : "Shop Rudraksha, Gemstones, Yantras and Pooja Essentials | Astromate",
    category ? category.seo_description || category.description || `Shop ${category.name.toLowerCase()} online at Astromate.` : `Shop ${categories.map((c) => c.name.toLowerCase()).join(", ")} and more online at Astromate.`,
    category ? categoryPath(category) : "/shop",
  );
  if (slug && categoryList.isSuccess && !category) {
    const moved = categories.find((c) => c.old_slugs.includes(slug)); // the address was changed in admin
    return moved ? <Navigate to={categoryPath(moved)} replace /> : <NotFound />;
  }

  const inPrice = (p: Product, key: string) => !PRICES[key] || (p.price >= PRICES[key][0] && p.price < PRICES[key][1]);
  const q = get("q").trim().toLowerCase();
  const inCategory = products.filter((p) => (slug ? p.category === category?.name : true));
  const shown = inCategory.filter((p) =>
    inPrice(p, get("price")) && (get("stock") !== "in" || p.stock_quantity > 0) &&
    (!q || [p.name, p.name_hi, p.category, ...(p.tags ?? [])].some((s) => s?.toLowerCase().includes(q))));
  if (SORTS[get("sort")]) shown.sort(SORTS[get("sort")]);
  const filtered = ["q", "price", "stock"].some((k) => get(k));
  const clear = () => setParams({}, { replace: true });

  const priceLabel: Record<string, string> = {
    "0-500": t("Under ₹500", "₹500 से कम"), "500-1000": t("₹500 – ₹999", "₹500 – ₹999"), "1000-2000": t("₹1,000 – ₹1,999", "₹1,000 – ₹1,999"), "2000+": t("₹2,000 and above", "₹2,000 और ऊपर"),
  };
  const pill = "h-10 w-full rounded-full bg-card sm:w-auto sm:min-w-[150px]";

  return (
    <div className="min-h-screen bg-background">
      <Navbar />
      <main>
        {!slug && (
          <PageBanner
            image={banner}
            title={t("Shop", "शॉप")}
            subtitle={t("Rudraksha, gemstones, yantras and pooja essentials — certified and energised", "रुद्राक्ष, रत्न, यंत्र और पूजा सामग्री — प्रमाणित एवं अभिमंत्रित")}
          />
        )}

        <section id="products" className="container mx-auto px-4 py-8">
          {category && (
            <nav aria-label={t("You are here", "आप यहाँ हैं")} className="mb-4 flex items-center gap-1.5 text-sm text-muted-foreground">
              <Link to="/" className="py-1 hover:text-primary">{t("Home", "होम")}</Link><ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              <Link to="/shop" className="py-1 hover:text-primary">{t("Shop", "शॉप")}</Link><ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
              <span className="text-foreground">{categoryText(category, "name")}</span>
            </nav>
          )}
          <CategoryHeading
            as={slug ? "h1" : "h2"}
            text={slug ? `|${category ? categoryText(category, "name") : ""}` : t("All|Products", "सभी|उत्पाद")}
            subtitle={isLoading || isError ? undefined : t(`${shown.length} ${shown.length === 1 ? "product" : "products"}`, `${shown.length} उत्पाद`)}
          >
            {categories.length > 0 && <FilterLink to="/shop" active={!slug}>{t("All", "सभी")}</FilterLink>}
            {categories.map((c) => <FilterLink key={c.slug} to={categoryPath(c)} active={c === category}>{categoryText(c, "name")}</FilterLink>)}
          </CategoryHeading>
          {category?.description && <p className="-mt-1 mb-5 max-w-3xl text-foreground/80">{categoryText(category, "description")}</p>}

          <div className="mb-6 grid grid-cols-2 gap-3 border-y border-border py-3 sm:flex sm:flex-wrap sm:items-center">
            <div className="relative col-span-2 sm:w-64">
              <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" aria-hidden="true" />
              <Input value={get("q")} onChange={(e) => set("q", e.target.value)} placeholder={t("Search products", "उत्पाद खोजें")} aria-label={t("Search products", "उत्पाद खोजें")} className="h-10 rounded-full bg-card pl-9" />
            </div>
            <Select value={PRICES[get("price")] ? get("price") : "all"} onValueChange={(v) => set("price", v === "all" ? "" : v)}>
              <SelectTrigger className={pill} aria-label={t("Price", "कीमत")}><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem value="all">{t("Any price", "कोई भी कीमत")}</SelectItem>
                {Object.keys(PRICES).map((k) => <SelectItem key={k} value={k} disabled={!inCategory.some((p) => inPrice(p, k))}>{priceLabel[k]}</SelectItem>)}
              </SelectContent>
            </Select>
            <Select value={get("stock") === "in" ? "in" : "all"} onValueChange={(v) => set("stock", v === "all" ? "" : v)}>
              <SelectTrigger className={pill} aria-label={t("Availability", "उपलब्धता")}><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem value="all">{t("All stock", "सभी स्टॉक")}</SelectItem>
                <SelectItem value="in">{t("In stock only", "केवल स्टॉक में")}</SelectItem>
              </SelectContent>
            </Select>
            <div className="col-span-2 sm:ml-auto">
              <Select value={SORTS[get("sort")] ? get("sort") : "new"} onValueChange={(v) => set("sort", v === "new" ? "" : v)}>
                <SelectTrigger className={cn(pill, "sm:min-w-[190px]")} aria-label={t("Sort by", "क्रम")}><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="new">{t("Newest first", "नए पहले")}</SelectItem>
                  <SelectItem value="low">{t("Price: low to high", "कीमत: कम से ज़्यादा")}</SelectItem>
                  <SelectItem value="high">{t("Price: high to low", "कीमत: ज़्यादा से कम")}</SelectItem>
                  <SelectItem value="discount">{t("Biggest discount", "सबसे ज़्यादा छूट")}</SelectItem>
                  <SelectItem value="rating">{t("Highest rated", "सबसे अच्छी रेटिंग")}</SelectItem>
                </SelectContent>
              </Select>
            </div>
            {filtered && <Button variant="ghost" size="sm" onClick={clear} className="col-span-2 text-primary"><X aria-hidden="true" />{t("Clear filters", "फ़िल्टर हटाएं")}</Button>}
          </div>

          {isLoading || isError || shown.length === 0 ? (
            <div className="py-16 text-center text-muted-foreground">
              {isLoading ? t("Loading...", "लोड हो रहा है...") : isError ? (
                <>{t("Could not load products.", "उत्पाद लोड नहीं हो सके।")}{" "}<button onClick={() => refetch()} className="text-foreground underline">{t("Try again", "फिर से कोशिश करें")}</button></>
              ) : filtered ? t("No products match these filters.", "इन फ़िल्टर से कोई उत्पाद नहीं मिला।") : t("No products yet.", "अभी कोई उत्पाद नहीं है।")}
            </div>
          ) : (
            <div className="grid grid-cols-2 gap-3 sm:gap-5 md:grid-cols-3 xl:grid-cols-4">
              {shown.map((p) => <ProductCard key={p.product_id} product={p} />)}
            </div>
          )}
        </section>
      </main>
      <Footer />
    </div>
  );
};

export default ShopPage;
