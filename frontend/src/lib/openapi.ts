// Just enough OpenAPI 3.1 to drive the API explorer: flatten paths into operations,
// resolve local $refs, and build URLs and curl commands. Pure, so it's unit tested.

export interface Param {
  name: string;
  in: "path" | "query";
  required?: boolean;
  description?: string;
  example?: unknown;
  schema?: { type?: string; enum?: string[]; default?: unknown };
}

export interface Operation {
  id: string;
  method: string;
  path: string;
  tag: string;
  summary: string;
  params: Param[];
  bodyExample?: unknown;
  binaryBody?: string[]; // content types, when the body is a file
  public: boolean;
}

type Json = Record<string, unknown>;
export interface Spec {
  info: { title: string; description?: string };
  paths: Record<string, Json>;
  components?: Json;
}

const METHODS = ["get", "post", "patch", "put", "delete"];

function resolve<T>(spec: Spec, node: unknown): T {
  const ref = (node as { $ref?: string } | null)?.$ref;
  if (!ref) return node as T;
  return ref
    .replace(/^#\//, "")
    .split("/")
    .reduce<unknown>((acc, key) => (acc as Json | undefined)?.[key], spec) as T;
}

export function operations(spec: Spec): Operation[] {
  const ops: Operation[] = [];
  for (const [path, item] of Object.entries(spec.paths)) {
    const shared = ((item.parameters as unknown[]) ?? []).map((p) => resolve<Param>(spec, p));
    for (const method of METHODS) {
      const op = item[method] as Json | undefined;
      if (!op) continue;
      const own = ((op.parameters as unknown[]) ?? []).map((p) => resolve<Param>(spec, p));
      const content = ((op.requestBody as Json | undefined)?.content ?? {}) as Record<string, Json>;
      const binary = Object.entries(content)
        .filter(([, c]) => (c.schema as Json | undefined)?.format === "binary")
        .map(([type]) => type);
      ops.push({
        id: `${method} ${path}`,
        method: method.toUpperCase(),
        path,
        tag: ((op.tags as string[]) ?? ["Other"])[0]!,
        summary: (op.summary as string) ?? "",
        params: [...shared, ...own],
        bodyExample: content["application/json"]?.example,
        binaryBody: binary.length ? binary : undefined,
        public: Array.isArray(op.security) && op.security.length === 0,
      });
    }
  }
  return ops;
}

/** Fill {path} params and append non-empty query params. */
export function buildPath(op: Operation, values: Record<string, string>): string {
  let path = op.path;
  const query = new URLSearchParams();
  for (const p of op.params) {
    const v = values[p.name] ?? "";
    if (p.in === "path") path = path.replace(`{${p.name}}`, encodeURIComponent(v));
    else if (v !== "") query.set(p.name, v);
  }
  const qs = query.toString();
  return qs ? `${path}?${qs}` : path;
}

const shellQuote = (s: string) => `'${s.replace(/'/g, `'\\''`)}'`;

export function curl(op: Operation, path: string, body?: string, origin = "http://localhost:3000"): string {
  const parts = [`curl -X ${op.method} ${shellQuote(`${origin}/api${path}`)}`];
  if (!op.public) parts.push(`-H "Authorization: Bearer $CORTEX_TOKEN"`);
  if (op.binaryBody) parts.push(`-H 'Content-Type: ${op.binaryBody[0]}' --data-binary @recording.${op.binaryBody[0]!.includes("wav") ? "wav" : "bin"}`);
  else if (body?.trim()) parts.push(`-H 'Content-Type: application/json'`, `-d ${shellQuote(JSON.stringify(JSON.parse(body)))}`);
  return parts.join(" \\\n  ");
}
