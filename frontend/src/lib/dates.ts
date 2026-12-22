const DAY = 86_400_000;

/** Parse "YYYY-MM-DD" as a UTC midnight timestamp (ms). */
export const dayMs = (iso: string) => Date.parse(`${iso.slice(0, 10)}T00:00:00Z`);

export const fmtDay = (iso: string) => new Date(dayMs(iso)).toLocaleDateString(undefined, { year: "numeric", month: "short", day: "numeric", timeZone: "UTC" });

/** Ticks on the 1st of every `every`-th month (Jan/Jul for 6) between two timestamps. */
export function monthTicks(min: number, max: number, every = 6): { t: number; label: string }[] {
  const out: { t: number; label: string }[] = [];
  const start = new Date(min);
  let y = start.getUTCFullYear();
  let m = Math.ceil((start.getUTCMonth() + (start.getUTCDate() > 1 ? 1 : 0)) / every) * every;
  for (;;) {
    y += Math.floor(m / 12);
    m %= 12;
    const t = Date.UTC(y, m, 1);
    if (t > max) break;
    out.push({ t, label: m === 0 ? String(y) : new Date(t).toLocaleDateString(undefined, { month: "short", timeZone: "UTC" }) });
    m += every;
  }
  return out;
}

/** Whole days between two ISO dates. */
export const daysBetween = (a: string, b: string) => Math.round((dayMs(b) - dayMs(a)) / DAY);
