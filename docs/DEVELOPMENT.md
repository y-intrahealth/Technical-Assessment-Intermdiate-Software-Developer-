# Development guide

How to work on SynthCohort day-to-day: dev loops, IDE setup, common recipes,
and the build pitfalls we already hit so you don't have to.

## Two ways to develop

### A) Inside dev containers (recommended)

VS Code, Cursor, or any IDE that supports the [Dev Containers spec](https://containers.dev/) can
attach to prebuilt environments with all toolchains pre-installed. Two are provided:

| Path | What it contains | Forwarded ports |
|---|---|---|
| [`backend/.devcontainer/`](../backend/.devcontainer/) | Debian Bookworm + Lazarus 2.2 + FPC 3.2.2 + `fp-units-db` + `libsqlite3` + git/vim/jq/sqlite3-cli + a non-root `vscode` user | `8080` (the API) |
| [`frontend/.devcontainer/`](../frontend/.devcontainer/) | `mcr.microsoft.com/devcontainers/typescript-node:20-bookworm` + `npm install` on create | `5173` (Vite dev), `4173` (Vite preview) |

**How to open one:**

```text
File ▸ Open Folder…  →  backend/        (or frontend/)
Command Palette  →  "Dev Containers: Reopen in Container"
```

The first launch builds the image (≈10 min for backend the first time, fast thereafter). The source
directory is bind-mounted, so edits in your host editor reach the container instantly.

**Both services at once.** Open the included [`synthcohort.code-workspace`](../synthcohort.code-workspace)
file in VS Code. Each subfolder (`backend/`, `frontend/`) gets its own "Reopen in Container" entry —
you can open the workspace, then reopen `backend/` in its container while leaving the host shell free
to run `docker compose up frontend` for the React side. The frontend dev container's
`VITE_API_TARGET` defaults to `http://host.docker.internal:8080`, so the React dev server inside the
frontend container can reach a backend running on the host or in the backend dev container.

**Inside the backend dev container** — useful commands:

```bash
# Build the Lazarus project
lazbuild --build-mode=Release src/synthcohort.lpi

# Run it (database goes to the /data volume)
./src/synthcohort

# In another shell tab, smoke-test
curl http://localhost:8080/api/health

# Open SQLite to poke around
sqlite3 /data/synthcohort.db
```

### B) Native on macOS

Backend native dev is possible but Lazarus on macOS requires more setup:

```bash
brew install --cask lazarus
# or: fpc + lazarus via the official installers
lazarus-ide backend/src/synthcohort.lpi    # opens the IDE
```

From the Lazarus IDE you can browse the visual project structure, set breakpoints, and step. The
IDE will run lazbuild on your behalf.

Frontend native is trivial:

```bash
cd frontend
npm install
npm run dev    # http://localhost:5173 with /api proxied to localhost:8080
```

## Dev loop cheatsheet

### Iterate on Pascal code

After editing a `.pas` file:

```bash
docker compose build backend   # 2nd build is cached up to apt; ~30s for compile + repackage
docker compose up -d            # restart with fresh image
docker logs -f synthcohort-backend
```

The Lazarus build inside Docker uses BuildKit cache mounts for apt, so subsequent rebuilds don't
re-download Lazarus.

To force a fresh DB:

```bash
docker compose down -v && docker compose up -d --build
```

### Iterate on React code

If you started Vite locally (`npm run dev` in `frontend/`), the dev server hot-reloads automatically.
Just keep the backend container running.

If you want to test the production build:

```bash
docker compose build frontend && docker compose up -d
```

### Iterate on schema

The schema is created idempotently at startup by `TSynthDataModule.InitSchema` in
[`datamod.pas`](../backend/src/datamod.pas). For destructive changes you need to wipe the volume:

```bash
docker compose down -v && docker compose up -d
```

For additive changes (new column, new index) prefer adding a migration block to `InitSchema` rather
than wiping data — but for an exercise project, wiping is fine.

## Common recipes

### Add a new endpoint

1. Add a handler procedure in [`webroutes.pas`](../backend/src/webroutes.pas):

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

3. Add the typed client method in [`frontend/src/api.ts`](../frontend/src/api.ts):

   ```ts
   something: () => request<{ hello: string }>('/api/something'),
   ```

4. Rebuild backend (`docker compose build backend && docker compose up -d`).

### Add a new condition template

Edit [`backend/src/refdata.pas`](../backend/src/refdata.pas). Bump `SetLength(Conditions, ...)` and
add a new `with Conditions[N] do begin ... end;` block:

```pascal
with Conditions[10] do
begin
  Code := 'X99';
  Display := 'My new condition';
  Category := 'Demo';
  Prevalence := 0.05;
  OnsetAgeMin := 20; OnsetAgeMax := 60;
  SetLength(Observations, 1);
  Observations[0] := ObsSpec('12345-6', 'Some lab', 'mg/dL', 1.0, 10.0);
  SetLength(Medications, 1);
  Medications[0] := MedSpec('99999', 'Some drug', '1 mg PO daily');
end;
```

The frontend automatically picks up new conditions from `GET /api/conditions` — no React changes
needed.

### Add a new region

Same file, similar pattern:

```pascal
with Regions[6] do
begin
  Code := 'NZ-AUK'; Name := 'Auckland'; Country := 'NZ'; PostalFormat := '####';
  GivenNamesM := ArrOf(['Liam', 'Noah', ...]);
  GivenNamesF := ArrOf(['Olivia', 'Charlotte', ...]);
  FamilyNames := ArrOf(['Smith', 'Williams', ...]);
  Cities := ArrOf(['Auckland', 'Manukau', ...]);
end;
```

Remember to bump `SetLength(Regions, 7)` at the top of `BuildRegions`.

### Open the project in the Lazarus IDE on macOS

```bash
open -a Lazarus backend/src/synthcohort.lpi
```

You'll see the visual project tree. The data module shows up as a regular unit (we don't use `.lfm`
streaming — see [ARCHITECTURE.md](ARCHITECTURE.md#tcomponent-instead-of-tdatamodule)).

If you want to add a *visual* data module (with `.lfm`), you'd need to:
1. Add the `SQLDBLaz` design-time package to the `.lpi` `RequiredPackages` — but this transitively
   pulls in the full LCL.
2. Switch the build environment to one that has LCL units available (more apt packages than the
   slim Debian image).
3. Right-click → Add → New form → Data Module in the IDE.

For headless container builds we deliberately avoided this. Stick with code-created components.

## Troubleshooting

### `Can't find unit fasthtmlparser used by Clipbrd` during build

You added `SQLDBLaz` or another design-time package to `.lpi`. Don't — see ARCHITECTURE.md for why.
Keep `RequiredPackages` minimal (just `FCL`).

### `Can not load SQLite client library "libsqlite3.so"` at startup

Linux ships `libsqlite3.so.0` but FPC's `sqlite3dyn` looks for the unversioned `libsqlite3.so`. The
fix is in [`datamod.pas`](../backend/src/datamod.pas) constructor:

```pascal
{$IFDEF LINUX}
SQLiteDefaultLibrary := 'libsqlite3.so.0';
{$ENDIF}
```

If you ever see this again, double-check that line is still present and `sqlite3dyn` is in the unit's
`uses` clause.

### `EStreamError: Failed to initialize component class "TSynthDataModule"`

You changed the data module back to inherit from `TDataModule`. `TDataModule.Create` expects a
streamed `.lfm` resource. Either:
- Revert to `class(TComponent)` (the chosen path), **or**
- Add `{$R *.lfm}` and a working `datamod.lfm` and ensure all referenced component classes are
  registered.

### `Identifier not found "rmPatch"`

FPC 3.2.2's `httproute` doesn't define `rmPatch`. Use `rmPut` for partial-update endpoints. The
React client must send `PUT` to match.

### `Wrong number of parameters specified for call to "GetRP"`

You wrote `ARequest.RouteParams.Values['id']`. `RouteParams` is an *indexed property*, not a `TStrings`.
The correct syntax is `ARequest.RouteParams['id']`.

### Backend starts but returns 500 on any DB write

Check container logs (`docker logs synthcohort-backend`). Likely a SQL syntax issue in a query you
added. Pascal's string concatenation can drop the trailing space — make sure clauses join with
spaces.

### Cohort delete doesn't cascade

SQLite's `PRAGMA foreign_keys = ON` is silently ignored if it runs inside an open transaction.
sqldb keeps a transaction implicitly active, so we sidestep the whole issue by doing manual cascade
in `HandleCohortDelete` (deletes children in dependency order). If you add a new child table,
update `CASCADE_SQL` in that handler.

### `Connection timed out` during apt fetch

Network blip from the Debian mirror. Just retry — `docker compose build backend` again. The BuildKit
cache mounts will pick up where it left off.

## Useful commands

```bash
# Tail backend logs
docker logs -f synthcohort-backend

# Open SQLite inside the container
docker exec -it synthcohort-backend sqlite3 /data/synthcohort.db
# (Note: only useful if the container is running and SQLite client is installed.
# Easier: copy the file out: docker cp synthcohort-backend:/data/synthcohort.db ./)

# Inspect the running binary
docker exec -it synthcohort-backend ls -la /usr/local/bin/
docker exec -it synthcohort-backend ldd /usr/local/bin/synthcohort

# See exactly what apt installed inside the builder
docker history lazarusproject-backend

# Run the smoke-test endpoint matrix
python3 - <<'PY'
# … see README.md for the full Python smoke test
PY
```

## Project conventions

- **Pascal style**: ObjFPC mode (`{$mode objfpc}{$H+}`). PascalCase types, PascalCase methods,
  no Hungarian prefixes on locals.
- **JSON keys**: snake_case (`syn_id`, `age_min`, `created_at`) — easy to consume from JS without
  renaming.
- **Date format**: `yyyy-MM-dd` strings throughout (no timezone — these are synthetic dates).
- **ID format**: `SYN-` + 8 chars from `[A-Z0-9]`. Always check this prefix before treating an ID
  as anything but synthetic.
- **Errors**: `{ "error": "message" }` with appropriate status code. No stack traces in responses.
- **React components**: function components with hooks. State is colocated per page; no global
  store yet (not needed at this scale).
