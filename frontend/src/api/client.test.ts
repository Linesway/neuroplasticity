import { describe, expect, it } from "vitest";
import { ApiError, request, requestBlob, toQueryString } from "./client";

// A fake fetch that records the call and returns a canned response.
function fakeFetch(status: number, body: unknown) {
  const calls: { url: string; init: RequestInit }[] = [];
  const impl = (async (url: string, init: RequestInit) => {
    calls.push({ url, init });
    return new Response(body === undefined ? null : JSON.stringify(body), { status });
  }) as unknown as typeof fetch;
  return { impl, calls };
}

describe("toQueryString", () => {
  it("drops empty values", () => {
    expect(toQueryString({ a: 1, b: undefined, c: "", d: null, e: "x y" })).toBe("?a=1&e=x+y");
  });
  it("returns empty string for no params", () => {
    expect(toQueryString({})).toBe("");
  });
});

describe("request", () => {
  it("prefixes /api, sends bearer token and JSON body", async () => {
    const f = fakeFetch(201, { id: 7 });
    const out = await request<{ id: number }>("POST", "/things", { body: { a: 1 }, fetchImpl: f.impl, token: "tok" });
    expect(out.id).toBe(7);
    const { url, init } = f.calls[0]!;
    expect(url).toBe("/api/things");
    expect((init.headers as Record<string, string>).Authorization).toBe("Bearer tok");
    expect((init.headers as Record<string, string>)["Content-Type"]).toBe("application/json");
    expect(init.body).toBe('{"a":1}');
  });

  it("omits auth header with no token", async () => {
    const f = fakeFetch(200, []);
    await request("GET", "/x", { fetchImpl: f.impl, token: null });
    expect((f.calls[0]!.init.headers as Record<string, string>).Authorization).toBeUndefined();
  });

  it("throws ApiError carrying the Rails error body", async () => {
    const f = fakeFetch(422, { error: "unprocessable_entity", message: "validation failed", details: { title: ["Title can't be blank"] } });
    const err = await request("POST", "/x", { body: {}, fetchImpl: f.impl, token: null }).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ApiError);
    expect((err as ApiError).status).toBe(422);
    expect((err as ApiError).message).toBe("validation failed");
    expect((err as ApiError).body.details).toEqual({ title: ["Title can't be blank"] });
  });

  it("handles empty response bodies", async () => {
    const f = fakeFetch(204, undefined);
    expect(await request("POST", "/x", { fetchImpl: f.impl, token: null })).toBeNull();
  });
});

describe("requestBlob", () => {
  it("returns the response body as a Blob", async () => {
    const fake = (async () => new Response(new Uint8Array([82, 73, 70, 70]), { status: 200 })) as typeof fetch;
    const blob = await requestBlob("/recordings/1/audio", { query: { channel: 2 }, fetchImpl: fake, token: "t" });
    expect(new Uint8Array(await blob.arrayBuffer())).toEqual(new Uint8Array([82, 73, 70, 70]));
  });

  it("throws ApiError with the Rails error body on failure", async () => {
    const fake = (async () => new Response(JSON.stringify({ error: "conflict", message: "recording is pending, not ready" }), { status: 409 })) as typeof fetch;
    await expect(requestBlob("/recordings/1/audio", { fetchImpl: fake, token: null })).rejects.toMatchObject({ status: 409, message: "recording is pending, not ready" });
  });
});
