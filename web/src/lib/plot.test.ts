import { describe, expect, it } from "vitest";
import { bucketAt, bucketExtent, envelopeSegments, linearScale, niceTicks } from "./plot";

describe("linearScale", () => {
  it("maps domain to range, including inverted ranges", () => {
    const s = linearScale({ min: 0, max: 10 }, [100, 0]);
    expect(s(0)).toBe(100);
    expect(s(10)).toBe(0);
    expect(s(5)).toBe(50);
  });
  it("puts a flat domain in the middle instead of dividing by zero", () => {
    expect(linearScale({ min: 3, max: 3 }, [0, 100])(3)).toBe(50);
  });
});

describe("envelopeSegments", () => {
  const extent = { min: -100, max: 100 };

  it("centres each bucket in its column", () => {
    const segs = envelopeSegments([[0, 0], [0, 0], [0, 0], [0, 0]], 400, 200, extent);
    expect(segs.map((s) => s.x)).toEqual([50, 150, 250, 350]);
  });

  it("flips y: data max is near the top of the canvas", () => {
    const [seg] = envelopeSegments([[-100, 100]], 10, 200, extent);
    expect(seg).toEqual({ x: 5, y1: 0, y2: 200 });
  });

  it("gives flat buckets a minimum 1px height", () => {
    const [seg] = envelopeSegments([[0, 0]], 10, 200, extent);
    expect(seg!.y2 - seg!.y1).toBe(1);
  });

  it("derives extent from data by default", () => {
    const segs = envelopeSegments([[-10, 10]], 10, 100);
    expect(segs[0]!.y1).toBeGreaterThan(0);
    expect(segs[0]!.y2).toBeLessThan(100);
  });
});

describe("bucketExtent", () => {
  it("pads the data range", () => {
    expect(bucketExtent([[0, 10], [-10, 5]], 0.1)).toEqual({ min: -12, max: 12 });
  });
});

describe("niceTicks", () => {
  it("picks round steps", () => {
    expect(niceTicks({ min: 0, max: 97 }, 5)).toEqual([0, 20, 40, 60, 80]);
    expect(niceTicks({ min: -0.3, max: 0.3 }, 6)).toEqual([-0.3, -0.2, -0.1, 0, 0.1, 0.2, 0.3]);
  });
});

describe("bucketAt", () => {
  it("clamps to valid indices", () => {
    expect(bucketAt(-5, 100, 10)).toBe(0);
    expect(bucketAt(55, 100, 10)).toBe(5);
    expect(bucketAt(1000, 100, 10)).toBe(9);
  });
});
