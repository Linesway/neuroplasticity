import { useState } from "react";
import type { TelemetryBucket } from "../api/types";
import { linearScale, niceTicks } from "../lib/plot";

const M = { left: 56, right: 16, top: 12, bottom: 28 };

/** Average line with a min/max band. One series, so no legend. */
export function LineChart({ data, unit, width, height = 260 }: { data: TelemetryBucket[]; unit: string; width: number; height?: number }) {
  const [hover, setHover] = useState<number | null>(null);
  if (data.length === 0) return <p className="muted">No data in this range.</p>;

  const pw = width - M.left - M.right;
  const ph = height - M.top - M.bottom;
  const lo = Math.min(...data.map((d) => d.min));
  const hi = Math.max(...data.map((d) => d.max));
  const pad = (hi - lo) * 0.1 || 1;
  const yExt = { min: lo - pad, max: hi + pad };
  const y = linearScale(yExt, [M.top + ph, M.top]);
  const x = (i: number) => M.left + (data.length === 1 ? pw / 2 : (i / (data.length - 1)) * pw);

  const line = data.map((d, i) => `${i ? "L" : "M"}${x(i)},${y(d.avg)}`).join("");
  const band =
    data.map((d, i) => `${i ? "L" : "M"}${x(i)},${y(d.max)}`).join("") +
    data.map((_, i) => `L${x(data.length - 1 - i)},${y(data[data.length - 1 - i]!.min)}`).join("") +
    "Z";
  const xTickEvery = Math.max(1, Math.ceil(data.length / 6));
  const h = hover !== null ? data[hover] : undefined;

  return (
    <div className="plot" style={{ width, height }}>
      <svg
        width={width}
        height={height}
        role="img"
        aria-label={`Telemetry chart, ${data.length} buckets`}
        onMouseMove={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          const px = e.clientX - r.left - M.left;
          // nearest data point to the cursor (points sit at i/(n-1) of the width)
          setHover(px < -10 || px > pw + 10 ? null : Math.min(data.length - 1, Math.max(0, Math.round((px / pw) * (data.length - 1)))));
        }}
        onMouseLeave={() => setHover(null)}
      >
        {niceTicks(yExt, 4).map((t) => (
          <g key={t}>
            <line className="grid" x1={M.left} x2={M.left + pw} y1={y(t)} y2={y(t)} />
            <text className="axis" x={M.left - 6} y={y(t)} textAnchor="end" dominantBaseline="middle">
              {t}
            </text>
          </g>
        ))}
        {data.map((d, i) =>
          i % xTickEvery === 0 ? (
            <text key={d.bucket} className="axis" x={x(i)} y={M.top + ph + 18} textAnchor="middle">
              {new Date(d.bucket).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
            </text>
          ) : null,
        )}
        <path d={band} className="band" />
        <path d={line} className="line" />
        {h && hover !== null && (
          <>
            <line className="crosshair-line" x1={x(hover)} x2={x(hover)} y1={M.top} y2={M.top + ph} />
            <circle className="dot" cx={x(hover)} cy={y(h.avg)} r={4} />
          </>
        )}
      </svg>
      {h && hover !== null && (
        <div className="tooltip" style={{ left: Math.min(x(hover) + 10, width - 170), top: M.top }}>
          <strong>{new Date(h.bucket).toLocaleString()}</strong>
          <span>
            avg {h.avg} {unit}
          </span>
          <span>
            range {h.min} – {h.max} · n={h.count}
          </span>
        </div>
      )}
    </div>
  );
}
