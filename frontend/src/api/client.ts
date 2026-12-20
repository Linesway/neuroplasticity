import type { ApiErrorBody } from "./types";

const TOKEN_KEY = "cortex.token";

export const tokenStore = {
  get: () => localStorage.getItem(TOKEN_KEY),
  set: (t: string) => localStorage.setItem(TOKEN_KEY, t),
  clear: () => localStorage.removeItem(TOKEN_KEY),
};

/** Thrown for any non-2xx. Carries the parsed Rails error body. */
export class ApiError extends Error {
  constructor(
    public status: number,
    public body: ApiErrorBody,
  ) {
    super(body.message);
    this.name = "ApiError";
  }
}

type Query = Record<string, string | number | boolean | undefined | null>;

/** Build "?a=1&b=2", dropping undefined/null/"" values. */
export function toQueryString(query: Query = {}): string {
  const params = new URLSearchParams();
  for (const [k, v] of Object.entries(query)) {
    if (v === undefined || v === null || v === "") continue;
    params.set(k, String(v));
  }
  const s = params.toString();
  return s ? `?${s}` : "";
}

// One function every request goes through: auth header, JSON, typed errors.
export async function request<T>(
  method: "GET" | "POST" | "PATCH" | "DELETE",
  path: string,
  opts: { query?: Query; body?: unknown; fetchImpl?: typeof fetch; token?: string | null } = {},
): Promise<T> {
  const token = opts.token !== undefined ? opts.token : tokenStore.get();
  const headers: Record<string, string> = { Accept: "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (opts.body !== undefined) headers["Content-Type"] = "application/json";

  const res = await (opts.fetchImpl ?? fetch)(`/api${path}${toQueryString(opts.query)}`, {
    method,
    headers,
    body: opts.body === undefined ? undefined : JSON.stringify(opts.body),
  });

  const text = await res.text();
  const data: unknown = text ? JSON.parse(text) : null;
  if (!res.ok) {
    const body = (data as ApiErrorBody | null) ?? { error: String(res.status), message: res.statusText };
    throw new ApiError(res.status, body);
  }
  return data as T;
}

/** GET a binary response (e.g. a WAV file) with the same auth and error handling as request(). */
export async function requestBlob(path: string, opts: { query?: Query; fetchImpl?: typeof fetch; token?: string | null } = {}): Promise<Blob> {
  const token = opts.token !== undefined ? opts.token : tokenStore.get();
  const res = await (opts.fetchImpl ?? fetch)(`/api${path}${toQueryString(opts.query)}`, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
  if (!res.ok) {
    const body = ((await res.json().catch(() => null)) as ApiErrorBody | null) ?? { error: String(res.status), message: res.statusText };
    throw new ApiError(res.status, body);
  }
  return res.blob();
}

export const api = {
  blob: (path: string, query?: Query) => requestBlob(path, { query }),
  get: <T>(path: string, query?: Query) => request<T>("GET", path, { query }),
  post: <T>(path: string, body?: unknown) => request<T>("POST", path, { body }),
  patch: <T>(path: string, body?: unknown) => request<T>("PATCH", path, { body }),
};
