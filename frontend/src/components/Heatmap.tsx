import { useEffect, useRef, useState } from "react";
import { rampColor, robustMax } from "../lib/color";
import { fmtDay } from "../lib/dates";

const M = { left: 86, right: 8, top: 8, bottom: 24 };

/** Sessions (rows, oldest at top) x channels (columns). Canvas: 40 x 96 cells is too many DOM nodes for SVG. */
export function Heatmap({
  sessions,
  values,
  units,
  width,
  onSelect,
}: {
  sessions: { experiment_id: number; date: string }[];
  values: (number | null)[][];
  units: string;
  width: number;
  onSelect?: (experimentId: number) => void;
}) {
  const ref = useRef<HTMLCanvasElement>(null);
  const [hover, setHover] = useState<{ row: number; col: number } | null>(null);
  const channels = Math.max(0, ...values.map((r) => r.length));
  const rowH = Math.max(6, Math.min(14, Math.floor(420 / Math.max(1, sessions.length))));
  const height = M.top + M.bottom + rowH * sessions.length;
  const plotW = width - M.left - M.right;
  const cellW = plotW / Math.max(1, channels);
  const max = robustMax(values.flat());

  useEffect(() => {
    const canvas = ref.current;
    if (!canvas) return;
    const dpr = window.devicePixelRatio || 1;
    canvas.width = width * dpr;
    canvas.height = height * dpr;
    const ctx = canvas.getContext("2d")!;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);
    const css = getComputedStyle(canvas);
    const text = css.getPropertyValue("--text-secondary").trim();
    const empty = css.getPropertyValue("--grid").trim();

    values.forEach((row, r) =>
      row.forEach((v, c) => {
        ctx.fillStyle = v === null ? empty : rampColor(v / max);
        ctx.fillRect(M.left + c * cellW, M.top + r * rowH, Math.max(1, cellW - 1), rowH - 1); // 1px surface gap
      }),
    );
    ctx.fillStyle = text;
    ctx.font = "11px system-ui";
    ctx.textAlign = "right";
    ctx.textBaseline = "middle";
    const every = Math.ceil(12 / rowH);
    sessions.forEach((s, r) => r % every === 0 && ctx.fillText(s.date, M.left - 6, M.top + r * rowH + rowH / 2));
    ctx.textAlign = "center";
    ctx.textBaseline = "top";
    for (let c = 0; c < channels; c += 16) ctx.fillText(`ch ${c}`, M.left + c * cellW + cellW / 2, M.top + sessions.length * rowH + 6);
  }, [values, sessions, width, height, cellW, rowH, channels, max]);

  const cell = hover ? values[hover.row]?.[hover.col] : undefined;
  const session = hover ? sessions[hover.row] : undefined;

  return (
    <div className="plot" style={{ width, height }}>
      <canvas
        ref={ref}
        style={{ width, height, cursor: onSelect && hover ? "pointer" : undefined }}
        role="img"
        aria-label={`Heatmap of ${sessions.length} sessions by ${channels} channels`}
        onMouseMove={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          const col = Math.floor((e.clientX - r.left - M.left) / cellW);
          const row = Math.floor((e.clientY - r.top - M.top) / rowH);
          setHover(col >= 0 && col < channels && row >= 0 && row < sessions.length ? { row, col } : null);
        }}
        onMouseLeave={() => setHover(null)}
        onClick={() => session && onSelect?.(session.experiment_id)}
      />
      {hover && session && (
        <div className="tooltip" style={{ left: Math.min(M.left + hover.col * cellW + 12, width - 170), top: M.top + hover.row * rowH + rowH + 4 }}>
          <strong>
            {fmtDay(session.date)} · ch {hover.col}
          </strong>
          <span>{cell === null || cell === undefined ? "not measured" : `${cell} ${units}`}</span>
        </div>
      )}
    </div>
  );
}

/** Legend for the sequential scale: a gradient bar with its end values. */
export function RampLegend({ max, units, label }: { max: number; units: string; label: string }) {
  const stops = Array.from({ length: 13 }, (_, i) => rampColor(i / 12)).join(", ");
  return (
    <div className="ramp-legend">
      <span className="muted small">{label}</span>
      <span>0</span>
      <span className="ramp" style={{ background: `linear-gradient(to right, ${stops})` }} />
      <span>
        ≥{+max.toFixed(2)} {units}
      </span>
      <span className="swatch empty" /> <span className="muted small">not measured</span>
    </div>
  );
}
