import { useState } from "react";
import type { ElectrodeSite } from "../api/types";
import { prefersDark, rampColor, robustMax } from "../lib/color";

type Metric = "spike_rate_hz" | "impedance_kohm";
const value = (e: ElectrodeSite, m: Metric) => (m === "spike_rate_hz" ? e.spike_rate_hz : e.impedance_ohm === null ? null : e.impedance_ohm / 1000);

/** Each implanted array drawn as its physical grid; cells coloured by the latest session's value. */
export function ElectrodeMap({ electrodes }: { electrodes: ElectrodeSite[] }) {
  const [metric, setMetric] = useState<Metric>("spike_rate_hz");
  const [hover, setHover] = useState<ElectrodeSite | null>(null);
  const arrays = [...new Set(electrodes.map((e) => e.array_name))];
  const max = robustMax(electrodes.map((e) => value(e, metric)));
  const units = metric === "spike_rate_hz" ? "Hz" : "kΩ";
  const cell = 30;

  return (
    <div>
      <div className="filters">
        <div className="segmented">
          <button className={metric === "spike_rate_hz" ? "on" : ""} onClick={() => setMetric("spike_rate_hz")}>
            Firing rate
          </button>
          <button className={metric === "impedance_kohm" ? "on" : ""} onClick={() => setMetric("impedance_kohm")}>
            Impedance
          </button>
        </div>
        <span className="muted small">latest session · {prefersDark() ? "lighter" : "darker"} = higher · ⚠ = silent channel (&lt; 0.5 Hz)</span>
      </div>
      <div className="arrays">
        {arrays.map((name) => {
          const sites = electrodes.filter((e) => e.array_name === name);
          const rows = Math.max(...sites.map((e) => e.row)) + 1;
          const cols = Math.max(...sites.map((e) => e.col)) + 1;
          return (
            <figure key={name}>
              <svg width={cols * cell} height={rows * cell} role="img" aria-label={`${name} array, ${sites.length} electrodes`}>
                {sites.map((e) => {
                  const v = value(e, metric);
                  const silent = e.spike_rate_hz !== null && e.spike_rate_hz < 0.5;
                  return (
                    <g key={e.id} onMouseEnter={() => setHover(e)} onMouseLeave={() => setHover(null)}>
                      <rect className="site" x={e.col * cell + 1} y={e.row * cell + 1} width={cell - 2} height={cell - 2} rx={4} fill={v === null ? "var(--grid)" : rampColor(v / max)} />
                      <text className="site-label" x={e.col * cell + cell / 2} y={e.row * cell + cell / 2} textAnchor="middle" dominantBaseline="middle">
                        {silent ? "⚠" : e.channel}
                      </text>
                    </g>
                  );
                })}
              </svg>
              <figcaption className="muted small">
                {name} array · {sites.length} sites
              </figcaption>
            </figure>
          );
        })}
        <div className="site-readout card">
          {hover ? (
            <>
              <strong>Channel {hover.channel}</strong>
              <span>
                {hover.array_name} array, row {hover.row}, col {hover.col}
              </span>
              <span>{hover.location}</span>
              <span>Firing rate: {hover.spike_rate_hz === null ? "–" : `${hover.spike_rate_hz} Hz`}</span>
              <span>Impedance: {hover.impedance_ohm === null ? "not measured" : `${(hover.impedance_ohm / 1000).toFixed(0)} kΩ`}</span>
            </>
          ) : (
            <span className="muted">Hover an electrode</span>
          )}
          <span className="muted small">
            scale 0 – {+max.toFixed(1)} {units}
          </span>
        </div>
      </div>
    </div>
  );
}
