// Sequential one-hue ramp (light -> dark blue) for magnitude: heatmaps and the electrode map.
// In dark mode the ramp runs the other way so "near zero" recedes into the dark surface.
const BLUE = ["#cce3fd", "#b6d5f8", "#9dc8f7", "#84b9f3", "#6aabf1", "#519ced", "#338ced", "#257de0", "#2370cd", "#1b64be", "#1757ac", "#0f4a96", "#0e3d7e"];

export function prefersDark(): boolean {
  return typeof window !== "undefined" && window.matchMedia?.("(prefers-color-scheme: dark)").matches;
}

/** Colour for t in [0, 1] (clamped). */
export function rampColor(t: number, dark = prefersDark()): string {
  const steps = dark ? [...BLUE].reverse() : BLUE;
  const i = Math.round(Math.min(1, Math.max(0, Number.isFinite(t) ? t : 0)) * (steps.length - 1));
  return steps[i]!;
}

/** Upper end of the colour scale: the 95th percentile, so one hot channel doesn't wash out the rest. */
export function robustMax(values: (number | null | undefined)[]): number {
  const v = values.filter((x): x is number => typeof x === "number" && Number.isFinite(x)).sort((a, b) => a - b);
  if (v.length === 0) return 1;
  return v[Math.min(v.length - 1, Math.floor(v.length * 0.95))]! || v[v.length - 1]! || 1;
}
