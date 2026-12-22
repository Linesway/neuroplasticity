# Real data, search, analytics and API docs

How the real dataset gets into Cortex, and the features built on top of it.

## Importing a public dataset

*Files: `tools/link_import/link_import.py`, `backend/app/services/datasets/link_importer.rb`, `lib/tasks/link.rake`*

- **Two-stage pipeline.** Python reads NWB (HDF5) and writes a neutral bundle; Rails loads bundles. Each
  side uses the best tool for its job and the bundle format is the contract between them.
- **Provenance.** Every imported row carries an `external_id` (`dandi:001201/<session>`) with a unique index.
  That makes the import idempotent (re-running skips what exists) and lets you trace any number on screen
  back to the exact source file.
- **Normalise what varies.** Electrode geometry is fixed per subject (`electrodes`), but impedance is
  re-measured every session (`impedance_measurements`, one row per electrode per session). Putting impedance
  on `electrodes` would have silently kept only the latest value.
- **One transaction per session**, then processing. A half-imported session never exists.
- **Recording kinds.** `recordings.kind` says what the int16 samples mean (raw voltage vs. binned spike counts,
  power, kinematics) and `scale`/`units` turn them into physical values. Stats, plotting and audio branch on it.

## Search

*Files: `search_controller.rb`, migration `…09_add_search_indexes.rb`, `frontend/src/components/CommandPalette.tsx`*

`ILIKE '%term%'` can't use a normal B-tree index. A `pg_trgm` GIN index can, and `similarity()` gives a
relevance order for free. Note `sanitize_sql_like`: without it a search for `%` matches everything.

## Analytics in SQL, not Ruby

*File: `analytics_controller.rb`*

Per-channel stats are stored as a jsonb array on each recording. `jsonb_array_elements` turns that into rows,
and `percentile_cont(0.5) WITHIN GROUP (ORDER BY …)` computes medians inside Postgres. 40 sessions × 96 channels
are aggregated in one query instead of loading 3,840 hashes into Ruby.

Things the real data shows (Analytics page): spiking band power and impedance both fall steadily over 3.5 years,
while the number of active channels swings from session to session around a slowly falling trend (75 → 63).

## OpenAPI as a contract

*Files: `config/openapi.yml`, `docs_controller.rb`, `test/controllers/docs_controller_test.rb`, `frontend/src/pages/ApiExplorer.tsx`*

The spec is served at `/api/openapi.json` and drives the API explorer page. The test walks every route
in `routes.rb` and fails if one is missing from the spec, so the docs can't drift from the code.
