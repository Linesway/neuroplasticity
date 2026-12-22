import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "react-router-dom";
import { api } from "../api/client";
import type { Experiment, Paginated, SubjectDetail } from "../api/types";
import { ElectrodeMap } from "../components/ElectrodeMap";
import { SubjectForm } from "../components/Forms";
import { daysBetween, fmtDay } from "../lib/dates";

export function SubjectDetailPage() {
  const { id } = useParams();
  const [editing, setEditing] = useState(false);
  const { data: s, error } = useQuery({ queryKey: ["subject", id], queryFn: () => api.get<SubjectDetail>(`/subjects/${id}`) });
  const sessions = useQuery({
    queryKey: ["experiments", { subject_id: id, per_page: 100 }],
    queryFn: () => api.get<Paginated<Experiment>>("/experiments", { subject_id: id, per_page: 100 }),
  });

  if (error) return <p className="error">{error.message}</p>;
  if (!s) return <p>Loading…</p>;
  const dated = (sessions.data?.data ?? []).filter((e) => e.performed_on).map((e) => e.performed_on!).sort();
  const silent = s.electrodes.filter((e) => e.spike_rate_hz !== null && e.spike_rate_hz < 0.5).length;

  return (
    <section>
      <p>
        <Link to="/subjects">← Subjects</Link>
      </p>
      <div className="filters">
        <h2>{s.name}</h2>
        <span className="muted">
          {s.species}
          {s.sex && ` · ${s.sex}`}
          {s.born_on && ` · born ${fmtDay(s.born_on)}`}
        </span>
        <span className="spacer" />
        {s.permissions.update && <button onClick={() => setEditing(!editing)}>{editing ? "Cancel" : "Edit"}</button>}
      </div>
      {editing && <SubjectForm initial={s} onDone={() => setEditing(false)} />}
      {s.notes && <p>{s.notes}</p>}

      <div className="tiles">
        <Tile label="Sessions" value={s.experiment_count} />
        <Tile label="Electrodes" value={s.electrodes.length} />
        <Tile label="Silent now" value={silent} hint="latest session, < 0.5 Hz" />
        <Tile label="Days tracked" value={dated.length > 1 ? daysBetween(dated[0]!, dated[dated.length - 1]!) : "–"} />
      </div>

      {s.electrodes.length > 0 && (
        <div className="card">
          <h3>Implanted arrays</h3>
          <ElectrodeMap electrodes={s.electrodes} />
        </div>
      )}

      <div className="card">
        <div className="filters">
          <h3>Sessions</h3>
          <span className="spacer" />
          <Link to={`/analytics?subject_id=${s.id}`}>Open in analytics →</Link>
        </div>
        <table className="compact">
          <thead>
            <tr>
              <th>Date</th>
              <th>Title</th>
              <th>Status</th>
            </tr>
          </thead>
          <tbody>
            {sessions.data?.data.map((e) => (
              <tr key={e.id}>
                <td>{e.performed_on ? fmtDay(e.performed_on) : "–"}</td>
                <td>
                  <Link to={`/experiments/${e.id}`}>{e.title}</Link>
                </td>
                <td>
                  <span className={`badge ${e.status}`}>{e.status}</span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}

export function Tile({ label, value, hint }: { label: string; value: string | number; hint?: string }) {
  return (
    <div className="tile">
      <span className="muted small">{label}</span>
      <strong>{typeof value === "number" ? value.toLocaleString() : value}</strong>
      {hint && <span className="muted small">{hint}</span>}
    </div>
  );
}
