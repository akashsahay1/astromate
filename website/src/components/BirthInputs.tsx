// Birth detail inputs shared by the home page tools and the tool pages: pick from lists, nothing to type.
import { useState } from "react";
import { format, type Locale } from "date-fns";
import { hi as hiLocale } from "date-fns/locale/hi";
import { CalendarDays, Check, ChevronLeft, ChevronRight, ChevronsUpDown } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Calendar } from "@/components/ui/calendar";
import { Command, CommandEmpty, CommandGroup, CommandInput, CommandItem, CommandList } from "@/components/ui/command";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { useLang, useT } from "@/hooks/useLang";
import { CITIES } from "@/lib/cities";
import { cn } from "@/lib/utils";

const FIELD = "flex h-10 w-full items-center justify-between gap-2 rounded-md border border-input bg-background px-3 text-sm focus:outline-none focus:ring-2 focus:ring-ring";
const pad = (n: number) => String(n).padStart(2, "0");
const toIso = (d: Date) => format(d, "yyyy-MM-dd");
const fromIso = (s: string) => { const [y, m, d] = s.split("-").map(Number); return new Date(y, m - 1, d); };

/** value / onChange use YYYY-MM-DD ("" when empty). Future dates are off unless maxYear is given. */
export const DatePicker = ({ value, onChange, className, label, minYear = 1920, maxYear }: {
  value: string; onChange: (v: string) => void; className?: string; label: string; minYear?: number; maxYear?: number;
}) => {
  const t = useT();
  const { lang } = useLang();
  const locale: Locale | undefined = lang === "hi" ? hiLocale : undefined;
  const now = new Date();
  const last = maxYear ? new Date(maxYear, 11, 31) : now;
  const [open, setOpen] = useState(false);
  const [month, setMonth] = useState(now);
  const selected = value ? fromIso(value) : undefined;
  const go = (y: number, m: number) => {
    const d = new Date(y, m, 1);
    setMonth(d > last ? last : d < new Date(minYear, 0, 1) ? new Date(minYear, 0, 1) : d);
  };
  const y = month.getFullYear(), m = month.getMonth();
  const arrow = "h-8 w-8 shrink-0";

  return (
    <Popover open={open} onOpenChange={(o) => { setOpen(o); if (o) setMonth(selected ?? (maxYear ? now : new Date(2000, 0, 1))); }}>
      <PopoverTrigger asChild>
        <button type="button" aria-label={selected ? `${label}: ${format(selected, "d MMM yyyy", { locale })}` : label} className={cn(FIELD, className)}>
          <span className={cn("truncate", !selected && "opacity-75")}>{selected ? format(selected, "d MMM yyyy", { locale }) : label}</span>
          <CalendarDays className="h-4 w-4 shrink-0 opacity-75" />
        </button>
      </PopoverTrigger>
      <PopoverContent className="w-auto p-3" align="start">
        <div className="flex items-center gap-1">
          <Button type="button" variant="ghost" size="icon" className={arrow} aria-label={t("Previous month", "पिछला महीना")}
            disabled={y === minYear && m === 0} onClick={() => go(y, m - 1)}><ChevronLeft /></Button>
          <Select value={String(m)} onValueChange={(v) => go(y, +v)}>
            <SelectTrigger className="h-8 px-2" aria-label={t("Month", "महीना")}><SelectValue /></SelectTrigger>
            <SelectContent className="max-h-64">
              {Array.from({ length: 12 }, (_, i) => (
                <SelectItem key={i} value={String(i)} disabled={new Date(y, i, 1) > last}>{format(new Date(2000, i, 1), "LLLL", { locale })}</SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Select value={String(y)} onValueChange={(v) => go(+v, m)}>
            <SelectTrigger className="h-8 w-[76px] shrink-0 px-2" aria-label={t("Year", "वर्ष")}><SelectValue /></SelectTrigger>
            <SelectContent className="max-h-64">
              {Array.from({ length: last.getFullYear() - minYear + 1 }, (_, i) => last.getFullYear() - i).map((v) => (
                <SelectItem key={v} value={String(v)}>{v}</SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Button type="button" variant="ghost" size="icon" className={arrow} aria-label={t("Next month", "अगला महीना")}
            disabled={new Date(y, m + 1, 1) > last} onClick={() => go(y, m + 1)}><ChevronRight /></Button>
        </div>
        <Calendar
          mode="single" month={month} onMonthChange={setMonth} selected={selected} locale={locale} showOutsideDays={false}
          disabled={{ before: new Date(minYear, 0, 1), after: last }}
          onSelect={(d) => { if (d) { onChange(toIso(d)); setOpen(false); } }}
          className="p-0 pt-2" classNames={{ caption: "hidden", day_today: "border border-primary" }}
        />
      </PopoverContent>
    </Popover>
  );
};

const isTime = (v: string) => /^\d{2}:\d{2}$/.test(v);

/** Hour, minute and AM/PM lists. Gives "HH:mm", "" when not known, or "partial" while only some are chosen. */
export const TimePicker = ({ value, onChange, className }: { value: string; onChange: (v: string) => void; className?: string }) => {
  const t = useT();
  const [p, setP] = useState(() => {
    if (!isTime(value)) return { h: "", m: "", ap: "" };
    const [h, m] = value.split(":").map(Number);
    return { h: String(h % 12 || 12), m: pad(m), ap: h < 12 ? "AM" : "PM" };
  });
  const set = (part: Partial<typeof p>) => {
    const n = part.h === "none" ? { h: "", m: "", ap: "" } : { ...p, ...part };
    setP(n);
    if (n.h && n.m && n.ap) onChange(`${pad((+n.h % 12) + (n.ap === "PM" ? 12 : 0))}:${n.m}`);
    else onChange(n.h || n.m || n.ap ? "partial" : "");
  };
  const box = cn("gap-1 px-2 [&>span]:data-[placeholder]:opacity-75", className);
  return (
    <div className="grid grid-cols-3 gap-2">
      <Select value={p.h} onValueChange={(h) => set({ h })}>
        <SelectTrigger className={box} aria-label={t("Birth hour", "जन्म का घंटा")}><SelectValue placeholder="HH" /></SelectTrigger>
        <SelectContent className="max-h-64">
          <SelectItem value="none">{t("Not known", "पता नहीं")}</SelectItem>
          {Array.from({ length: 12 }, (_, i) => <SelectItem key={i} value={String(i + 1)}>{i + 1}</SelectItem>)}
        </SelectContent>
      </Select>
      <Select value={p.m} onValueChange={(m) => set({ m })}>
        <SelectTrigger className={box} aria-label={t("Birth minute", "जन्म का मिनट")}><SelectValue placeholder="MM" /></SelectTrigger>
        <SelectContent className="max-h-64">{Array.from({ length: 60 }, (_, i) => <SelectItem key={i} value={pad(i)}>{pad(i)}</SelectItem>)}</SelectContent>
      </Select>
      <Select value={p.ap} onValueChange={(ap) => set({ ap })}>
        <SelectTrigger className={box} aria-label={t("Morning or evening", "सुबह या शाम")}><SelectValue placeholder="--" /></SelectTrigger>
        <SelectContent><SelectItem value="AM">AM</SelectItem><SelectItem value="PM">PM</SelectItem></SelectContent>
      </Select>
    </div>
  );
};

/** Values are "male" / "female" (and "other" when allowed), "" when not chosen. */
export const GenderSelect = ({ value, onChange, className, other }: { value: string; onChange: (v: string) => void; className?: string; other?: boolean }) => {
  const t = useT();
  return (
    <Select value={value} onValueChange={onChange}>
      <SelectTrigger className={cn("[&>span]:data-[placeholder]:opacity-75", className)} aria-label={t("Gender", "लिंग")}><SelectValue placeholder={t("Gender", "लिंग")} /></SelectTrigger>
      <SelectContent>
        <SelectItem value="male">{t("Male", "पुरुष")}</SelectItem>
        <SelectItem value="female">{t("Female", "महिला")}</SelectItem>
        {other && <SelectItem value="other">{t("Other", "अन्य")}</SelectItem>}
      </SelectContent>
    </Select>
  );
};

/** Searchable list of Indian cities; value is the city label, e.g. "Ranchi, Jharkhand". */
export const CitySelect = ({ value, onChange, className, label }: { value: string; onChange: (v: string) => void; className?: string; label: string }) => {
  const t = useT();
  const [open, setOpen] = useState(false);
  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <button type="button" aria-label={value ? `${label}: ${value}` : label} className={cn(FIELD, className)}>
          <span className={cn("truncate", !value && "opacity-75")}>{value || label}</span>
          <ChevronsUpDown className="h-4 w-4 shrink-0 opacity-60" />
        </button>
      </PopoverTrigger>
      <PopoverContent className="w-72 p-0" align="start">
        <Command filter={(v, s) => { const i = v.toLowerCase().indexOf(s.trim().toLowerCase()); return i === 0 ? 1 : i > 0 ? 0.5 : 0; }}>
          <CommandInput placeholder={t("Search city (in English)", "शहर खोजें (अंग्रेज़ी में)")} />
          <CommandList className="max-h-60">
            <CommandEmpty>{t("Not in the list. Choose the nearest big city.", "सूची में नहीं है। नज़दीकी बड़ा शहर चुनें।")}</CommandEmpty>
            <CommandGroup>
              {CITIES.map((c) => (
                <CommandItem key={c.label} value={c.label} onSelect={() => { onChange(c.label); setOpen(false); }}>
                  <Check className={cn("mr-2 h-4 w-4", value === c.label ? "opacity-100" : "opacity-0")} />
                  {c.label}
                </CommandItem>
              ))}
            </CommandGroup>
          </CommandList>
        </Command>
      </PopoverContent>
    </Popover>
  );
};
