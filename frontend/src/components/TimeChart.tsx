import { useState } from "react";
import { linearScale, niceTicks } from "../lib/plot";
import { dayMs, fmtDay, monthTicks } from "../lib/dates";

export interface TimePoint {
  date: string;
  value: number | null;
  id: number;
}

const M = { left: 52, right: 16, top: 12, bottom: 26 };

/** One measure over calendar time: a 2px line with a dot per session. One series, so no legend. */
export function TimeChart({
  points,
  unit,
  width,
  height = 200,
  zeroBased = false,
  onSelect,
}: {
  points: TimePoint[];
  unit: string;
  width: number;
  height?: number;
  zeroBased?: boolean;
  onSelect?: (id: number) => void;
}) {
  const [hover, setHover] = useState<number | null>(null);
  const data = points.filter((p): p is TimePoint & { value: number } => p.value !== null);
  if (data.length === 0) return <p className="muted">No data.</p>;

  const pw = width - M.left - M.right;
  const ph = height - M.top - M.bottom;
  const ts = data.map((d) => dayMs(d.date));
  const tMin = Math.min(...ts);
  const tMax = Math.max(...ts);
  const lo = zeroBased ? 0 : Math.min(...data.map((d) => d.value));
  const hi = Math.max(...data.map((d) => d.value));
  const pad = (hi - lo) * 0.1 || 1;
  const yExt = { min: zeroBased ? 0 : lo - pad, max: hi + pad };
  const y = linearScale(yExt, [M.top + ph, M.top]);
  const x = linearScale({ min: tMin, max: tMax }, [M.left, M.left + pw]);
  const line = data.map((d, i) => `${i ? "L" : "M"}${x(ts[i]!)},${y(d.value)}`).join("");
  const h = hover !== null ? data[hover] : undefined;

  return (
    <div className="plot" style={{ width, height }}>
      <svg
        width={width}
        height={height}
        role="img"
        aria-label={`${data.length} sessions, ${unit}`}
        onMouseMove={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          const px = e.clientX - r.left;
          let best = 0;
          ts.forEach((t, i) => Math.abs(x(t) - px) < Math.abs(x(ts[best]!) - px) && (best = i));
          setHover(px < M.left - 10 || px > M.left + pw + 10 ? null : best);
        }}
        onMouseLeave={() => setHover(null)}
        onClick={() => h && onSelect?.(h.id)}
        style={{ cursor: onSelect && h ? "pointer" : undefined }}
      >
        {niceTicks(yExt, 4).map((t) => (
          <g key={t}>
            <line className="grid" x1={M.left} x2={M.left + pw} y1={y(t)} y2={y(t)} />
            <text className="axis" x={M.left - 6} y={y(t)} textAnchor="end" dominantBaseline="middle">
              {t}
            </text>
          </g>
        ))}
        {monthTicks(tMin, tMax).map((t) => (
          <text key={t.t} className="axis" x={x(t.t)} y={M.top + ph + 18} textAnchor="middle">
            {t.label}
          </text>
        ))}
        <path d={line} className="line" />
        {data.map((d, i) => (
          <circle key={d.id} className="dot" cx={x(ts[i]!)} cy={y(d.value)} r={hover === i ? 5 : 3} />
        ))}
        {h && hover !== null && <line className="crosshair-line" x1={x(ts[hover]!)} x2={x(ts[hover]!)} y1={M.top} y2={M.top + ph} />}
      </svg>
      {h && hover !== null && (
        <div className="tooltip" style={{ left: Math.min(x(ts[hover]!) + 10, width - 160), top: M.top }}>
          <strong>{fmtDay(h.date)}</strong>
          <span>
            {h.value} {unit}
          </span>
          {onSelect && <span className="muted">click to open session</span>}
        </div>
      )}
    </div>
  );
}
