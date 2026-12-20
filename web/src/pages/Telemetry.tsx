import { useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { api } from "../api/client";
import type { TelemetryBucket, TelemetrySeries } from "../api/types";
import { LineChart } from "../components/LineChart";
import { useWidth } from "../components/useWidth";

const UNITS: Record<string, string> = { battery_mv: "mV", temp_c: "°C", link_rssi_dbm: "dBm" };
const RANGES = { "6h": 6, "24h": 24, "48h": 48 } as const;
const BUCKET_FOR: Record<keyof typeof RANGES, string> = { "6h": "minute", "24h": "hour", "48h": "hour" };

export function Telemetry() {
  const series = useQuery({ queryKey: ["series"], queryFn: () => api.get<TelemetrySeries[]>("/telemetry/series") });
  const [sel, setSel] = useState<TelemetrySeries | null>(null);
  const [range, setRange] = useState<keyof typeof RANGES>("24h");
  const [ref, width] = useWidth<HTMLDivElement>();
  const current = sel ?? series.data?.[0] ?? null;

  // Round "now" to the minute so the query key is stable across re-renders.
  const to = new Date(Math.ceil(Date.now() / 60_000) * 60_000);
  const from = new Date(to.getTime() - RANGES[range] * 3_600_000);

  const agg = useQuery({
    queryKey: ["agg", current, range, to.toISOString()],
    enabled: !!current,
    queryFn: () =>
      api.get<TelemetryBucket[]>("/telemetry/aggregate", {
        device_id: current!.device_id,
        metric: current!.metric,
        from: from.toISOString(),
        to: to.toISOString(),
        bucket: BUCKET_FOR[range],
      }),
    placeholderData: keepPreviousData,
  });

  return (
    <section ref={ref}>
      <h2>Device telemetry</h2>
      {/* filters live in one row above the chart */}
      <div className="filters">
        <select
          value={current ? `${current.device_id}|${current.metric}` : ""}
          onChange={(e) => {
            const [device_id, metric] = e.target.value.split("|");
            setSel({ device_id: device_id!, metric: metric! });
          }}
        >
          {series.data?.map((s) => (
            <option key={`${s.device_id}|${s.metric}`} value={`${s.device_id}|${s.metric}`}>
              {s.device_id} · {s.metric}
            </option>
          ))}
        </select>
        <div className="segmented">
          {(Object.keys(RANGES) as (keyof typeof RANGES)[]).map((r) => (
            <button key={r} className={r === range ? "on" : ""} onClick={() => setRange(r)}>
              {r}
            </button>
          ))}
        </div>
      </div>
      {current && agg.data && (
        <div className="card">
          <h3>
            {current.metric} <span className="muted small">avg per {BUCKET_FOR[range]}, band = min–max</span>
          </h3>
          <LineChart data={agg.data} unit={UNITS[current.metric] ?? ""} width={width - 34} />
          <details>
            <summary>Table view</summary>
            <table className="compact">
              <thead>
                <tr>
                  <th>Bucket</th>
                  <th>Avg</th>
                  <th>Min</th>
                  <th>Max</th>
                  <th>n</th>
                </tr>
              </thead>
              <tbody>
                {agg.data.map((b) => (
                  <tr key={b.bucket}>
                    <td>{new Date(b.bucket).toLocaleString()}</td>
                    <td>{b.avg}</td>
                    <td>{b.min}</td>
                    <td>{b.max}</td>
                    <td>{b.count}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </details>
        </div>
      )}
    </section>
  );
}
