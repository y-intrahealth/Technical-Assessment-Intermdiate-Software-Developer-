# SynthCohort

A two-service stack that generates **clearly synthetic** patient cohorts for use as test fixtures.
The backend is **Free Pascal / Lazarus** (fpWeb's `HTTPRouter` + SQLdb on SQLite); the frontend is
**React + TypeScript + Vite** with Recharts. Everything runs in **Docker Compose**.

> All generated records are synthetic. Every patient has a `SYN-XXXXXXXX` ID prefix and every FHIR
> resource is tagged `meta.tag.code = synthetic`. This project does not process PHI.

## Stack at a glance

| Layer | Tech | Notes |
|---|---|---|
| Backend | Free Pascal 3.2.2 + Lazarus 2.2.6 | fpWeb `HTTPRouter`, `fphttpapp`, `fpjson` |
| Data | SQLite via `SQLdb` | `TSQLite3Connection` + `TSQLQuery` on a `TComponent` data module |
| Frontend | React 18 + TypeScript + Vite | Recharts, React Router, typed API client |
| Packaging | Docker Compose | `lazbuild` in multi-stage Debian image; nginx fronts the SPA and proxies `/api/*` |

## Quick start

```bash
docker compose up --build
```

- React UI:    **http://localhost:8081**
- Backend API: **http://localhost:8080/api/health**

The SQLite database is persisted in the named Docker volume `synthcohort-data`.

To stop: `docker compose down` (preserve data) or `docker compose down -v` (wipe the volume).

### Dev containers

Per-service dev containers are configured for both [`backend/`](backend/.devcontainer/) and
[`frontend/`](frontend/.devcontainer/) — open either folder in VS Code / Cursor and run
**"Dev Containers: Reopen in Container"** to get a prebuilt environment (Lazarus + FPC + dev
tools for the backend, Node 20 + npm for the frontend). The bundled
[`synthcohort.code-workspace`](synthcohort.code-workspace) opens both as a multi-root workspace.

Full setup, workflows, volume management, and troubleshooting in
**[docs/DEVCONTAINERS.md](docs/DEVCONTAINERS.md)**.

## What it does

1. You define a **cohort**: name, size, age range, sex ratio, region, list of condition templates.
2. The backend rolls *N* synthetic patients with realistic demographics for the region (name pools, addresses), assigns
   conditions probabilistically with age-modulated prevalence, and generates associated observations / encounters / medications.
3. The frontend shows cohort summary, age histogram, sex pie chart, condition prevalence bar, and per-patient drill-down.
4. You can export the cohort as a FHIR R4 Bundle, NDJSON, or CSV — all marked synthetic.

## The 20 endpoints

| # | Method | Path | Purpose |
|---|---|---|---|
| 1 | `POST`   | `/api/cohorts` | Create cohort + generate patients |
| 2 | `GET`    | `/api/cohorts` | List cohorts (paginated) |
| 3 | `GET`    | `/api/cohorts/:id` | Cohort detail + summary |
| 4 | `PUT`    | `/api/cohorts/:id` | Rename cohort |
| 5 | `DELETE` | `/api/cohorts/:id` | Delete cohort + all child rows |
| 6 | `POST`   | `/api/cohorts/:id/regenerate` | Re-roll patients with a new seed |
| 7 | `POST`   | `/api/cohorts/:id/clone` | Duplicate cohort definition + generate |
| 8 | `GET`    | `/api/cohorts/:id/patients` | Paginated patient list (filters: `sex`, `q`) |
| 9 | `GET`    | `/api/cohorts/:id/patients/:syn_id` | Single patient record |
| 10| `GET`    | `/api/cohorts/:id/patients/:syn_id/observations` | Synthetic observations |
| 11| `GET`    | `/api/cohorts/:id/patients/:syn_id/encounters` | Synthetic encounters |
| 12| `GET`    | `/api/cohorts/:id/patients/:syn_id/medications` | Synthetic medications |
| 13| `GET`    | `/api/cohorts/:id/stats` | Counts + means |
| 14| `GET`    | `/api/cohorts/:id/stats/age-distribution` | 10-year-bucket histogram |
| 15| `GET`    | `/api/cohorts/:id/stats/condition-prevalence` | Per-condition counts + observed prevalence |
| 16| `GET`    | `/api/cohorts/:id/export?format=fhir-bundle\|ndjson\|csv` | Bulk export |
| 17| `GET`    | `/api/cohorts/:id/patients/:syn_id/export` | Single-patient FHIR Bundle |
| 18| `GET`    | `/api/conditions` | Available condition templates |
| 19| `GET`    | `/api/regions` | Available regions / name pools |
| 20| `GET`    | `/api/health` | Liveness, version, counts |

Full request/response shapes: see [docs/API.md](docs/API.md).

## One-liner smoke test

```bash
# Wait for backend, then exercise the headline path
until curl -sf http://localhost:8080/api/health > /dev/null; do sleep 1; done

curl -s -X POST http://localhost:8080/api/cohorts \
  -H 'Content-Type: application/json' \
  -d '{"name":"smoke","size":25,"age_min":50,"age_max":80,
       "sex_ratio":0.5,"region":"CA-ON","conditions":["I10","E11","E78.5"]}' | jq .

curl -s http://localhost:8080/api/cohorts/1/stats/condition-prevalence | jq .
```

## Repository layout

```
.
├── README.md                       this file — overview, quick start, endpoint table
├── docker-compose.yml              two services: backend (8080) + frontend (8081)
├── synthcohort.code-workspace      VS Code multi-root workspace (backend + frontend + docs)
├── docs/
│   ├── ARCHITECTURE.md             why these stack choices and how the pieces fit
│   ├── API.md                      full endpoint reference, schemas, curl examples
│   ├── DEVELOPMENT.md              dev loop, Lazarus IDE, extension recipes, troubleshooting
│   └── DEVCONTAINERS.md            dev container setup, workflows, troubleshooting
├── backend/
│   ├── README.md                   service-specific dev notes (build, recipes, gotchas)
│   ├── Dockerfile                  multi-stage production build (lazbuild → strip → debian-slim)
│   ├── .devcontainer/              dev container: Lazarus + FPC + tools
│   └── src/
│       ├── synthcohort.lpr         program entry point
│       ├── synthcohort.lpi         Lazarus IDE project file (openable on macOS)
│       ├── datamod.pas             SQLite data module (TSQLite3Connection + TSQLQuery)
│       ├── refdata.pas             10 ICD-10 condition templates + 6 regions
│       ├── generator.pas           TGenerator — RNG, demographics, conditions, observations, encs, meds
│       ├── serializers.pas         FHIR R4 Bundle / NDJSON / CSV
│       └── webroutes.pas           20 endpoint handlers + HTTPRouter registration
└── frontend/
    ├── README.md                   service-specific dev notes (Vite, components, recipes)
    ├── Dockerfile                  multi-stage: node build → nginx serve
    ├── nginx.conf                  serves dist/, proxies /api/* to backend service
    ├── .devcontainer/              dev container: Node 20 + npm install
    └── src/
        ├── main.tsx, App.tsx       routing + layout
        ├── api.ts, types.ts        typed API client
        ├── styles.css
        └── components/
            ├── CohortListPage.tsx      list + create form
            ├── CohortDetailPage.tsx    stats, charts, patient list, actions
            └── PatientDetailPage.tsx   record drill-down + FHIR export
```

## Further reading

Cross-cutting docs (in `docs/`):

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — *why* fpWeb + SQLdb + `TComponent`, request lifecycle, PHI guardrail.
- [docs/API.md](docs/API.md) — every endpoint with request/response schemas and curl examples.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — dev loop, opening the project in Lazarus on macOS, recipes for adding endpoints / condition templates / regions.
- [docs/DEVCONTAINERS.md](docs/DEVCONTAINERS.md) — dev container prerequisites, workflows, volume management, troubleshooting.

Service-specific READMEs (in each subfolder):

- [backend/README.md](backend/README.md) — Pascal/Lazarus dev notes: build, run, layout, recipes, gotchas.
- [frontend/README.md](frontend/README.md) — React/Vite dev notes: dev server, components, API client, recipes.

## License

This is an exercise project. Use, copy, modify freely. No warranty.
