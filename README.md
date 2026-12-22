# Cortex

Internal operations platform for a neurotech research lab. One Rails + React app that covers the
lab's day-to-day systems, loaded with **real implant data**: 40 sessions of a macaque's 96-channel
motor-cortex implant recorded over 3.5 years ([DANDI 001201 "LINK"](https://dandiarchive.org/dandiset/001201),
Chestek Lab, CC-BY-4.0).

- **Analytics**: electrode health across years (active channels, firing rate, spiking band power,
  impedance, task speed) and a sessions × channels heatmap, all aggregated in Postgres.
- **Neural recordings**: drag-and-drop upload (`.wav` or raw int16) with background processing, a zoomable
  signal viewer for every channel, and **Listen**: spikes played as clicks, like a rig's speaker.
- **Subjects**: each implanted array drawn as its physical electrode grid, coloured by firing rate or impedance.
- **Global search** (Ctrl K) across subjects, sessions, recordings, parts and work orders, backed by trigram indexes.
- **API explorer**: interactive docs generated from the OpenAPI spec, with live requests and curl.
- **Device telemetry**: idempotent bulk ingest from implanted devices and time-bucketed charts.
- **Experiments & subjects**: create and edit, with trials, provenance and per-user permissions.
- **Manufacturing (ERP)**: parts, multi-level bills of materials, a work-order state machine, and
  inventory that can't be oversold when orders complete concurrently.
- **Access & audit**: token auth, role-based permissions, and an append-only activity log.

[![CI](https://github.com/Linesway/neuroplasticity/actions/workflows/ci.yml/badge.svg)](https://github.com/Linesway/neuroplasticity/actions/workflows/ci.yml)

## Stack

| Layer | |
|---|---|
| API | Ruby on Rails 8.1 (API-only), PostgreSQL 17, ActiveJob |
| Web | React 19, TypeScript (strict), Vite, TanStack Query, React Router |
| Data | Python (h5py) importer for NWB files from the DANDI archive |
| Tooling | Docker Compose, GitHub Actions, Minitest, Vitest, RuboCop, Brakeman |

## Quick start

Requires only Docker.

```bash
docker compose -f infra/docker-compose.yml up                                   # db + backend (:3000) + frontend (:5173)
docker compose -f infra/docker-compose.yml exec backend bin/rails db:seed       # users, telemetry, ERP (+ real sessions if imported)
```

Real neural data (about 1.6 GB to download, 380 MB kept; needs [uv](https://docs.astral.sh/uv/)):

```bash
cd tools/link_import
uv run link_import.py fetch --count 40 --cache ../../data/cache          # 40 sessions spread over 3.5 years
uv run link_import.py extract ../../data/cache --out ../../data/link --delete
cd ../..
docker compose -f infra/docker-compose.yml exec backend bin/rails link:import   # ~5 s per session; safe to re-run
```

Tip: set `COMPOSE_FILE=infra/docker-compose.yml` in your shell (PowerShell: `$env:COMPOSE_FILE = "infra/docker-compose.yml"`)
and you can drop the `-f infra/docker-compose.yml` from every command.

Open http://localhost:5173 and sign in as `ada@lab.test` (scientist), `bob@lab.test` (engineer) or
`admin@lab.test`, password `password`.

The seed loads the real sessions found in `data/link` (see [data/README.md](data/README.md)), plus 48 hours of
demo telemetry from three devices and an implant BOM with open work orders. Telemetry and ERP are generated:
there is no public equivalent.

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
The full contract is [backend/config/openapi.yml](backend/config/openapi.yml), served at `/api/openapi.json` and
browsable at http://localhost:5173/developers. A test fails if any route is missing from it.

| Area | Endpoints |
|---|---|
| Auth | `POST /login`, `GET /me` |
| Search | `GET /search?q=` |
| Lab | `GET/POST/PATCH /subjects`, `GET/POST/PATCH /experiments` (filter, search, paginate), `GET /experiments/:id/trials` |
| Recordings | `POST /experiments/:id/recordings` (`.wav` or raw int16, returns 202), `GET /recordings/:id`, `GET /recordings/:id/window`, `GET /recordings/:id/audio` |
| Analytics | `GET /analytics/overview`, `/stability`, `/heatmap?metric=`, `/behavior` |
| Telemetry | `POST /telemetry` (batch upsert), `GET /telemetry/aggregate?bucket=minute\|hour\|day`, `GET /telemetry/series` |
| ERP | `GET/POST /parts`, `GET /parts/:id/requirements?quantity=`, `GET/POST /work_orders`, `POST /work_orders/:id/transition` |
| Audit | `GET /activity?before=&limit=` (keyset pagination) |
| Health | `GET /up` |

Uploading a recording:

```bash
TOKEN=$(curl -s -X POST localhost:3000/api/login -H 'Content-Type: application/json' \
  -d '{"email":"ada@lab.test","password":"password"}' | jq -r .token)

curl -X POST "localhost:3000/api/experiments/1/recordings" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: audio/wav" --data-binary @rec.wav
```

A `.wav` (16-bit PCM) carries its own channel count and rate. Raw uploads are interleaved little-endian int16
frames (`ch0 ch1 … chN-1`, repeated) with `?channel_count=&sample_rate_hz=`.

## Layout

```
backend/   Rails API: models, controllers, policies, services/neural (decode, stats, sonify),
           services/datasets (importer), jobs, config/openapi.yml
frontend/  React app: typed API client, canvas signal plot and heatmap, SVG charts, command palette
tools/     link_import: Python, downloads DANDI sessions and converts NWB into import bundles
data/      downloaded datasets, git-ignored (see data/README.md)
docs/      architecture.md and real-data.md: design decisions and trade-offs
infra/     docker-compose.yml for local dev
```

See [docs/architecture.md](docs/architecture.md) for how the pieces fit together and why, and
[docs/real-data.md](docs/real-data.md) for the dataset, search and analytics.
