# Cortex

Internal operations platform for a neurotech research lab. One Rails + React app that covers the
lab's day-to-day systems:

- **Neural recordings**: upload raw multichannel recordings, process them in the background (per-channel
  stats, noise estimation, spike detection) and browse them in a zoomable signal viewer.
- **Device telemetry**: idempotent bulk ingest from implanted devices and time-bucketed charts.
- **Experiments & subjects**: who is running what, on which subject, with search and filtering.
- **Manufacturing (ERP)**: parts, multi-level bills of materials, a work-order state machine, and
  inventory that can't be oversold when orders complete concurrently.
- **Access & audit**: token auth, role-based permissions, and an append-only activity log.

[![CI](https://github.com/Linesway/neuroplasticity/actions/workflows/ci.yml/badge.svg)](https://github.com/Linesway/neuroplasticity/actions/workflows/ci.yml)

## Stack

| Layer | |
|---|---|
| API | Ruby on Rails 8.1 (API-only), PostgreSQL 17, ActiveJob |
| Web | React 19, TypeScript (strict), Vite, TanStack Query, React Router |
| Tooling | Docker Compose, GitHub Actions, Minitest, Vitest, RuboCop, Brakeman |

## Quick start

Requires only Docker.

```bash
docker compose -f infra/docker-compose.yml up                                   # db + backend (:3000) + frontend (:5173)
docker compose -f infra/docker-compose.yml run --rm backend bin/rails db:seed       # demo data
```

Tip: set `COMPOSE_FILE=infra/docker-compose.yml` in your shell (PowerShell: `$env:COMPOSE_FILE = "infra/docker-compose.yml"`)
and you can drop the `-f infra/docker-compose.yml` from every command.

Open http://localhost:5173 and sign in as `ada@lab.test` (scientist), `bob@lab.test` (engineer) or
`admin@lab.test`, password `password`.

The seed loads three subjects and experiments, a synthetic 16-channel × 20 kHz recording, 48 hours of
telemetry from three devices, and an implant BOM with open work orders.

## Tests

```bash
docker compose -f infra/docker-compose.yml run --rm -e RAILS_ENV=test backend bin/rails db:prepare   # first time only
docker compose -f infra/docker-compose.yml run --rm -e RAILS_ENV=test backend bin/rails test         # API tests
cd frontend && npm install && npm test                                    # web tests
```

CI runs the API tests against Postgres, RuboCop, Brakeman, the TypeScript check, the web tests and a
production build on every push.

## API

All endpoints are under `/api` and take `Authorization: Bearer <token>` (from `POST /api/login`).
Errors share one shape: `{ "error": "...", "message": "...", "details": {...} }`.

| Area | Endpoints |
|---|---|
| Auth | `POST /login`, `GET /me` |
| Lab | `GET/POST /subjects`, `GET/POST/PATCH /experiments` (filter, search, paginate) |
| Recordings | `POST /experiments/:id/recordings` (raw `application/octet-stream`, returns 202), `GET /recordings/:id`, `GET /recordings/:id/window?channel=&start_s=&end_s=&points=` |
| Telemetry | `POST /telemetry` (batch upsert), `GET /telemetry/aggregate?bucket=minute\|hour\|day`, `GET /telemetry/series` |
| ERP | `GET/POST /parts`, `GET /parts/:id/requirements?quantity=`, `GET/POST /work_orders`, `POST /work_orders/:id/transition` |
| Audit | `GET /activity?before=&limit=` (keyset pagination) |
| Health | `GET /up` |

Uploading a recording:

```bash
TOKEN=$(curl -s -X POST localhost:3000/api/login -H 'Content-Type: application/json' \
  -d '{"email":"ada@lab.test","password":"password"}' | jq -r .token)

curl -X POST "localhost:3000/api/experiments/1/recordings?channel_count=16&sample_rate_hz=20000" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/octet-stream" --data-binary @rec.bin
```

Recordings are interleaved little-endian int16 frames (`ch0 ch1 … chN-1`, repeated).

## Layout

```
backend/   Rails API: models, controllers, policies, services/neural (decode, stats, downsample), jobs
frontend/  React app: typed API client, canvas signal plot, SVG telemetry charts
docs/      architecture.md: design decisions and trade-offs
infra/     docker-compose.yml for local dev
```

See [docs/architecture.md](docs/architecture.md) for how the pieces fit together and why.
