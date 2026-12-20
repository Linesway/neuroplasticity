import { useEffect, useRef, useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { Link, useParams } from "react-router-dom";
import { api } from "../api/client";
import type { ExperimentDetail, Recording, SignalWindow } from "../api/types";
import { SignalPlot } from "../components/SignalPlot";
import { useWidth } from "../components/useWidth";

export function ExperimentDetailPage() {
  const { id } = useParams();
  const { data: exp, error } = useQuery({
    queryKey: ["experiment", id],
    queryFn: () => api.get<ExperimentDetail>(`/experiments/${id}`),
    // Poll while any recording is still processing; stop once all settle.
    refetchInterval: (q) => (q.state.data?.recordings.some((r) => r.status === "pending" || r.status === "processing") ? 1500 : false),
  });

  if (error) return <p className="error">{error.message}</p>;
  if (!exp) return <p>Loading…</p>;

  return (
    <section>
      <p>
        <Link to="/experiments">← Experiments</Link>
      </p>
      <h2>{exp.title}</h2>
      <p className="muted">
        Subject {exp.subject.name} ({exp.subject.species}) · owner {exp.owner.name} · <span className={`badge ${exp.status}`}>{exp.status}</span>
      </p>
      {exp.notes && <p>{exp.notes}</p>}
      <h3>Recordings</h3>
      {exp.recordings.length === 0 && <p className="muted">No recordings yet. Upload one through the API (see README).</p>}
      {exp.recordings.map((r) => (
        <RecordingPanel key={r.id} rec={r} />
      ))}
    </section>
  );
}

function RecordingPanel({ rec }: { rec: Recording }) {
  const [channel, setChannel] = useState(0);
  const duration = rec.duration_s ?? 0;
  const [view, setView] = useState<[number, number]>([0, Math.min(duration, 0.5)]);
  const [ref, width] = useWidth<HTMLDivElement>();

  if (rec.status !== "ready") {
    return (
      <div className="card">
        Recording #{rec.id}: <span className={`badge ${rec.status}`}>{rec.status}</span> {rec.error && <span className="error">{rec.error}</span>}
      </div>
    );
  }

  const span = view[1] - view[0];
  const setClamped = (start: number, len: number) => {
    const l = Math.min(Math.max(len, 0.005), duration);
    const s = Math.min(Math.max(start, 0), duration - l);
    setView([+s.toFixed(4), +(s + l).toFixed(4)]);
  };

  return (
    <div className="card" ref={ref}>
      <div className="filters">
        <strong>
          Recording #{rec.id} · {rec.channel_count} ch @ {rec.sample_rate_hz / 1000} kHz · {duration.toFixed(2)} s
        </strong>
        <span className="spacer" />
        <label className="inline">
          Channel{" "}
          <select value={channel} onChange={(e) => setChannel(+e.target.value)}>
            {rec.stats.map((s) => (
              <option key={s.channel} value={s.channel}>
                {s.channel}
                {s.noise_sigma === 0 ? " (dead)" : ""}
              </option>
            ))}
          </select>
        </label>
        <ListenButton recId={rec.id} channel={channel} />
        <button onClick={() => setClamped(view[0] - span / 2, span)}>◀ Pan</button>
        <button onClick={() => setClamped(view[0] + span / 4, span / 2)}>Zoom in</button>
        <button onClick={() => setClamped(view[0] - span / 2, span * 2)}>Zoom out</button>
        <button onClick={() => setClamped(view[0] + span / 2, span)}>Pan ▶</button>
      </div>
      <SignalWindowView recId={rec.id} channel={channel} view={view} width={width - 2} />
      <StatsTable rec={rec} selected={channel} onSelect={setChannel} />
    </div>
  );
}

/** Plays one channel as audio: background noise is a hiss, each spike a click. */
function ListenButton({ recId, channel }: { recId: number; channel: number }) {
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
      const blob = await api.blob(`/recordings/${recId}/audio`, { channel });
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
        {state === "playing" ? "■ Stop" : state === "loading" ? "Loading…" : "▶ Listen"}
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
        {data.sample_count.toLocaleString()} samples drawn as {data.buckets.length} min/max columns
      </p>
    </div>
  );
}

/** The table view of the per-channel stats (also serves as the chart's accessible alternative). */
function StatsTable({ rec, selected, onSelect }: { rec: Recording; selected: number; onSelect: (c: number) => void }) {
  return (
    <details>
      <summary>Per-channel stats ({rec.stats.filter((s) => s.noise_sigma === 0).length} dead)</summary>
      <table className="compact">
        <thead>
          <tr>
            <th>Ch</th>
            <th>Spike rate (Hz)</th>
            <th>Spikes</th>
            <th>Noise σ (µV)</th>
            <th>RMS</th>
            <th>Min</th>
            <th>Max</th>
          </tr>
        </thead>
        <tbody>
          {rec.stats.map((s) => (
            <tr key={s.channel} className={s.channel === selected ? "selected" : ""} onClick={() => onSelect(s.channel)}>
              <td>{s.channel}</td>
              <td>{s.spike_rate_hz.toFixed(1)}</td>
              <td>{s.spike_count}</td>
              <td>{s.noise_sigma === 0 ? <span className="badge failed">⚠ dead</span> : s.noise_sigma.toFixed(1)}</td>
              <td>{s.rms.toFixed(1)}</td>
              <td>{s.min}</td>
              <td>{s.max}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </details>
  );
}
