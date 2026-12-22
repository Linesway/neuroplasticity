import { describe, expect, it } from "vitest";
import { rampColor, robustMax } from "./color";
import { daysBetween, monthTicks } from "./dates";

describe("rampColor", () => {
  it("runs light to dark in light mode and reverses in dark mode", () => {
    expect(rampColor(0, false)).toBe("#cce3fd");
    expect(rampColor(1, false)).toBe("#0e3d7e");
    expect(rampColor(0, true)).toBe("#0e3d7e");
  });
  it("clamps and survives NaN", () => {
    expect(rampColor(7, false)).toBe("#0e3d7e");
    expect(rampColor(Number.NaN, false)).toBe("#cce3fd");
  });
});

describe("robustMax", () => {
  it("ignores nulls and the top 5%", () => {
    const values = [...Array.from({ length: 99 }, (_, i) => i / 10), 1000, null];
    expect(robustMax(values)).toBeLessThan(10);
  });
  it("falls back to 1 when there is nothing to scale", () => {
    expect(robustMax([null, 0])).toBe(1);
  });
});

describe("dates", () => {
  it("monthTicks lands on Jan/Jul and labels years", () => {
    const ticks = monthTicks(Date.UTC(2020, 0, 27), Date.UTC(2021, 6, 2));
    expect(ticks.map((t) => t.label)).toEqual(["Jul", "2021", "Jul"]);
  });
  it("daysBetween", () => {
    expect(daysBetween("2020-01-27", "2020-02-25")).toBe(29);
  });
});
