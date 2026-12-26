// The Today / This Week / This Month / This Year banner on admin pages (Arvind's design).
// Ranges are in India time. `prev` is the same stretch one period back (e.g. yesterday up to this hour),
// so "+12%" compares like with like.
export const PERIODS = ['Today', 'This Week', 'This Month', 'This Year'] as const;
export type Period = typeof PERIODS[number];

const IST = 330 * 60_000;

export function periodRange(p: string, now = new Date()) {
  const d = new Date(now.getTime() + IST); // IST wall clock in the UTC fields
  const start = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  const back = (x: Date) => {
    const y = new Date(x);
    if (p === 'This Year') y.setUTCFullYear(y.getUTCFullYear() - 1);
    else if (p === 'This Month') y.setUTCMonth(y.getUTCMonth() - 1);
    else y.setUTCDate(y.getUTCDate() - (p === 'This Week' ? 7 : 1));
    return y;
  };
  if (p === 'This Week') start.setUTCDate(start.getUTCDate() - ((start.getUTCDay() + 6) % 7)); // Monday
  else if (p === 'This Month') start.setUTCDate(1);
  else if (p === 'This Year') start.setUTCMonth(0, 1);
  const real = (x: Date) => new Date(x.getTime() - IST);
  return { from: real(start), to: now, prevFrom: real(back(start)), prevTo: real(back(d)) };
}

/** "+18%" / "−5%" / "new" for a stat against the previous stretch. */
export const growth = (now: number, before: number) =>
  !before ? (now ? 'new' : '—') : `${now >= before ? '+' : '−'}${Math.abs(Math.round(((now - before) / before) * 100))}%`;
