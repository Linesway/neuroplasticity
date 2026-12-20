import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api } from "../api/client";
import type { Part, Requirements } from "../api/types";

export function Parts() {
  const { data: parts } = useQuery({ queryKey: ["parts"], queryFn: () => api.get<Part[]>("/parts") });
  const assemblies = parts?.filter((p) => p.components.length > 0) ?? [];
  const [partId, setPartId] = useState<number | null>(null);
  const [qty, setQty] = useState(10);
  const selected = partId ?? assemblies[0]?.id ?? null;

  const req = useQuery({
    queryKey: ["requirements", selected, qty],
    enabled: selected !== null && qty > 0,
    queryFn: () => api.get<Requirements>(`/parts/${selected}/requirements`, { quantity: qty }),
  });

  return (
    <section>
      <h2>Parts &amp; bill of materials</h2>
      <div className="card">
        <h3>Can we build it?</h3>
        <div className="filters">
          Build
          <input type="number" min={1} value={qty} onChange={(e) => setQty(Math.max(1, +e.target.value))} style={{ width: 80 }} />
          ×
          <select value={selected ?? ""} onChange={(e) => setPartId(+e.target.value)}>
            {assemblies.map((p) => (
              <option key={p.id} value={p.id}>
                {p.sku}
              </option>
            ))}
          </select>
          <span className="muted small">exploded to raw parts via one recursive SQL query</span>
        </div>
        {req.data && (
          <table className="compact">
            <thead>
              <tr>
                <th>Raw part</th>
                <th>Needed</th>
                <th>On hand</th>
                <th>Short</th>
              </tr>
            </thead>
            <tbody>
              {req.data.requirements.map((r) => (
                <tr key={r.part_id}>
                  <td>
                    {r.sku} <span className="muted">{r.name}</span>
                  </td>
                  <td>{r.needed.toLocaleString()}</td>
                  <td>{r.on_hand.toLocaleString()}</td>
                  <td>{r.short > 0 ? <span className="badge failed">⚠ {r.short.toLocaleString()}</span> : <span className="badge ready">✓ ok</span>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
      <table>
        <thead>
          <tr>
            <th>SKU</th>
            <th>Name</th>
            <th>On hand</th>
            <th>Built from</th>
          </tr>
        </thead>
        <tbody>
          {parts?.map((p) => (
            <tr key={p.id}>
              <td>{p.sku}</td>
              <td>{p.name}</td>
              <td>{p.quantity_on_hand.toLocaleString()}</td>
              <td className="muted">{p.components.map((c) => `${c.quantity}× ${c.sku}`).join(", ") || "-"}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </section>
  );
}
