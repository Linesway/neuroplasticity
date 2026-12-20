import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import type { User, WorkOrder, WorkOrderStatus } from "../api/types";

const COLUMNS: WorkOrderStatus[] = ["draft", "released", "in_progress", "completed", "cancelled"];

export function WorkOrders({ me }: { me: User }) {
  const qc = useQueryClient();
  const [error, setError] = useState<{ id: number; message: string; details?: unknown } | null>(null);
  const { data } = useQuery({ queryKey: ["work_orders"], queryFn: () => api.get<WorkOrder[]>("/work_orders") });
  const canOperate = me.role !== "scientist";

  // Optimistic update. Move the card immediately, roll back on error.
  const transition = useMutation({
    mutationFn: ({ id, to }: { id: number; to: WorkOrderStatus }) => api.post<WorkOrder>(`/work_orders/${id}/transition`, { to }),
    onMutate: async ({ id, to }) => {
      setError(null);
      await qc.cancelQueries({ queryKey: ["work_orders"] });
      const previous = qc.getQueryData<WorkOrder[]>(["work_orders"]);
      qc.setQueryData<WorkOrder[]>(["work_orders"], (old) => old?.map((o) => (o.id === id ? { ...o, status: to, allowed_transitions: [] } : o)));
      return { previous };
    },
    onError: (err, { id }, ctx) => {
      qc.setQueryData(["work_orders"], ctx?.previous); // roll back
      setError({ id, message: err.message, details: err instanceof ApiError ? err.body.details : undefined });
    },
    onSettled: () => {
      qc.invalidateQueries({ queryKey: ["work_orders"] });
      qc.invalidateQueries({ queryKey: ["parts"] }); // completing changes stock
    },
  });

  return (
    <section>
      <h2>Work orders</h2>
      {!canOperate && <p className="muted">You're a scientist: read-only. Log in as bob@lab.test to operate.</p>}
      {error && (
        <div className="error card">
          WO #{error.id}: {error.message}
          {Array.isArray(error.details) && (
            <ul>
              {(error.details as { sku: string; needed: number; on_hand: number }[]).map((s) => (
                <li key={s.sku}>
                  {s.sku}: need {s.needed}, have {s.on_hand}
                </li>
              ))}
            </ul>
          )}
        </div>
      )}
      <div className="board">
        {COLUMNS.map((col) => (
          <div key={col} className="column">
            <h4>
              {col.replace("_", " ")} <span className="muted">{data?.filter((o) => o.status === col).length ?? 0}</span>
            </h4>
            {data
              ?.filter((o) => o.status === col)
              .map((o) => (
                <div key={o.id} className="card wo">
                  <strong>
                    #{o.id} · {o.quantity} × {o.part.sku}
                  </strong>
                  <div className="muted small">{o.part.name}</div>
                  <div className="muted small">{o.assignee ? `→ ${o.assignee.name}` : "unassigned"}</div>
                  {canOperate && (
                    <div className="actions">
                      {o.allowed_transitions.map((to) => (
                        <button key={to} className={to === "cancelled" ? "ghost" : ""} disabled={transition.isPending} onClick={() => transition.mutate({ id: o.id, to })}>
                          {to.replace("_", " ")}
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              ))}
          </div>
        ))}
      </div>
    </section>
  );
}
