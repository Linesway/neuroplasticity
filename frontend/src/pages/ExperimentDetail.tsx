import { useEffect, useRef, useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { Link, useLocation, useParams } from "react-router-dom";
import { api } from "../api/client";
import type { ChannelStats, ExperimentDetail, Recording, RecordingKind, SignalWindow, Trial } from "../api/types";
import { ExperimentForm } from "../components/Forms";
import { SignalPlot } from "../components/SignalPlot";
import { UploadRecording } from "../components/UploadRecording";
import { useWidth } from "../components/useWidth";
import { fmtDay } from "../lib/dates";

const KIND_LABEL: Record<RecordingKind, string> = {
  broadband: "Broadband voltage",
  threshold_crossings: "Spike counts (threshold crossings)",
  spiking_band_power: "Spiking band power",
  kinematics: "Finger kinematics",
};
const isDead = (s: ChannelStats) => s.dead ?? s.noise_sigma === 0;

export function ExperimentDetailPage() {
  const { id } = useParams();
  const { hash } = useLocation();
  const [editing, setEditing] = useState(false);
  const { data: exp, error } = useQuery({
    queryKey: ["experiment", id],
    queryFn: () => api.get<ExperimentDetail>(`/experiments/${id}`),
    // Poll while any recording is still processing; stop once all settle.
    refetchInterval: (q) => (q.state.data?.recordings.some((r) => r.status === "pending" || r.status === "processing") ? 1500 : false),
  });

  // Search results link to #recording-<id>; scroll there once the data is on screen.
  useEffect(() => {
    if (exp && hash) document.getElementById(hash.slice(1))?.scrollIntoView({ behavior: "smooth" });
  }, [exp, hash]);

  if (error) return <p className="error">{error.message}</p>;
  if (!exp) return <p>Loading…</p>;

  return (
    <section>
      <p>
        <Link to="/experiments">← Experiments</Link>
      </p>
      <div className="filters">
        <h2>{exp.title}</h2>
        <span className="spacer" />
        {exp.permissions.update && <button onClick={() => setEditing(!editing)}>{editing ? "Cancel" : "Edit"}</button>}
      </div>
      <p className="muted">
        <Link to={`/subjects/${exp.subject.id}`}>{exp.subject.name}</Link> ({exp.subject.species}) · {exp.performed_on ? fmtDay(exp.performed_on) : "no date"} · owner{" "}
        {exp.owner.name} · <span className={`badge ${exp.status}`}>{exp.status}</span>
        {exp.source_url && (
          <>
            {" "}
            · source{" "}
            <a href={exp.source_url} target="_blank" rel="noreferrer">
              {exp.external_id?.split("/")[0] ?? "dataset"} ↗
            </a>
          </>
        )}
      </p>
      {editing && <ExperimentForm initial={exp} onDone={() => setEditing(false)} />}
      {exp.notes && <p>{exp.notes}</p>}

      {exp.trial_summary.count > 0 && <TrialsCard experimentId={exp.id} count={exp.trial_summary.count} median={exp.trial_summary.median_s} />}

      <h3>Recordings</h3>
      {exp.permissions.upload && <UploadRecording experimentId={exp.id} />}
      {exp.recordings.length === 0 && <p className="muted">No recordings yet.</p>}
      {exp.recordings.map((r) => (
        <RecordingPanel key={r.id} rec={r} />
      ))}
    </section>
  );
}

function TrialsCard({ experimentId, count, median }: { experimentId: number; count: number; median: number | null }) {
  const [open, setOpen] = useState(false);
  const trials = useQuery({ queryKey: ["trials", experimentId], queryFn: () => api.get<Trial[]>(`/experiments/${experimentId}/trials`), enabled: open });
  const timedOut = trials.data?.filter((t) => t.timeout_ms !== null && t.duration_s * 1000 >= t.timeout_ms).length;

  return (
    <div className="card">
      <details onToggle={(e) => setOpen((e.target as HTMLDetailsElement).open)}>
        <summary>
          <strong>{count} trials</strong> · median {median?.toFixed(2)} s to reach the target
          {timedOut !== undefined && ` · ${timedOut} timed out`}
        </summary>
        <div className="scroll">
          <table className="compact">
            <thead>
              <tr>
                <th>#</th>
                <th>Start (s)</th>
                <th>Duration (s)</th>
                <th>Index target</th>
                <th>MRS target</th>
                <th>Style</th>
              </tr>
            </thead>
            <tbody>
              {trials.data?.map((t) => (
                <tr key={t.number}>
                  <td>{t.number}</td>
                  <td>{t.start_s.toFixed(2)}</td>
                  <td>{t.duration_s.toFixed(2)}</td>
                  <td>{t.index_target?.toFixed(3)}</td>
                  <td>{t.mrs_target?.toFixed(3)}</td>
                  <td>{t.target_style}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </details>
    </div>
  );
}

/** Open on the busiest channel rather than channel 0, which may be silent. */
const busiest = (rec: Recording) => rec.stats.reduce((best, s) => ((s.spike_rate_hz ?? s.rms) > (best.spike_rate_hz ?? best.rms) ? s : best), rec.stats[0]!)?.channel ?? 0;

function RecordingPanel({ rec }: { rec: Recording }) {
  const [channel, setChannel] = useState(() => (rec.stats.length && rec.kind !== "kinematics" ? busiest(rec) : 0));
  const duration = rec.duration_s ?? 0;
  const binned = rec.kind !== "broadband";
  const [view, setView] = useState<[number, number]>([0, Math.min(duration, binned ? 30 : 0.5)]);
  const [ref, width] = useWidth<HTMLDivElement>();

  if (rec.status !== "ready") {
    return (
      <div className="card" id={`recording-${rec.id}`}>
        Recording #{rec.id} · {KIND_LABEL[rec.kind]}: <span className={`badge ${rec.status}`}>{rec.status}</span> {rec.error && <span className="error">{rec.error}</span>}
      </div>
    );
  }

  const span = view[1] - view[0];
  const setClamped = (start: number, len: number) => {
    const l = Math.min(Math.max(len, binned ? 1 : 0.005), duration);
    const s = Math.min(Math.max(start, 0), duration - l);
    setView([+s.toFixed(4), +(s + l).toFixed(4)]);
  };
  const name = (i: number) => rec.channel_names[i] ?? `ch ${i}`;
  const rate = rec.sample_rate_hz >= 1000 ? `${rec.sample_rate_hz / 1000} kHz` : `${rec.sample_rate_hz} Hz`;

  return (
    <div className="card" ref={ref} id={`recording-${rec.id}`}>
      <div className="filters">
        <strong>
          #{rec.id} {KIND_LABEL[rec.kind]}
        </strong>
        <span className="muted">
          {rec.channel_count} ch @ {rate} · {duration >= 120 ? `${(duration / 60).toFixed(1)} min` : `${duration.toFixed(2)} s`} · {rec.units}
        </span>
        <span className="spacer" />
        <label className="inline">
          Channel{" "}
          <select value={channel} onChange={(e) => setChannel(+e.target.value)}>
            {rec.stats.map((s) => (
              <option key={s.channel} value={s.channel}>
                {name(s.channel)}
                {isDead(s) ? " (silent)" : ""}
              </option>
            ))}
          </select>
        </label>
        {(rec.kind === "broadband" || rec.kind === "threshold_crossings") && <ListenButton recId={rec.id} channel={channel} startS={binned ? view[0] : undefined} />}
      </div>
      <div className="filters">
        <button onClick={() => setClamped(view[0] - span / 2, span)}>◀ Pan</button>
        <button onClick={() => setClamped(view[0] + span / 4, span / 2)}>Zoom in</button>
        <button onClick={() => setClamped(view[0] - span / 2, span * 2)}>Zoom out</button>
        <button onClick={() => setClamped(view[0] + span / 2, span)}>Pan ▶</button>
        <button className="ghost" onClick={() => setClamped(0, duration)}>
          Whole recording
        </button>
        <span className="muted small">
          {view[0].toFixed(2)}–{view[1].toFixed(2)} s
        </span>
      </div>
      <SignalWindowView recId={rec.id} channel={channel} view={view} width={width - 34} />
      <StatsTable rec={rec} selected={channel} onSelect={setChannel} name={name} />
    </div>
  );
}

/** Plays one channel as audio. Raw voltage: hiss + spike clicks. Spike counts: one click per counted spike, 30 s from the view start. */
function ListenButton({ recId, channel, startS }: { recId: number; channel: number; startS?: number }) {
  const audio = useRef<HTMLAudioElement | null>(null);
  const run = useRef(0); // bumps on stop, so a slow download can't start playing after you moved on
  const [state, setState] = useState<"idle" | "loading" | "playing">("idle");
  const [error, setError] = useState<string | null>(null);

  const stop = () => {
    run.current++;
    if (audio.current) {
      audio.current.pause();
      URL.revokeObjectURL(audio.current.src);
      audio.current = null;
    }
    setState("idle");
  };
  useEffect(() => stop, [recId, channel]);

  const play = async () => {
    const mine = ++run.current;
    setError(null);
    setState("loading");
    try {
      const query = startS === undefined ? { channel } : { channel, start_s: startS, end_s: startS + 30 };
      const blob = await api.blob(`/recordings/${recId}/audio`, query);
      if (mine !== run.current) return;
      const a = new Audio(URL.createObjectURL(blob));
      a.onended = stop;
      audio.current = a;
      await a.play();
      setState("playing");
    } catch (e) {
      stop();
      setError(e instanceof Error ? e.message : String(e));
    }
  };

  return (
    <>
      <button onClick={state === "playing" ? stop : play} disabled={state === "loading"} title="Play this channel as sound">
        {state === "playing" ? "■ Stop" : state === "loading" ? "Loading…" : startS === undefined ? "▶ Listen" : "▶ Listen (30 s)"}
      </button>
      {error && <span className="error">{error}</span>}
    </>
  );
}

function SignalWindowView({ recId, channel, view, width }: { recId: number; channel: number; view: [number, number]; width: number }) {
  const points = Math.max(10, Math.min(5000, width - 68)); // one bucket per horizontal pixel
  const { data, isFetching } = useQuery({
    queryKey: ["window", recId, channel, view, points],
    queryFn: () => api.get<SignalWindow>(`/recordings/${recId}/window`, { channel, start_s: view[0], end_s: view[1], points }),
    placeholderData: keepPreviousData,
    staleTime: Infinity, // a recording never changes once ready
  });
  if (!data) return <div style={{ height: 220 }}>Loading…</div>;
  return (
    <div style={{ opacity: isFetching ? 0.6 : 1 }}>
      <SignalPlot win={data} width={width} />
      <p className="muted small">
        {data.channel_name}: {data.sample_count.toLocaleString()} samples drawn as {data.buckets.length} min/max columns
      </p>
    </div>
  );
}

/** The table view of the per-channel stats (also serves as the chart's accessible alternative). */
function StatsTable({ rec, selected, onSelect, name }: { rec: Recording; selected: number; onSelect: (c: number) => void; name: (i: number) => string }) {
  const spikes = rec.kind === "broadband" || rec.kind === "threshold_crossings";
  const fmt = (v: number | null | undefined, d = 2) => (v === null || v === undefined ? "–" : v.toFixed(d));
  return (
    <details>
      <summary>
        Per-channel stats ({rec.stats.filter(isDead).length} {spikes ? "silent" : "flat"})
      </summary>
      <div className="scroll">
        <table className="compact">
          <thead>
            <tr>
              <th>Channel</th>
              {spikes && <th>Spike rate (Hz)</th>}
              {spikes && <th>Spikes</th>}
              {rec.kind === "broadband" && <th>Noise σ (µV)</th>}
              <th>Mean ({rec.units})</th>
              <th>RMS</th>
              <th>Min</th>
              <th>Max</th>
            </tr>
          </thead>
          <tbody>
            {rec.stats.map((s) => (
              <tr key={s.channel} className={s.channel === selected ? "selected" : ""} onClick={() => onSelect(s.channel)}>
                <td>
                  {name(s.channel)} {isDead(s) && <span className="badge failed">⚠ {spikes ? "silent" : "flat"}</span>}
                </td>
                {spikes && <td>{fmt(s.spike_rate_hz)}</td>}
                {spikes && <td>{s.spike_count}</td>}
                {rec.kind === "broadband" && <td>{fmt(s.noise_sigma, 1)}</td>}
                <td>{fmt(s.mean, 3)}</td>
                <td>{fmt(s.rms, 3)}</td>
                <td>{s.min}</td>
                <td>{s.max}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </details>
  );
}
