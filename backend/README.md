# Backend — SynthCohort (Free Pascal / Lazarus)

The HTTP API service. Compiled with `lazbuild` from a Lazarus `.lpi` project; binds on `:8080` and
serves 20 JSON endpoints backed by SQLite.

> For the whole-system view (what SynthCohort is, the React frontend, Docker Compose), see the
> [top-level README](../README.md). This file is for developers working on the backend.

## At a glance

| | |
|---|---|
| Language | Free Pascal (ObjFPC mode, `{$H+}`) |
| Build | `lazbuild` from `synthcohort.lpi` |
| HTTP | `fphttpapp` + `httproute` (FPC's `fcl-web`) |
| Data | SQLite via `SQLdb` (`TSQLite3Connection` + `TSQLQuery`) |
| JSON | `fpjson` |
| Listens on | `:8080` (override with env `PORT`) |
| DB path | `/data/synthcohort.db` (override with env `DB_PATH`) |

## Layout

```
backend/
├── README.md                   you are here
├── Dockerfile                  multi-stage production build (lazbuild → strip → debian-slim)
├── .devcontainer/              dev container (Debian + Lazarus + dev tools)
└── src/
    ├── synthcohort.lpr         program entry — bootstraps fphttpapp, DM, routes
    ├── synthcohort.lpi         Lazarus IDE project file (XML)
    ├── datamod.pas             TSynthDataModule — SQLite connection, schema, query factory
    ├── refdata.pas             10 ICD-10 condition templates + 6 regions (name pools, cities)
    ├── generator.pas           TGenerator — RNG, demographics, conditions, observations, encs, meds
    ├── serializers.pas         FHIR R4 Bundle / NDJSON / CSV serialization
    └── webroutes.pas           20 endpoint handlers + HTTPRouter registration
```

Every file is small and single-purpose. `webroutes.pas` is the biggest (~1200 lines) because each
handler is colocated with its peers.

## Build & run

### In the dev container (recommended)

```bash
# Inside backend/.devcontainer (see ../docs/DEVCONTAINERS.md):
lazbuild --build-mode=Release src/synthcohort.lpi
./src/synthcohort
```

The compiled binary lands at `src/synthcohort`. Port 8080 is auto-forwarded to your host.

### On the host

If you have Lazarus installed locally (`brew install --cask lazarus` on macOS):

```bash
lazbuild --build-mode=Release src/synthcohort.lpi
DB_PATH=./local.db PORT=8080 ./src/synthcohort
```

### Production build (Docker)

From the repo root:

```bash
docker compose build backend
docker compose up -d backend
docker logs -f synthcohort-backend
```

## Adding a new endpoint

1. Write the handler in `src/webroutes.pas`:

   ```pascal
   procedure HandleSomething(ARequest: TRequest; AResponse: TResponse);
   var
     R: TJSONObject;
   begin
     R := TJSONObject.Create;
     R.Add('hello', 'world');
     WriteJSONBody(AResponse, 200, R);
   end;
   ```

2. Register it in `RegisterAllRoutes` at the bottom of the same file:

   ```pascal
   HTTPRouter.RegisterRoute('/api/something', rmGet, @HandleSomething);
   ```

3. Rebuild:

   ```bash
   lazbuild --build-mode=Release src/synthcohort.lpi
   ```

4. Add a typed client method in [`../frontend/src/api.ts`](../frontend/src/api.ts):

   ```ts
   something: () => request<{ hello: string }>('/api/something'),
   ```

## Adding a new condition template or region

Edit `src/refdata.pas`. There are two builder procedures: `BuildConditions` and `BuildRegions`.
Bump the `SetLength(...)` count and append a new `with ...` block following the existing pattern.
The frontend picks up new entries automatically through `GET /api/conditions` and `GET /api/regions`.

Full walkthrough: [../docs/DEVELOPMENT.md § Common recipes](../docs/DEVELOPMENT.md#common-recipes).

## Database

SQLite, single file. Schema is created idempotently in `TSynthDataModule.InitSchema` at startup.
Tables: `cohorts`, `patients`, `patient_conditions`, `observations`, `encounters`, `medications`.

### Inspecting the DB

In the dev container:

```bash
sqlite3 /data/synthcohort.db
.tables
.schema patients
SELECT cohort_id, COUNT(*) FROM patients GROUP BY cohort_id;
```

From the host (production container):

```bash
docker cp synthcohort-backend:/data/synthcohort.db ./snapshot.db
sqlite3 ./snapshot.db
```

### Wiping the DB

Dev container: `docker volume rm synthcohort-devdata` then rebuild the container.
Production: `docker compose down -v && docker compose up -d`.

## Conventions

- **ObjFPC mode**: every unit starts with `{$mode objfpc}{$H+}`.
- **Naming**: PascalCase types (`TGenerator`, `TCohortParams`), PascalCase methods, lower-case unit
  names (`datamod`, `webroutes`).
- **JSON keys**: snake_case (`syn_id`, `age_min`, `created_at`). Easier for the JS client.
- **Parameterised SQL only**: `Q.Params.ParamByName('cid').AsLargeInt := X` — never concatenate user
  input into SQL.
- **One transaction per request**: handlers acquire a `TSQLQuery` via `DM.NewQuery`, run the work,
  call `DM.SQLTrans.Commit`, and `Free` the query in `finally`.
- **Errors**: `WriteError(AResponse, status, message)` — produces `{"error": "..."}` with the
  right CORS headers.

## Known gotchas

These tripped us during the build. Full notes in [../docs/DEVELOPMENT.md § Troubleshooting](../docs/DEVELOPMENT.md#troubleshooting).

| Symptom | Cause | Fix |
|---|---|---|
| `Can't find unit fasthtmlparser` | `SQLDBLaz` in `.lpi` pulls LCL | Keep `RequiredPackages` to `FCL` only |
| `Can not load SQLite client library "libsqlite3.so"` | Debian ships `libsqlite3.so.0`; FPC looks for unversioned | `SQLiteDefaultLibrary := 'libsqlite3.so.0'` (already in `datamod.pas`) |
| `EStreamError: Failed to initialize component class` | Inherits from `TDataModule` without LFM streaming | Use `class(TComponent)`, create components in code |
| `Identifier not found "rmPatch"` | FPC 3.2.2's `httproute` has no PATCH | Use `rmPut` |
| Cascade delete not working | SQLite `PRAGMA foreign_keys = ON` ignored inside an open tx | Manual cascade in `HandleCohortDelete` |

## Useful links

- [../README.md](../README.md) — project overview
- [../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) — why these stack choices
- [../docs/API.md](../docs/API.md) — full endpoint reference
- [../docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md) — dev loop, recipes, troubleshooting
- [../docs/DEVCONTAINERS.md](../docs/DEVCONTAINERS.md) — dev container deep-dive
- FreePascal Wiki: <https://wiki.freepascal.org/fcl-web>
- Lazarus Wiki: <https://wiki.lazarus.freepascal.org/>
