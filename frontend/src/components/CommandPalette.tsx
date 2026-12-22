import { useEffect, useRef, useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useNavigate } from "react-router-dom";
import { api } from "../api/client";
import type { SearchHit, SearchResponse } from "../api/types";
import { useDebounced } from "../lib/useDebounced";

const ICON: Record<SearchHit["type"], string> = { subject: "🐒", experiment: "🧪", recording: "〰", part: "⚙", work_order: "🛠" };
const PAGES = [
  ["Analytics", "/analytics"],
  ["Subjects", "/subjects"],
  ["Experiments", "/experiments"],
  ["API explorer", "/developers"],
  ["Telemetry", "/telemetry"],
  ["Work orders", "/work-orders"],
  ["Parts & BOM", "/parts"],
  ["Activity", "/activity"],
] as const;

/** Ctrl+K / ⌘K global search. Arrow keys move, Enter opens, Esc closes. */
export function CommandPalette({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [q, setQ] = useState("");
  const [active, setActive] = useState(0);
  const input = useRef<HTMLInputElement>(null);
  const navigate = useNavigate();
  const debounced = useDebounced(q.trim(), 150);

  const { data, isFetching } = useQuery({
    queryKey: ["search", debounced],
    queryFn: () => api.get<SearchResponse>("/search", { q: debounced }),
    enabled: open && debounced.length > 0,
    placeholderData: keepPreviousData,
  });

  const pages = PAGES.filter(([name]) => name.toLowerCase().includes(q.trim().toLowerCase())).map(
    ([name, path]): SearchHit => ({ type: "experiment", id: -1, title: name, subtitle: "Go to page", path }),
  );
  const hits = [...(debounced ? (data?.results ?? []) : []), ...(q.trim() ? pages : pages.slice(0, 4))];

  useEffect(() => {
    if (open) {
      setQ("");
      setActive(0);
      setTimeout(() => input.current?.focus(), 0);
    }
  }, [open]);
  useEffect(() => setActive(0), [debounced]);

  if (!open) return null;

  const go = (hit: SearchHit | undefined) => {
    if (!hit) return;
    onClose();
    navigate(hit.path);
  };

  return (
    <div className="palette-backdrop" onMouseDown={onClose}>
      <div className="palette" role="dialog" aria-label="Search" onMouseDown={(e) => e.stopPropagation()}>
        <input
          ref={input}
          value={q}
          placeholder="Search subjects, sessions (try 2021), recordings (#12), parts…"
          onChange={(e) => setQ(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === "Escape") onClose();
            else if (e.key === "ArrowDown") (e.preventDefault(), setActive((a) => Math.min(a + 1, hits.length - 1)));
            else if (e.key === "ArrowUp") (e.preventDefault(), setActive((a) => Math.max(a - 1, 0)));
            else if (e.key === "Enter") go(hits[active]);
          }}
        />
        <ul>
          {hits.map((h, i) => (
            <li key={`${h.type}-${h.id}-${h.path}-${h.title}`} className={i === active ? "active" : ""} onMouseEnter={() => setActive(i)} onClick={() => go(h)}>
              <span className="icon">{h.id === -1 ? "↪" : ICON[h.type]}</span>
              <span className="title">{h.title}</span>
              <span className="muted small">{h.subtitle}</span>
            </li>
          ))}
          {debounced && data && data.results.length === 0 && !isFetching && <li className="muted">No matches for “{debounced}”</li>}
        </ul>
        <footer className="muted small">
          ↑↓ to move · Enter to open · Esc to close {data && debounced && <>· {data.results.length} results in {data.took_ms} ms</>}
        </footer>
      </div>
    </div>
  );
}
