# Architecture

```
React (Vite) ──/api──► Rails API ──► PostgreSQL
                          │
                          └─► ActiveJob ──► recording processing (decode → stats → spikes)
```

One Rails app, one database, one background-job queue. Each section below covers a domain and the
decisions behind it.

## Neural recordings

```
POST raw bytes ──► Recording(status: pending) ──► ProcessRecordingJob ──► stats jsonb, status: ready
                                                                     └─► status: failed + error
GET /window ──► decode one channel ──► slice [start_s, end_s) ──► min/max decimate to N points
```

- **Format.** Interleaved little-endian int16 frames, decoded with `unpack("s<*")` and transposed per
  channel. Uploads that are not a whole number of frames are rejected at validation time.
- **Processing.** Per channel: mean, RMS, min/max, a robust noise estimate σ = median(|x|) / 0.6745,
  and spike detection as negative threshold crossings at −4.5σ with a 1 ms refractory period. The
  median-based σ keeps spikes from inflating their own threshold.
- **The job** is idempotent (re-running overwrites the same stats) and records failures on the row
  with `update_columns`, so a bad recording can still be marked failed even if it no longer validates.
- **Viewing.** The window endpoint returns a min/max envelope per pixel bucket rather than every Nth
  sample, so spikes survive any zoom level. The browser draws it on a canvas.
- **Storage.** Raw samples sit in a `bytea` column to keep the stack self-contained, and list
  endpoints never select it (`without_raw_data`). At scale they belong in object storage, with
  precomputed min/max pyramids for instant zoom.

## Telemetry

- Devices retry on flaky links, so the same reading can arrive twice. A unique index on
  `(device_id, metric, recorded_at)` plus `upsert_all(unique_by:)` makes ingest idempotent: a
  re-sent batch updates in place instead of duplicating.
- Batches are validated as a whole and rejected with per-row details before anything is written.
- Aggregation runs in SQL with `date_trunc`. The bucket size is checked against a whitelist before it
  is interpolated into the query.

## Experiments & subjects

- Validations in the models and the important invariants repeated as database constraints, so bad
  data can't arrive through a path that skips Rails.
- List endpoints filter, search (`ILIKE` with escaped wildcards) and paginate, and preload
  associations. Tests assert the query count so N+1 regressions fail CI.

## Manufacturing (ERP)

- **Bill of materials.** `BomLine` links a parent part to a child with a quantity. A recursive CTE
  (`WITH RECURSIVE`) explodes any part into leaf-level requirements in one query, and the same
  traversal rejects lines that would create a cycle.
- **Work orders** move through `draft → released → in_progress → completed`, with `cancelled` reachable
  from any open state. Illegal transitions return 409.
- **Inventory.** Completing an order consumes its direct components and adds finished stock in one
  transaction. Component rows are locked with `SELECT … FOR UPDATE` in id order, so two orders
  competing for the same parts serialize instead of overselling or deadlocking. Shortages return 422
  with the exact parts and quantities missing. A `CHECK (quantity_on_hand >= 0)` constraint backs this
  up at the database level, and a multi-threaded test proves the race is closed.

## Access & audit

- **Authentication.** `has_secure_password` for login, which returns a bearer token. Wrong password and
  unknown email give the same response.
- **Authorization** lives in one `Policy.can?(user, action, record)` function, using pattern matching:
  admins can do anything, experiment owners edit their experiments and upload recordings, engineers
  manage parts and work orders.
- **Audit log.** Every significant change writes an `AuditEvent`. Events are append-only: the model
  refuses updates. The activity feed uses keyset pagination (`WHERE id < :before`) so new events don't
  shift pages while someone scrolls.

## Frontend

- A small typed `request` wrapper throws a typed `ApiError` carrying the server's error body. TanStack Query handles
  caching, polling while a recording processes, infinite scroll for the activity feed, and optimistic
  updates on the work-order board, rolled back if the server refuses the move.
- The signal plot is a canvas: thousands of min/max segments redraw on every zoom, which would be slow
  as SVG elements. Telemetry charts are SVG with a crosshair tooltip.

## Operations

- `docker compose -f infra/docker-compose.yml up` starts Postgres, the API and the web dev server with hot reload.
- `GET /up` is the health probe for a load balancer or orchestrator.
- CI: API tests against a real Postgres service, RuboCop, Brakeman, `tsc`, Vitest, and a Vite build.
