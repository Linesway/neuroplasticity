import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate } from "react-router-dom";
import { api } from "../api/client";
import type { SubjectListItem } from "../api/types";
import { SubjectForm } from "../components/Forms";
import { fmtDay } from "../lib/dates";

export function Subjects() {
  const { data, error } = useQuery({ queryKey: ["subjects"], queryFn: () => api.get<SubjectListItem[]>("/subjects") });
  const [creating, setCreating] = useState(false);
  const navigate = useNavigate();

  return (
    <section>
      <div className="filters">
        <h2>Subjects</h2>
        <span className="spacer" />
        <button className="primary" onClick={() => setCreating(!creating)}>
          {creating ? "Cancel" : "+ New subject"}
        </button>
      </div>
      {creating && <SubjectForm onDone={(s) => navigate(`/subjects/${s.id}`)} />}
      {error && <p className="error">{error.message}</p>}
      <table>
        <thead>
          <tr>
            <th>Name</th>
            <th>Species</th>
            <th>Electrodes</th>
            <th>Sessions</th>
            <th>Recorded between</th>
            <th>Source</th>
          </tr>
        </thead>
        <tbody>
          {data?.map((s) => (
            <tr key={s.id}>
              <td>
                <Link to={`/subjects/${s.id}`}>{s.name}</Link>
              </td>
              <td>
                {s.species} {s.sex && <span className="muted">· {s.sex}</span>}
              </td>
              <td>{s.electrode_count}</td>
              <td>
                <Link to={`/experiments?subject_id=${s.id}`}>{s.experiment_count}</Link>
              </td>
              <td className="muted">{s.first_session ? `${fmtDay(s.first_session)} – ${fmtDay(s.last_session!)}` : "–"}</td>
              <td className="muted small">{s.external_id ?? "entered by hand"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </section>
  );
}
