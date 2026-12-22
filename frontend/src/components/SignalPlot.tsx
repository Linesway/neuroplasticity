import { useEffect, useRef, useState } from "react";
import type { SignalWindow } from "../api/types";
import { bucketAt, bucketExtent, envelopeSegments, linearScale, niceTicks } from "../lib/plot";

const MARGIN = { left: 56, right: 12, top: 8, bottom: 28 };

/**
 * Canvas plot of a min/max envelope. Canvas (not SVG) because a trace is
 * thousands of segments; SVG would create thousands of DOM nodes.
 */
export function SignalPlot({ win, width, height = 220 }: { win: SignalWindow; width: number; height?: number }) {
  const ref = useRef<HTMLCanvasElement>(null);
  const [hover, setHover] = useState<number | null>(null);
  const plotW = width - MARGIN.left - MARGIN.right;
  const plotH = height - MARGIN.top - MARGIN.bottom;
  const extent = bucketExtent(win.buckets);

  useEffect(() => {
    const canvas = ref.current;
    if (!canvas) return;
    const dpr = window.devicePixelRatio || 1; // crisp on retina screens
    canvas.width = width * dpr;
    canvas.height = height * dpr;
    const ctx = canvas.getContext("2d")!;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);
    const css = getComputedStyle(canvas);
    const grid = css.getPropertyValue("--grid").trim();
    const text = css.getPropertyValue("--text-secondary").trim();
    const series = css.getPropertyValue("--series-1").trim();

    // recessive grid + y labels (text ink, never the series color)
    const y = linearScale(extent, [MARGIN.top + plotH, MARGIN.top]);
    ctx.font = "11px system-ui";
    ctx.fillStyle = text;
    ctx.strokeStyle = grid;
    ctx.lineWidth = 1;
    ctx.textAlign = "right";
    ctx.textBaseline = "middle";
    for (const t of niceTicks(extent, 4)) {
      const py = Math.round(y(t)) + 0.5;
      ctx.beginPath();
      ctx.moveTo(MARGIN.left, py);
      ctx.lineTo(MARGIN.left + plotW, py);
      ctx.stroke();
      ctx.fillText(`${t}`, MARGIN.left - 6, py);
    }
    // x labels in seconds
    const x = linearScale({ min: win.start_s, max: win.end_s }, [MARGIN.left, MARGIN.left + plotW]);
    ctx.textAlign = "center";
    ctx.textBaseline = "top";
    for (const t of niceTicks({ min: win.start_s, max: win.end_s }, 6)) {
      ctx.fillText(`${t}s`, x(t), MARGIN.top + plotH + 8);
    }

    // the trace: one vertical line per bucket
    ctx.strokeStyle = series;
    ctx.beginPath();
    for (const s of envelopeSegments(win.buckets, plotW, plotH, extent)) {
      const px = MARGIN.left + s.x;
      ctx.moveTo(px, MARGIN.top + s.y1);
      ctx.lineTo(px, MARGIN.top + s.y2);
    }
    ctx.stroke();
  }, [win, width, height, plotW, plotH, extent]);

  const n = win.buckets.length;
  const hovered = hover !== null ? win.buckets[hover] : undefined;
  const hoverX = hover !== null ? MARGIN.left + ((hover + 0.5) / n) * plotW : 0;
  const hoverT = hover !== null ? win.start_s + ((hover + 0.5) / n) * (win.end_s - win.start_s) : 0;

  return (
    <div className="plot" style={{ width, height }}>
      <canvas
        ref={ref}
        style={{ width, height }}
        onMouseMove={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          const px = e.clientX - r.left - MARGIN.left;
          setHover(px < 0 || px > plotW ? null : bucketAt(px, plotW, n));
        }}
        onMouseLeave={() => setHover(null)}
        aria-label={`${win.channel_name} signal, ${win.start_s}s to ${win.end_s}s`}
        role="img"
      />
      {hovered && (
        <>
          <div className="crosshair" style={{ left: hoverX, top: MARGIN.top, height: plotH }} />
          <div className="tooltip" style={{ left: Math.min(hoverX + 10, width - 150), top: MARGIN.top }}>
            <strong>{hoverT.toFixed(4)} s</strong>
            <span>
              min {hovered[0]} {win.units} · max {hovered[1]} {win.units}
            </span>
          </div>
        </>
      )}
    </div>
  );
}
