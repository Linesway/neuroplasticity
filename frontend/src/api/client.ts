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

/**
 * POST a file as the raw request body, reporting upload progress (fetch can't, XHR can).
 * Same auth and error shape as request().
 */
export function upload<T>(path: string, file: Blob, opts: { query?: Query; onProgress?: (fraction: number) => void } = {}): Promise<T> {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    xhr.open("POST", `/api${path}${toQueryString(opts.query)}`);
    const token = tokenStore.get();
    if (token) xhr.setRequestHeader("Authorization", `Bearer ${token}`);
    xhr.setRequestHeader("Content-Type", file.type || "application/octet-stream");
    xhr.upload.onprogress = (e) => e.lengthComputable && opts.onProgress?.(e.loaded / e.total);
    xhr.onerror = () => reject(new ApiError(0, { error: "network", message: "upload failed: network error" }));
    xhr.onload = () => {
      const data: unknown = xhr.responseText ? JSON.parse(xhr.responseText) : null;
      if (xhr.status >= 200 && xhr.status < 300) resolve(data as T);
      else reject(new ApiError(xhr.status, (data as ApiErrorBody | null) ?? { error: String(xhr.status), message: xhr.statusText }));
    };
    xhr.send(file);
  });
}

export const api = {
  blob: (path: string, query?: Query) => requestBlob(path, { query }),
  get: <T>(path: string, query?: Query) => request<T>("GET", path, { query }),
  post: <T>(path: string, body?: unknown) => request<T>("POST", path, { body }),
  patch: <T>(path: string, body?: unknown) => request<T>("PATCH", path, { body }),
};
