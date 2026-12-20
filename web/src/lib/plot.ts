// Pure plotting math, no DOM. Pure functions are trivial to unit test, so the
// components that draw (SignalPlot, LineChart) stay thin.

import type { Bucket } from "../api/types";

export interface Extent {
  min: number;
  max: number;
}

/** Linear map from a data domain onto a pixel range. Handles flat domains. */
export function linearScale(domain: Extent, range: [number, number]) {
  const span = domain.max - domain.min;
  const [r0, r1] = range;
  return (v: number) => (span === 0 ? (r0 + r1) / 2 : r0 + ((v - domain.min) / span) * (r1 - r0));
}

/** min/max across buckets, padded so the trace doesn't touch the edges. */
export function bucketExtent(buckets: Bucket[], pad = 0.05): Extent {
  if (buckets.length === 0) return { min: 0, max: 1 };
  let min = Infinity;
  let max = -Infinity;
  for (const [lo, hi] of buckets) {
    if (lo < min) min = lo;
    if (hi > max) max = hi;
  }
  const p = (max - min) * pad || 1;
  return { min: min - p, max: max + p };
}

/**
 * Turn min/max buckets into vertical line segments in pixel space.
 * Bucket i is centred in its column: x = (i + 0.5) * width / n.
 * Screen y grows DOWNWARD, so the data max maps to the smaller y.
 * Each segment is at least 1px tall so flat stretches still draw.
 */
export function envelopeSegments(
  buckets: Bucket[],
  width: number,
  height: number,
  extent: Extent = bucketExtent(buckets),
): { x: number; y1: number; y2: number }[] {
  const y = linearScale(extent, [height, 0]);
  const colW = width / Math.max(buckets.length, 1);
  return buckets.map(([lo, hi], i) => {
    const yTop = y(hi);
    let yBottom = y(lo);
    if (yBottom - yTop < 1) yBottom = yTop + 1;
    return { x: (i + 0.5) * colW, y1: yTop, y2: yBottom };
  });
}

/**
 * ~count "nice" tick values (1, 2, 5 x 10^n steps) covering [min, max].
 * niceTicks({min: 0, max: 97}, 5) -> [0, 20, 40, 60, 80]
 */
export function niceTicks({ min, max }: Extent, count = 5): number[] {
  if (!(max > min)) return [min];
  const raw = (max - min) / count;
  const mag = 10 ** Math.floor(Math.log10(raw));
  const norm = raw / mag;
  const step = (norm >= 5 ? 10 : norm >= 2 ? 5 : norm >= 1 ? 2 : 1) * mag;
  const ticks: number[] = [];
  // epsilon: -0.3 / 0.1 is -2.9999999999999996 in floating point
  for (let v = Math.ceil(min / step - 1e-9) * step; v <= max + step * 1e-9; v += step) {
    ticks.push(Number(v.toFixed(10)) + 0); // "+ 0" turns -0 into 0
  }
  return ticks;
}

/** Index of the bucket under pixel x (for hover readouts). */
export function bucketAt(x: number, width: number, n: number): number {
  if (n <= 0) return -1;
  return Math.min(n - 1, Math.max(0, Math.floor((x / width) * n)));
}
