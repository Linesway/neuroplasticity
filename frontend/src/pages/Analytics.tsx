import type { ReactNode } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useNavigate, useSearchParams } from "react-router-dom";
import { api } from "../api/client";
import type { BehaviorRow, Heatmap as HeatmapData, HeatmapMetric, Overview, StabilityRow, SubjectListItem } from "../api/types";
import { Heatmap, RampLegend } from "../components/Heatmap";
import { TimeChart, type TimePoint } from "../components/TimeChart";
import { useWidth } from "../components/useWidth";
import { robustMax } from "../lib/color";
import { daysBetween, fmtDay } from "../lib/dates";
import { Tile } from "./SubjectDetail";

const METRICS: { key: HeatmapMetric; label: string }[] = [
  { key: "spike_rate_hz", label: "Firing rate" },
  { key: "sbp_uv", label: "Spiking band power" },
  { key: "impedance_kohm", label: "Impedance" },
];

export function Analytics() {
  const [params, setParams] = useSearchParams();
  const subjectId = params.get("subject_id") ?? undefined;
  const metric = (params.get("metric") as HeatmapMetric | null) ?? "spike_rate_hz";
  const navigate = useNavigate();
  const [ref, width] = useWidth<HTMLDivElement>();
  const half = width >= 900 ? Math.floor((width - 16) / 2) - 34 : width - 34;
  const set = (k: string, v: string) => setParams((p) => (p.set(k, v), p));
  const open = (id: number) => navigate(`/experiments/${id}`);

  const subjects = useQuery({ queryKey: ["subjects"], queryFn: () => api.get<SubjectListItem[]>("/subjects") });
  const overview = useQuery({ queryKey: ["analytics", "overview"], queryFn: () => api.get<Overview>("/analytics/overview") });
  const stability = useQuery({
    queryKey: ["analytics", "stability", subjectId],
    queryFn: () => api.get<{ subject: { id: number; name: string } | null; silent_rate_hz: number; sessions: StabilityRow[] }>("/analytics/stability", { subject_id: subjectId }),
  });
  const behavior = useQuery({
    queryKey: ["analytics", "behavior", subjectId],
    queryFn: () => api.get<{ sessions: BehaviorRow[] }>("/analytics/behavior", { subject_id: subjectId }),
  });
  const heatmap = useQuery({
    queryKey: ["analytics", "heatmap", subjectId, metric],
    queryFn: () => api.get<HeatmapData>("/analytics/heatmap", { subject_id: subjectId, metric }),
    placeholderData: keepPreviousData,
  });

  const rows = stability.data?.sessions ?? [];
  const series = (f: (r: StabilityRow) => number | null): TimePoint[] => rows.map((r) => ({ date: r.date, value: f(r), id: r.experiment_id }));
  const brows = behavior.data?.sessions ?? [];
  const first = rows[0];
  const last = rows[rows.length - 1];
  const o = overview.data;

  return (
    <section ref={ref}>
      <div className="filters">
        <h2>Analytics</h2>
        <span className="spacer" />
        <label className="inline">
          Subject
          <select value={subjectId ?? stability.data?.subject?.id ?? ""} onChange={(e) => set("subject_id", e.target.value)}>
            {subjects.data
              ?.filter((s) => s.experiment_count > 0)
              .map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name} ({s.experiment_count} sessions)
                </option>
              ))}
          </select>
        </label>
      </div>

      {o && (
        <div className="tiles">
          <Tile label="Sessions" value={o.experiments} hint={o.first_session ? `${fmtDay(o.first_session)} – ${fmtDay(o.last_session!)}` : undefined} />
          <Tile label="Hours of neural data" value={o.recorded_hours} />
          <Tile label="Trials" value={o.trials} />
          <Tile label="Recordings" value={o.recordings} hint={`${o.recordings_by_status.ready ?? 0} ready`} />
          <Tile label="Impedance readings" value={o.impedance_measurements} />
        </div>
      )}

      {first && last && first !== last && (
        <p className="insight">
          Over {daysBetween(first.date, last.date).toLocaleString()} days, {stability.data?.subject?.name} went from <strong>{first.active_channels}</strong> to{" "}
          <strong>{last.active_channels}</strong> active channels (of {last.channels}), and median firing rate from <strong>{first.median_rate_hz} Hz</strong> to{" "}
          <strong>{last.median_rate_hz} Hz</strong>. Click any point to open that session.
        </p>
      )}

      <div className="grid2">
        <ChartCard title="Active channels" note={`firing ≥ ${stability.data?.silent_rate_hz ?? 0.5} Hz`}>
          <TimeChart points={series((r) => r.active_channels)} unit="channels" width={half} zeroBased onSelect={open} />
        </ChartCard>
        <ChartCard title="Median firing rate" note="threshold crossings per second, across channels">
          <TimeChart points={series((r) => r.median_rate_hz)} unit="Hz" width={half} zeroBased onSelect={open} />
        </ChartCard>
        <ChartCard title="Median spiking band power" note="300–1000 Hz power, a spike-sorting-free signal">
          <TimeChart points={series((r) => r.median_sbp_uv)} unit="µV" width={half} onSelect={open} />
        </ChartCard>
        <ChartCard title="Median electrode impedance" note="sessions where impedance was measured">
          <TimeChart points={series((r) => r.median_impedance_kohm)} unit="kΩ" width={half} onSelect={open} />
        </ChartCard>
        <ChartCard title="Median time to target" note="finger task, per session">
          <TimeChart points={brows.map((r) => ({ date: r.date, value: r.median_trial_s, id: r.experiment_id }))} unit="s" width={half} onSelect={open} />
        </ChartCard>
        <ChartCard title="Slowest trials" note="90th percentile time to target">
          <TimeChart points={brows.map((r) => ({ date: r.date, value: r.p90_trial_s, id: r.experiment_id }))} unit="s" width={half} onSelect={open} />
        </ChartCard>
      </div>

      <div className="card">
        <div className="filters">
          <h3>Every channel, every session</h3>
          <span className="spacer" />
          <div className="segmented">
            {METRICS.map((m) => (
              <button key={m.key} className={m.key === metric ? "on" : ""} onClick={() => set("metric", m.key)}>
                {m.label}
              </button>
            ))}
          </div>
        </div>
        {heatmap.data && heatmap.data.sessions.length > 0 ? (
          <>
            <RampLegend max={robustMax(heatmap.data.values.flat())} units={heatmap.data.units} label="colour scale" />
            <Heatmap sessions={heatmap.data.sessions} values={heatmap.data.values} units={heatmap.data.units} width={width - 34} onSelect={open} />
          </>
        ) : (
          <p className="muted">No data for this metric.</p>
        )}
      </div>

      <details className="card">
        <summary>Table view</summary>
        <div className="scroll">
          <table className="compact">
            <thead>
              <tr>
                <th>Date</th>
                <th>Active ch</th>
                <th>Median rate (Hz)</th>
                <th>Mean rate (Hz)</th>
                <th>Median SBP (µV)</th>
                <th>Median impedance (kΩ)</th>
                <th>Trials</th>
                <th>Median trial (s)</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => {
                const b = brows.find((x) => x.experiment_id === r.experiment_id);
                return (
                  <tr key={r.experiment_id} onClick={() => open(r.experiment_id)}>
                    <td>{fmtDay(r.date)}</td>
                    <td>
                      {r.active_channels}/{r.channels}
                    </td>
                    <td>{r.median_rate_hz}</td>
                    <td>{r.mean_rate_hz}</td>
                    <td>{r.median_sbp_uv ?? "–"}</td>
                    <td>{r.median_impedance_kohm ?? "–"}</td>
                    <td>{b?.trials ?? "–"}</td>
                    <td>{b?.median_trial_s ?? "–"}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </details>
    </section>
  );
}

function ChartCard({ title, note, children }: { title: string; note: string; children: ReactNode }) {
  return (
    <div className="card">
      <h3>
        {title} <span className="muted small">{note}</span>
      </h3>
      {children}
    </div>
  );
}
