import { useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { api } from "../api/client";
import type { Experiment, Paginated } from "../api/types";
import { useDebounced } from "../lib/useDebounced";

export function Experiments() {
  const [q, setQ] = useState("");
  const [status, setStatus] = useState("");
  const [mine, setMine] = useState(false);
  const [page, setPage] = useState(1);
  const debouncedQ = useDebounced(q, 250); // don't fire a request per keystroke

  // The query key includes every input, so each filter combo is cached separately.
  const { data, isFetching, error } = useQuery({
    queryKey: ["experiments", { q: debouncedQ, status, mine, page }],
    queryFn: () => api.get<Paginated<Experiment>>("/experiments", { q: debouncedQ, status, mine: mine ? 1 : undefined, page, per_page: 10 }),
    placeholderData: keepPreviousData, // keep old rows on screen while the next page loads
  });

  const pages = data ? Math.max(1, Math.ceil(data.meta.total / data.meta.per_page)) : 1;

  return (
    <section>
      <h2>Experiments {isFetching && <span className="muted small">refreshing…</span>}</h2>
      <div className="filters">
        <input placeholder="Search titles…" value={q} onChange={(e) => (setQ(e.target.value), setPage(1))} />
        <select value={status} onChange={(e) => (setStatus(e.target.value), setPage(1))}>
          <option value="">Any status</option>
          {["planned", "running", "completed", "aborted"].map((s) => (
            <option key={s}>{s}</option>
          ))}
        </select>
        <label className="inline">
          <input type="checkbox" checked={mine} onChange={(e) => (setMine(e.target.checked), setPage(1))} /> Mine only
        </label>
      </div>
      {error && <p className="error">{error.message}</p>}
      <table>
        <thead>
          <tr>
            <th>Title</th>
            <th>Subject</th>
            <th>Owner</th>
            <th>Status</th>
            <th>Created</th>
          </tr>
        </thead>
        <tbody>
          {data?.data.map((e) => (
            <tr key={e.id}>
              <td>
                <Link to={`/experiments/${e.id}`}>{e.title}</Link>
              </td>
              <td>
                {e.subject.name} <span className="muted">({e.subject.species})</span>
              </td>
              <td>{e.owner.name}</td>
              <td>
                <span className={`badge ${e.status}`}>{e.status}</span>
              </td>
              <td className="muted">{new Date(e.created_at).toLocaleDateString()}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <div className="pager">
        <button disabled={page <= 1} onClick={() => setPage(page - 1)}>
          ← Prev
        </button>
        <span className="muted">
          Page {page} of {pages} · {data?.meta.total ?? 0} total
        </span>
        <button disabled={page >= pages} onClick={() => setPage(page + 1)}>
          Next →
        </button>
      </div>
    </section>
  );
}
