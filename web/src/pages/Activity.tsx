import { useInfiniteQuery } from "@tanstack/react-query";
import { api } from "../api/client";
import type { ActivityPage } from "../api/types";

/** Cursor pagination on the client: useInfiniteQuery feeds next_cursor back as `before`. */
export function Activity() {
  const q = useInfiniteQuery({
    queryKey: ["activity"],
    queryFn: ({ pageParam }) => api.get<ActivityPage>("/activity", { limit: 20, before: pageParam ?? undefined }),
    initialPageParam: null as number | null,
    getNextPageParam: (last) => last.next_cursor,
    refetchInterval: 10_000,
  });
  const events = q.data?.pages.flatMap((p) => p.data) ?? [];

  return (
    <section>
      <h2>Activity</h2>
      {events.length === 0 && <p className="muted">Nothing yet. Transition a work order or edit an experiment.</p>}
      <ul className="feed">
        {events.map((e) => (
          <li key={e.id}>
            <span className="muted small">{new Date(e.created_at).toLocaleString()}</span> <strong>{e.actor?.name ?? "system"}</strong>{" "}
            <code>{e.action}</code> on {e.target_type} #{e.target_id}
            {Object.keys(e.data).length > 0 && <span className="muted small"> {JSON.stringify(e.data)}</span>}
          </li>
        ))}
      </ul>
      {q.hasNextPage && (
        <button onClick={() => q.fetchNextPage()} disabled={q.isFetchingNextPage}>
          {q.isFetchingNextPage ? "Loading…" : "Load older"}
        </button>
      )}
    </section>
  );
}
