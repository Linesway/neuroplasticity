import { useEffect, useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { tokenStore } from "../api/client";
import { buildPath, curl, operations, type Operation, type Spec } from "../lib/openapi";

interface Result {
  status: number;
  ms: number;
  bytes: number;
  type: string;
  json?: unknown;
  text?: string;
  audioUrl?: string;
}

/** Interactive docs generated from GET /api/openapi.json: pick an endpoint, fill params, send it as yourself. */
export function ApiExplorer() {
  const spec = useQuery({
    queryKey: ["openapi"],
    queryFn: async () => (await fetch("/api/openapi.json")).json() as Promise<Spec>,
    staleTime: Infinity,
  });
  const ops = useMemo(() => (spec.data ? operations(spec.data) : []), [spec.data]);
  const [filter, setFilter] = useState("");
  const [selectedId, setSelectedId] = useState("get /analytics/stability");
  const op = ops.find((o) => o.id === selectedId) ?? ops[0];
  const shown = ops.filter((o) => `${o.method} ${o.path} ${o.summary} ${o.tag}`.toLowerCase().includes(filter.toLowerCase()));
  const tags = [...new Set(shown.map((o) => o.tag))];

  if (spec.error) return <p className="error">{String(spec.error)}</p>;
  if (!spec.data || !op) return <p>Loading…</p>;

  return (
    <section>
      <div className="filters">
        <h2>API explorer</h2>
        <span className="muted">
          {ops.length} endpoints · generated from{" "}
          <a href="/api/openapi.json" target="_blank" rel="noreferrer">
            /api/openapi.json
          </a>
        </span>
      </div>
      <div className="explorer">
        <aside>
          <input placeholder="Filter endpoints…" value={filter} onChange={(e) => setFilter(e.target.value)} />
          {tags.map((tag) => (
            <div key={tag}>
              <h4>{tag}</h4>
              {shown
                .filter((o) => o.tag === tag)
                .map((o) => (
                  <button key={o.id} className={`endpoint${o.id === op.id ? " on" : ""}`} onClick={() => setSelectedId(o.id)} title={o.summary}>
                    <span className={`method ${o.method.toLowerCase()}`}>{o.method}</span> {o.path}
                  </button>
                ))}
            </div>
          ))}
        </aside>
        <OperationPanel key={op.id} op={op} />
      </div>
    </section>
  );
}

function OperationPanel({ op }: { op: Operation }) {
  const [values, setValues] = useState<Record<string, string>>(() =>
    Object.fromEntries(op.params.map((p) => [p.name, p.example !== undefined ? String(p.example) : ""])),
  );
  const [body, setBody] = useState(op.bodyExample !== undefined ? JSON.stringify(op.bodyExample, null, 2) : "");
  const [file, setFile] = useState<File | null>(null);
  const [result, setResult] = useState<Result | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const path = buildPath(op, values);
  const missing = op.params.filter((p) => p.required && !values[p.name]).map((p) => p.name);

  useEffect(() => () => (result?.audioUrl ? URL.revokeObjectURL(result.audioUrl) : undefined), [result]);

  const send = async () => {
    setBusy(true);
    setError(null);
    try {
      const headers: Record<string, string> = { Accept: "application/json, audio/wav" };
      const token = tokenStore.get();
      if (token && !op.public) headers.Authorization = `Bearer ${token}`;
      let payload: BodyInit | undefined;
      if (op.binaryBody && file) {
        headers["Content-Type"] = file.name.toLowerCase().endsWith(".wav") ? "audio/wav" : "application/octet-stream";
        payload = file;
      } else if (body.trim() && op.method !== "GET") {
        JSON.parse(body); // fail here with a readable message instead of a 400 from Rails
        headers["Content-Type"] = "application/json";
        payload = body;
      }
      const t0 = performance.now();
      const res = await fetch(`/api${path}`, { method: op.method, headers, body: payload });
      const blob = await res.blob();
      const ms = Math.round(performance.now() - t0);
      const type = res.headers.get("content-type") ?? "";
      const r: Result = { status: res.status, ms, bytes: blob.size, type };
      if (type.includes("json")) r.json = JSON.parse(await blob.text());
      else if (type.includes("audio")) r.audioUrl = URL.createObjectURL(blob);
      else r.text = (await blob.text()).slice(0, 5000);
      setResult(r);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="card op">
      <h3>
        <span className={`method ${op.method.toLowerCase()}`}>{op.method}</span> /api{op.path}
      </h3>
      <p>{op.summary}</p>
      {op.public && <p className="muted small">Public: no token needed.</p>}

      {op.params.length > 0 && (
        <table className="compact params">
          <tbody>
            {op.params.map((p) => (
              <tr key={`${p.in}-${p.name}`}>
                <td>
                  <code>{p.name}</code> {p.required && <span className="error">*</span>}
                  <div className="muted small">{p.in}</div>
                </td>
                <td>
                  {p.schema?.enum ? (
                    <select value={values[p.name] ?? ""} onChange={(e) => setValues({ ...values, [p.name]: e.target.value })}>
                      <option value="">–</option>
                      {p.schema.enum.map((v) => (
                        <option key={v}>{v}</option>
                      ))}
                    </select>
                  ) : (
                    <input
                      value={values[p.name] ?? ""}
                      placeholder={p.schema?.default !== undefined ? `default ${String(p.schema.default)}` : p.schema?.type}
                      onChange={(e) => setValues({ ...values, [p.name]: e.target.value })}
                    />
                  )}
                </td>
                <td className="muted small">{p.description}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}

      {op.binaryBody ? (
        <label className="inline">
          Body file ({op.binaryBody.join(" or ")}) <input type="file" onChange={(e) => setFile(e.target.files?.[0] ?? null)} />
        </label>
      ) : (
        op.method !== "GET" && (
          <label className="stack">
            JSON body
            <textarea className="code" rows={Math.min(12, body.split("\n").length + 1)} value={body} onChange={(e) => setBody(e.target.value)} />
          </label>
        )
      )}

      <div className="filters">
        <button className="primary" onClick={send} disabled={busy || missing.length > 0}>
          {busy ? "Sending…" : "Send request"}
        </button>
        {missing.length > 0 && <span className="muted small">fill in {missing.join(", ")}</span>}
        {op.method !== "GET" && <span className="muted small">This really changes data, as you.</span>}
      </div>

      <details>
        <summary>curl</summary>
        <pre className="code">{safeCurl(op, path, body)}</pre>
        <p className="muted small">
          Set <code>CORTEX_TOKEN</code> first: <code>export CORTEX_TOKEN=$(curl -s localhost:3000/api/login -H 'Content-Type: application/json' -d '{"{"}"email":"ada@lab.test","password":"password"{"}"}' | jq -r .token)</code>
        </p>
      </details>

      {error && <p className="error">{error}</p>}
      {result && (
        <div className="response">
          <div className="filters">
            <span className={`status s${String(result.status)[0]}`}>{result.status}</span>
            <span className="muted">
              {result.ms} ms · {result.bytes.toLocaleString()} bytes · {result.type.split(";")[0]}
            </span>
          </div>
          {result.audioUrl && <audio controls src={result.audioUrl} />}
          {result.json !== undefined && <pre className="code">{JSON.stringify(result.json, null, 2)}</pre>}
          {result.text && <pre className="code">{result.text}</pre>}
        </div>
      )}
    </div>
  );
}

function safeCurl(op: Operation, path: string, body: string) {
  try {
    return curl(op, path, body);
  } catch {
    return "(fix the JSON body to see the curl command)";
  }
}
