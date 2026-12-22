import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { upload } from "../api/client";
import type { Recording } from "../api/types";

/**
 * Drag-and-drop upload. A .wav carries its own channel count and rate in the header;
 * a raw .bin/.i16 file (interleaved int16) needs them typed in.
 */
export function UploadRecording({ experimentId }: { experimentId: number }) {
  const qc = useQueryClient();
  const [file, setFile] = useState<File | null>(null);
  const [channels, setChannels] = useState(16);
  const [rate, setRate] = useState(20000);
  const [progress, setProgress] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [drag, setDrag] = useState(false);
  const isWav = !!file && (file.type.includes("wav") || file.name.toLowerCase().endsWith(".wav"));

  const send = async () => {
    if (!file) return;
    setError(null);
    setProgress(0);
    try {
      const body = isWav ? new Blob([file], { type: "audio/wav" }) : new Blob([file], { type: "application/octet-stream" });
      await upload<Recording>(`/experiments/${experimentId}/recordings`, body, {
        query: isWav ? {} : { channel_count: channels, sample_rate_hz: rate },
        onProgress: setProgress,
      });
      setFile(null);
      qc.invalidateQueries({ queryKey: ["experiment", String(experimentId)] }); // the page polls until processing finishes
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setProgress(null);
    }
  };

  return (
    <div
      className={`card dropzone${drag ? " drag" : ""}`}
      onDragOver={(e) => (e.preventDefault(), setDrag(true))}
      onDragLeave={() => setDrag(false)}
      onDrop={(e) => {
        e.preventDefault();
        setDrag(false);
        setFile(e.dataTransfer.files[0] ?? null);
      }}
    >
      <strong>Upload a recording</strong>
      <p className="muted small">Drop a 16-bit PCM .wav, or a raw .bin of interleaved little-endian int16 samples (max 64 MB).</p>
      <div className="filters">
        <label className="button-like">
          Choose file
          <input type="file" accept=".wav,.bin,.i16,.dat" hidden onChange={(e) => setFile(e.target.files?.[0] ?? null)} />
        </label>
        {file && (
          <span>
            {file.name} <span className="muted">({(file.size / 1e6).toFixed(2)} MB)</span>
          </span>
        )}
        {file && !isWav && (
          <>
            <label className="inline">
              Channels <input type="number" min={1} max={1024} value={channels} onChange={(e) => setChannels(+e.target.value)} style={{ width: 80 }} />
            </label>
            <label className="inline">
              Rate (Hz) <input type="number" min={1} max={100000} value={rate} onChange={(e) => setRate(+e.target.value)} style={{ width: 100 }} />
            </label>
          </>
        )}
        <span className="spacer" />
        <button className="primary" disabled={!file || progress !== null} onClick={send}>
          {progress !== null ? `Uploading ${Math.round(progress * 100)}%` : "Upload"}
        </button>
      </div>
      {progress !== null && <progress value={progress} max={1} />}
      {error && <p className="error">{error}</p>}
    </div>
  );
}
