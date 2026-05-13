# Architecture

The shape of SynthCohort, and the reasoning behind the choices.

## Goals

This is an **exercise project**, not production software. The goals were:

1. Exercise the **Lazarus ecosystem** (not just plain Free Pascal) — IDE-openable project, `SQLdb` for data,
   `fpWeb` for HTTP. The chosen pieces are the ones a Delphi developer would recognise.
2. Build a **non-trivial REST API** (20 endpoints) with computation, aggregation, and serialization —
   not a CRUD-only toy.
3. Ship it in **Docker Compose**, with a real **React** frontend that consumes the API.
4. Stay strictly within **synthetic data** — no PHI in code paths, fixtures, or names.

## Service topology

```
┌────────────────────┐        ┌──────────────────────┐
│  React SPA         │ /api/* │  Lazarus backend     │
│  (nginx :80)       │───────▶│  fpWeb HTTPRouter    │
│  port-mapped 8081  │        │  port 8080           │
└────────────────────┘        └──────────┬───────────┘
                                         │
                                         ▼
                              ┌──────────────────────┐
                              │  SQLite              │
                              │  /data (volume)      │
                              └──────────────────────┘
```

Two containers, defined in [`docker-compose.yml`](../docker-compose.yml):

- `backend` — listens on `:8080`, serves the JSON API, owns the SQLite file at `/data/synthcohort.db`.
- `frontend` — nginx serving the built React SPA, proxying `/api/*` to the backend service.

A named volume (`synthcohort-data`) persists SQLite across container restarts.

## Stack decisions

### Why Lazarus, specifically (not just FPC)?

The user wanted to exercise *Lazarus*. The defining Lazarus pieces in this project:

- The project is a `.lpi` / `.lpr` Lazarus IDE project, built with `lazbuild`.
- The data module (`datamod.pas`) is a `TComponent`-based container component holding
  `TSQLite3Connection` + `TSQLTransaction` + `TSQLQuery` — the same visual-component pattern
  Delphi has used for 30 years.
- `fpWeb` (FCL-Web) is the framework — its `TFPWebModule`/`HTTPRouter` lineage descends directly from
  Delphi's WebBroker `TWebModule`/`TWebActionItem`.

### fpWeb (`HTTPRouter`) over Brook or Horse

`fpWeb` is the **Delphi-heritage** choice. `Brook` and `Horse` are Sinatra/Express-style frameworks
inspired by Node ergonomics — fine choices, just not the one a Delphi developer would feel at home in.

```pascal
HTTPRouter.RegisterRoute('/api/cohorts/:id/patients/:syn_id/observations',
                         rmGet, @HandlePatientObservations);
```

`HTTPRouter` gives us URL-pattern matching with placeholders, accessed in the handler as
`ARequest.RouteParams['syn_id']`. The handler is a plain procedure with `(TRequest, TResponse)`
parameters — about as close to Delphi WebBroker as it gets in the open-source world.

### SQLite via `SQLdb` (not `mORMot` or raw SQLite3 calls)

`SQLdb` is the Free Pascal port of Delphi's BDE/dbExpress/FireDAC visual-data-binding tradition.
The data module pattern is the headline feature:

```pascal
type
  TSynthDataModule = class(TComponent)
    SQLiteConn: TSQLite3Connection;   // Database
    SQLTrans:   TSQLTransaction;      // Transaction
    Q:          TSQLQuery;            // Cursor
  ...
```

We use **parameterised queries** through `TSQLQuery.Params.ParamByName('cid').AsLargeInt := ...`,
which matches the Delphi parameter-binding API exactly. No SQL injection risk because user input
never gets concatenated into SQL strings.

### `TComponent` instead of `TDataModule`

`TDataModule` is the traditional Delphi/Lazarus container, but its constructor calls
`InitInheritedComponent` which expects a streamed resource (`.dfm`/`.lfm`). Without the IDE-design-time
package `SQLDBLaz` (which transitively pulls in the full LCL/GTK2 stack), the streaming machinery is
absent and the constructor raises `EStreamError`.

We picked the simpler path: inherit from `TComponent`, create child components programmatically in the
constructor, and skip the LFM streaming entirely. The data module pattern is preserved — just the
form-streaming plumbing is gone. As a bonus the Dockerfile stays slim (no GTK).

### React + Vite + TypeScript

Standard modern frontend choices. No Delphi analogue — these are picked on developer experience.
TypeScript gives a typed `api.ts` against the backend's JSON shapes. Recharts renders the age histogram,
sex pie, and condition prevalence bar without a lot of ceremony.

In production (Docker), the React build is served by nginx and `/api/*` is reverse-proxied to the
backend service. In local dev, Vite's dev server proxies `/api/*` to wherever `VITE_API_TARGET` points
(defaults to `http://localhost:8080`).

## Request lifecycle

A request to `GET /api/cohorts/1/stats/age-distribution` flows like this:

1. **nginx** in the `frontend` container matches `location /api/` and reverse-proxies to
   `http://backend:8080`.
2. **fpWeb** in the `backend` container receives the request via `TFPHTTPApplication`.
3. **HTTPRouter** matches the path against registered patterns, picks `HandleStatsAgeDistribution`,
   extracts `id=1` into `ARequest.RouteParams['id']`.
4. The handler runs a SQL aggregation:
   ```sql
   WITH ages AS (
     SELECT CAST((julianday('now') - julianday(birth_date)) / 365.25 AS INTEGER) AS age
     FROM patients WHERE cohort_id = :cid
   )
   SELECT (age/10)*10 AS bucket_start, COUNT(*) AS c
   FROM ages GROUP BY bucket_start ORDER BY bucket_start
   ```
5. Each row becomes a `TJSONObject` (`fpjson`), bundled into a `TJSONArray`, wrapped in an outer
   object, serialised via `AsJSON`, and written to the response.
6. nginx passes the response back to the React frontend, which renders it as a Recharts bar chart.

## Synthetic data generation

Generation lives in `generator.pas` (class `TGenerator`). The procedure is:

1. **Seed** an xorshift64 PRNG from `cohort.seed` (deterministic — same seed → same patients).
2. For each of *N* patients:
   - Roll sex by `sex_ratio`.
   - Roll age uniformly from `[age_min, age_max]`; derive birth date.
   - Pick names from the region's pools (`Reg.GivenNamesM/F`, `Reg.FamilyNames`).
   - Generate a fake address (random street number + family-name-as-street, region's city list,
     region's postal-code format like `A#A #A#`).
   - Coin a `SYN-XXXXXXXX` ID.
   - For each condition in the cohort: roll an age-modulated prevalence; if assigned, insert the
     condition + its template observations (2–5 per type) + meds.
   - Generate baseline observations (height, weight, HR, SpO2).
   - Generate 2–6 encounters with realistic types and reasons.
3. Commit the transaction.

The output is **all synthetic**, all flagged. There is no path through this code that produces
something resembling a real medical record.

## FHIR serialization

[`serializers.pas`](../backend/src/serializers.pas) maps the database rows to **FHIR R4** resources:

- `Patient` (with `name`, `gender`, `birthDate`, `address`)
- `Condition` (ICD-10 code, `onsetDateTime`, `subject` ref)
- `Observation` (LOINC code, `valueQuantity` with UCUM unit)
- `Encounter` (v3-ActCode class, `period`, `reasonCode`)
- `MedicationRequest` (RxNorm code, `dosageInstruction`)

A `BuildPatientBundle` function produces a FHIR `Bundle` of `type: collection` per patient;
`BuildCohortBundle` aggregates across all patients. Every resource carries
`meta.tag = [{system: "http://example.org/synthetic", code: "synthetic"}]`.

`WriteCohortNDJSON` streams resources one-per-line. `WriteCohortCSV` flattens patients + their
condition codes for spreadsheet-friendly export.

## PHI guardrail

This project must not process Personal Health Information. The mechanisms:

- **Inputs**: cohort creation takes only structural parameters (size, age range, region code,
  condition code list). There is no place to upload patient records.
- **Storage**: SQLite tables hold only synthetic data the generator writes itself.
- **IDs**: every patient ID is `SYN-XXXXXXXX`. Real MRNs (which usually don't have this prefix)
  cannot collide.
- **FHIR output**: every resource is tagged synthetic at the `meta.tag` level.
- **Names**: drawn from public-domain region-specific name pools (top-baby-names lists). A residual
  risk is that a coincidental real-person name could be generated — but with no clinical context
  attached (just the synthetic structure), this is safe by the standard PHI definition.

If you extend this project, the rule stays: **don't ingest real patient data**. The point is that
SynthCohort is the kind of fixture the org's PHI policy steers people toward, not away from.

## What this isn't

- Not multi-tenant. No auth, no users, no per-tenant data isolation.
- Not horizontally scalable. SQLite single-writer, single container.
- Not threaded for request handling. `Application.Threaded := False` for simplicity — SQLite is happy
  this way. For higher throughput, add a critical section around `DM` or move to a per-thread connection
  pool.
- Not a FHIR server. The export endpoints emit FHIR-shaped JSON but there's no `Bundle` POST, no
  CapabilityStatement, no search parameters in the FHIR sense.

Those are sensible extensions, not omissions.
