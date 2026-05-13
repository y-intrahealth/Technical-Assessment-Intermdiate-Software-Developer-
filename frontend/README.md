# Frontend — SynthCohort (React + TypeScript + Vite)

The single-page UI for SynthCohort. Consumes the [Pascal/Lazarus backend](../backend/README.md) over
JSON; renders cohort tables, age/sex/prevalence charts (Recharts), and per-patient drill-downs.

> For the whole-system view, see the [top-level README](../README.md). This file is for developers
> working on the frontend.

## At a glance

| | |
|---|---|
| Framework | React 18 (function components + hooks) |
| Language | TypeScript (strict) |
| Bundler / dev server | Vite 5 |
| Routing | `react-router-dom` v6 |
| Charts | `recharts` |
| HTTP | native `fetch` via a thin typed client (`src/api.ts`) |
| Dev server | `:5173` (proxies `/api/*` to `$VITE_API_TARGET` — default `http://localhost:8080`) |
| Production | nginx serving `dist/`, proxying `/api/*` to the backend service |

## Layout

```
frontend/
├── README.md                   you are here
├── Dockerfile                  multi-stage: node:20 build → nginx:alpine serve
├── nginx.conf                  serves dist/, proxies /api/* to backend:8080
├── package.json
├── tsconfig.json / tsconfig.node.json
├── vite.config.ts              dev proxy → VITE_API_TARGET (default http://localhost:8080)
├── index.html
├── .devcontainer/              dev container (Node 20 + npm install on create)
└── src/
    ├── main.tsx                React mount + BrowserRouter
    ├── App.tsx                 top bar (health status), <Routes>, footer
    ├── api.ts                  typed API client — every endpoint as a typed method
    ├── types.ts                Cohort / Patient / Observation / etc. interfaces
    ├── styles.css              dark theme, CSS variables, no framework
    └── components/
        ├── CohortListPage.tsx      list + create form (condition picker, region picker)
        ├── CohortDetailPage.tsx    stats, charts, patient list with filters, action buttons
        └── PatientDetailPage.tsx   record drill-down + FHIR export button
```

Three pages, three component files. No global state library yet — each page owns its own state.

## Build & run

### In the dev container (recommended)

```bash
# Inside frontend/.devcontainer (see ../docs/DEVCONTAINERS.md):
npm run dev          # http://localhost:5173 with /api/* proxied to host:8080
```

`npm install` has already run via `postCreateCommand`. The container is wired so the Vite dev
server reaches a backend running on the host or in the backend dev container via
`http://host.docker.internal:8080`.

### On the host

```bash
cd frontend
npm install
npm run dev
```

Optionally point at a different backend:

```bash
VITE_API_TARGET=http://staging:8080 npm run dev
```

### Production build

```bash
npm run build        # outputs dist/
npm run preview      # serves dist/ on :4173 to sanity-check the build
```

Or via Docker, from the repo root:

```bash
docker compose build frontend
docker compose up -d frontend
# → http://localhost:8081
```

## Architecture

### `api.ts` is the single point of contact with the backend

Every endpoint has a typed method returning a typed result:

```ts
export const api = {
  listCohorts: (page = 0, pageSize = 50) =>
    request<CohortsListResponse>(`/api/cohorts?page=${page}&page_size=${pageSize}`),
  getCohort: (id: number) => request<Cohort>(`/api/cohorts/${id}`),
  // ...
};
```

`request<T>` handles JSON parsing, error extraction (`{"error":"..."}`), and `204 No Content`.
Components never call `fetch` directly — always go through `api.*`.

### Page components own their state

Each page is a single function component with `useEffect` for data loading and `useState` for UI
state. No Redux, Zustand, TanStack Query, etc. — at three pages, the boilerplate isn't worth it.

If state grows past one page's worth of complexity, lift it into a `<CohortProvider>` context
before reaching for a global store.

### Charts read straight from API responses

Recharts components accept the response shapes from `api.getAgeDistribution` etc. directly. No
intermediate transforms — the backend already aggregates.

## Adding a new page

1. Create `src/components/MyPage.tsx`:

   ```tsx
   import { useEffect, useState } from 'react';
   import { api } from '../api';

   export function MyPage() {
     // ...
   }
   ```

2. Register the route in `src/App.tsx`:

   ```tsx
   <Route path="/mine" element={<MyPage />} />
   ```

3. Link to it from another page or the topbar nav.

## Adding a new API endpoint client

1. Add the response type in `src/types.ts`.
2. Add the method to the `api` object in `src/api.ts`.
3. Use it in a component.

The backend endpoint must already exist — see [../backend/README.md § Adding a new endpoint](../backend/README.md#adding-a-new-endpoint).

## Conventions

- **Components**: function components only. Hooks for state and effects.
- **Files**: PascalCase for component files (`CohortListPage.tsx`); lowercase for utilities
  (`api.ts`, `types.ts`).
- **Types**: `interface` for object shapes (`Cohort`, `Patient`); `type` for unions and aliases.
- **API responses**: snake_case keys (matches backend output) — don't rename in `types.ts`,
  consume them as-is.
- **CSS**: hand-rolled, dark theme, CSS variables in `:root`. No utility framework. Add new
  classes to `styles.css` rather than inline styles.
- **Charts**: configure `stroke="#262b36"` for grids, `stroke="#8b95a7"` for axes — matches the
  dark theme.

## Troubleshooting

### Vite dev server shows blank page

Check the browser console. Most common: the backend isn't reachable. Verify:

```bash
curl $VITE_API_TARGET/api/health
```

Vite logs proxy errors to its own terminal — look there.

### CORS error in console

The backend sets `Access-Control-Allow-Origin: *` on every response. If you see CORS errors, the
backend probably crashed and isn't responding. Check `docker logs synthcohort-backend`.

### TypeScript errors on `recharts` props

`recharts` types are sometimes loose. Cast where needed; don't fight the compiler for stylistic
purity.

### `npm run build` fails with TS error

`vite build` runs `tsc` first. Fix the type errors before the bundle step succeeds. `tsconfig.json`
sets `noUnusedLocals: false` and `noUnusedParameters: false` so dead-code warnings don't block
builds — but real type errors will.

## Useful links

- [../README.md](../README.md) — project overview
- [../docs/API.md](../docs/API.md) — endpoint reference (what `api.ts` is consuming)
- [../docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md) — dev loop and conventions
- [../docs/DEVCONTAINERS.md](../docs/DEVCONTAINERS.md) — dev container deep-dive
- Vite: <https://vitejs.dev/>
- React Router: <https://reactrouter.com/>
- Recharts: <https://recharts.org/>
