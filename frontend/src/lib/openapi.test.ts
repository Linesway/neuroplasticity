import { describe, expect, it } from "vitest";
import { buildPath, curl, operations, type Spec } from "./openapi";

const spec: Spec = {
  info: { title: "t" },
  components: { parameters: { Id: { name: "id", in: "path", required: true, example: 1 } } },
  paths: {
    "/recordings/{id}/window": {
      parameters: [{ $ref: "#/components/parameters/Id" }],
      get: { tags: ["Recordings"], summary: "Window", parameters: [{ name: "channel", in: "query" }] },
    },
    "/login": {
      post: { tags: ["Auth"], security: [], requestBody: { content: { "application/json": { example: { email: "a@b.c" } } } } },
    },
    "/experiments/{id}/recordings": {
      post: { tags: ["Recordings"], requestBody: { content: { "audio/wav": { schema: { type: "string", format: "binary" } } } } },
    },
  },
};

describe("openapi", () => {
  const ops = operations(spec);

  it("flattens paths and resolves shared $ref params", () => {
    const win = ops.find((o) => o.id === "get /recordings/{id}/window")!;
    expect(win.params.map((p) => `${p.in}:${p.name}`)).toEqual(["path:id", "query:channel"]);
    expect(ops.find((o) => o.path === "/login")?.public).toBe(true);
    expect(ops.find((o) => o.path === "/experiments/{id}/recordings")?.binaryBody).toEqual(["audio/wav"]);
  });

  it("builds paths, skipping empty query values", () => {
    const win = ops[0]!;
    expect(buildPath(win, { id: "7", channel: "" })).toBe("/recordings/7/window");
    expect(buildPath(win, { id: "7", channel: "3" })).toBe("/recordings/7/window?channel=3");
  });

  it("writes curl without leaking the token", () => {
    const login = ops.find((o) => o.path === "/login")!;
    expect(curl(login, "/login", '{"email": "a\'b"}')).toBe(
      "curl -X POST 'http://localhost:3000/api/login' \\\n  -H 'Content-Type: application/json' \\\n  -d '{\"email\":\"a'\\''b\"}'",
    );
    expect(curl(ops[0]!, "/recordings/1/window")).toContain("$CORTEX_TOKEN");
  });
});
