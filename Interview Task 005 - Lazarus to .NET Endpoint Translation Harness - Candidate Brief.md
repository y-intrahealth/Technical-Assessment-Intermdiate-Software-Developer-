# Interview Task 005: Lazarus → .NET Endpoint Translation Harness — Candidate Brief

**Role:** Software Developer, Intermediate (.NET / Platform Modernization)
**Company:** Intrahealth (a subsidiary of HEALWELL AI)
**Format:** Take-home + walkthrough
**Time budget:** ~2 hours of *your* time (thinking, steering, reviewing). The deliverable list is broad by design. It is more important to reason about what you decided to implement and why than to check every box.

**Repo:** [github.com/y-intrahealth/Technical-Assessment-Intermdiate-Software-Developer](https://github.com/y-intrahealth/Technical-Assessment-Intermdiate-Software-Developer)

---

## The Challenge

You are joining a healthcare software company whose flagship EMR is a large, mature Delphi (Object Pascal) codebase fronted by web and mobile clients. The company is incrementally modernizing the server tier onto .NET, one endpoint at a time, while the Delphi product continues to ship.

Rewriting endpoints by hand is slow and error-prone. The team will not accept a big-bang cutover — the existing UI must keep working through every step of the migration. Each route is replaced behind a strangler-fig proxy: the client hits the same URL, the proxy decides whether the request lands on Pascal or .NET, and the client never knows.

Your task is to **design and build an AI harness that translates a single backend endpoint from Lazarus/Pascal to idiomatic ASP.NET Core**, with tests, and route the React app at the new endpoint with no behavioural change on the frontend. Pointing the API client at the new upstream is fine; refactoring the UI is not.

---

## What we're testing

**You are building a harness.** That is the artifact we grade. You are *not* sitting at a chat window playing the agent yourself, hand-steering Claude or Cursor through the migration prompt by prompt until the endpoint compiles.

We are also **not** asking you to hand-write a transpiler, and we are **not** scoring you on the size of the migrated surface.

What we want to see is a system that, when you invoke it, can:

1. Ingest a Pascal route handler and the units it needs for context,
2. Produce an idiomatic C# endpoint plus tests,
3. Validate the output (build, run tests, **diff responses against the live Lazarus endpoint**) before a human ever sees it,
4. Recover when the agent goes off the rails.

**The orchestration is the point.** One small endpoint migrated well — harness clearly in the loop, tests passing, React UI still green — beats a tour of half-translated routes.

### Two distinct uses of AI in this exercise — keep them straight

- **The harness uses an agent** to do the actual Pascal → C# translation. This is the graded artifact. The prompts, rubric, validation steps, retry policy, and stop conditions live *inside the harness* — as code, config, and prompt templates — not in your head and not in a chat scrollback.
- **You may use AI tools to build the harness itself.** Claude Code, Cursor, Codex, Copilot — expected and encouraged. We want to see how you use AI tools to scaffold this kind of orchestration, so keep your prompts, your dead ends, and your "no, do it this way" moments. That workflow is part of the walkthrough.

Hand-prompting an agent in real time to translate the endpoint is not the deliverable. A reproducible harness that does the prompting for you is.

The 2-hour budget is for your *thinking and orchestration design*, not typing speed.

---

## The target

You will work against the bundled **SynthCohort** monorepo ([this project](https://github.com/y-intrahealth/Technical-Assessment-Intermdiate-Software-Developer)) — a Free Pascal / Lazarus backend on fpWeb + SQLdb (SQLite), a React + TypeScript + Vite frontend, and Docker Compose around both. See `README.md` for the stack and the 20-endpoint table.

Lazarus/Free Pascal is dialect-compatible with Delphi and exercises the same idioms (`TComponent` data modules, `TSQLQuery`, `try/finally Free`, `fpjson`/`TJSONObject`). Treat SynthCohort as a stand-in for the real Delphi EMR.

**Primary endpoint (required):** `GET /api/cohorts/:id/stats/condition-prevalence` — handler in `backend/src/webroutes.pas` (~80 lines including its SQL). Returns the cohort size and a list of conditions with observed counts and prevalence. Drives the bar chart on `CohortDetailPage.tsx`. Response schema is in `docs/API.md`.

The handler depends on the public surface of `datamod.pas` (the `TSQLite3Connection` + parameterised `TSQLQuery` helpers) and `refdata.pas` (the ICD-10 condition catalog). Migrating it in isolation is the wrong move — your harness should pull the relevant types and helpers from those units as context for the LLM. Stub the minimum data-access surface so the C# endpoint compiles.

**Bonus endpoint (optional):** `GET /api/cohorts/:id/stats/age-distribution` (~60 lines). Same shape of work — SQL + bucketing into 10-year bins. Migrating the prevalence handler first means your harness has already paid the SQLite-on-.NET setup cost.

Setup:

```
git clone https://github.com/y-intrahealth/Technical-Assessment-Intermdiate-Software-Developer.git
cd Technical-Assessment-Intermdiate-Software-Developer
docker compose up --build
```

**Same database, no copies.** The new C# endpoint must read from the **same SQLite file** the Lazarus backend writes — the one in the named Docker volume `synthcohort-data`. No second database, no snapshot, no migration to Postgres / SQL Server, no "I'll seed an equivalent schema in .NET." Mount the same volume into your sidecar. This is the whole point of the strangler-fig: data stays put, traffic moves.

Heads up: concurrent writers on SQLite are a footgun. The primary endpoint is read-only, so the simplest answer is to mount the volume read-only into the .NET service. If you choose otherwise, document why.

### Toolchain

- **Free Pascal + Lazarus** — already containerised; `docker compose up` runs the reference backend, no IDE work.
- **.NET 8 SDK** — for `dotnet build` / `dotnet test`.
- **Docker / Docker Compose** — your new service plugs into the existing compose file as a sidecar.
- **Your AI tool of choice** — bring your own API key.

### The sidecar bootstrap

Before your harness can do anything end-to-end, it needs (a) a .NET service that can serve HTTP and read the shared SQLite file, and (b) a way for the React app to land on the new backend for the migrated route **and only that route**.

How you implement the routing is up to you and is **not** what we are grading. The path of least resistance is a one-line change in `frontend/src/api.ts` to point the migrated call at the .NET upstream — that is fine. A targeted nginx tweak, an env-var-driven base URL, a tiny router shim — also fine. Pick the cheapest mechanism that lets the harness own the switch reproducibly. We are not assessing your nginx or Docker chops.

What is **not** acceptable: refactoring components under `frontend/src/components/`, changing the response types in `frontend/src/types.ts`, or any edit that changes what the UI shows or how it behaves. The user-visible behaviour of the React app at the end of your run must be indistinguishable from the start. That is the assertion.

**Know when to stub.** If the .NET-on-shared-SQLite plumbing fights you, time-box it, stub the data access against a snapshot of the cohort, and document the punt. Same goes for any genuinely awkward corner of the Pascal handler — stubs are acceptable. We care about the harness and the workflow that produced the result far more than coverage of every code path. Triage and recovery are themselves on-topic signal.

### Edge cases the endpoint exercises

Pick 2–3 for your harness rubric:

- **Parameterised SQL** — the Pascal handler binds `:cohort_id` via `TSQLQuery.Params`. The C# version must use parameter binding (`Microsoft.Data.Sqlite` parameters or Dapper), not string interpolation.
- **Deterministic ordering** — JSON arrays must come out in the same order from both backends. The Pascal `ORDER BY` clauses are the spec.
- **Empty collections** — a cohort with zero matching conditions returns `"conditions": []`, not `null` and not a missing key. `fpjson` and `System.Text.Json` defaults differ here.
- **Numeric precision** — Pascal `Double` round-trips through `fpjson`'s formatter; `System.Text.Json` emits doubles slightly differently. Decide what parity means and bake it into your differ.
- **Status code parity** — unknown cohort id is 404 with `{"error": "..."}`; malformed id is 400. Match both.

### Testing

The tests you write are themselves a graded artifact — they tell us what you think parity means.

**Both endpoints must work, and the two must agree.** Your harness should emit a test project alongside the migrated endpoint that spins up both upstreams against a seeded cohort, hits each with the same request, and asserts the responses match — status, the headers you care about, and the JSON body normalised per your rubric. Cover the happy path plus the 2–3 edge cases you chose. xUnit and `HttpClient` are plenty. No Pascal runtime is needed in the test process — the Lazarus container is just an HTTP endpoint to your tests.

A green parity suite plus a working React UI is the bar.

---

## Practical guidance

A few thoughts for your 2 hours:

- **Don't boil the ocean.** Pick a slice and go deep. A harness that nails the prevalence endpoint with 2–3 edge cases handled well is more impressive than one that gestures at five endpoints superficially.
- **Show your AI workflow.** We care about how you used AI tools to *build the harness* — not just the output. Save the prompts you fed Claude Code / Cursor / Codex, the dead ends, and the moments you course-corrected the tool. That story is part of the deliverable.
- **The edge cases are a conversation starter.** You don't need to solve them all. You should have a point of view on which ones matter most for a production data-transfer platform that moves traffic between two backends, and why.
- **SynthCohort is a means, not the goal.** We picked it because it's small, dialect-compatible with Delphi, and runs end-to-end in Docker. Don't spend your 2 hours becoming a Free Pascal expert — spend them showing us the machinery that lets AI agents become the SynthCohort expert.

---

## Deliverables

### 1. The ticket (required)

You write the GitHub Issue your harness consumes for the prevalence endpoint. Use whatever format your team uses. We want to see how you decompose "migrate `GET /api/cohorts/:id/stats/condition-prevalence` to idiomatic ASP.NET Core" into work an agent can execute. The decomposition tells us a lot.

### 2. The harness + destination solution (required)

GitHub repo with the harness, a scaffolded `dotnet new sln` / `webapi` / `xunit` solution under `backend-dotnet/`, the migrated endpoint, and the parity tests. A single command must:

- Ingest the ticket
- Read the Pascal handler and the `uses` units it depends on
- Build a prompt with handler source + dependency excerpts + edge-case rubric + the response schema from `docs/API.md`
- Call the LLM, write C# endpoint + tests into the solution
- Run `dotnet build` + `dotnet test` (parity tests hitting the live Lazarus container)
- Retry once on failure
- On green, flip the routing so the React app uses the .NET endpoint (whichever mechanism you chose)

You should not hand-write the migrated C# endpoint or the tests, and you should not be sitting in a chat window prompting the agent through the translation step by step. The steering — prompts, rubric, retries, scoping, stub decisions — belongs *inside the harness*, not in your scrollback. Typing C# by hand is out. Real-time hand-prompting the translation is also out.

### 3. Walkthrough (required)

15–20 minutes — pre-recorded video, live demo, or slide deck. Walk us through your design, trade-offs, the edge cases the endpoint actually exercised, and how you used AI *to build the harness* — prompts, transcripts, the moments you redirected the tool. Save your prompts and key transcripts.
