# API Reference

Base URL: `http://localhost:8080` (direct) or `http://localhost:8081/api/...` (through nginx proxy).

All requests and responses are `application/json` unless noted. Errors return:

```json
{ "error": "human-readable message" }
```

with status `400` for validation / bad input, `404` for missing resources, `500` for unexpected
server errors. Successful mutations return the resulting object; successful deletes return `204 No Content`.

CORS is open (`Access-Control-Allow-Origin: *`) so the SPA can hit the backend directly during dev.

---

## Cohorts (CRUD + actions)

### 1. `POST /api/cohorts` — Create cohort

Creates a cohort *and* generates its synthetic patients in one call. Returns the created cohort.

**Request body**
```json
{
  "name": "My cohort",                  // required
  "size": 50,                           // required, 1..5000
  "age_min": 40,                        // required, 0..120
  "age_max": 80,                        // required, > age_min, ≤ 120
  "sex_ratio": 0.5,                     // optional, 0..1, default 0.5 (proportion of M)
  "region": "CA-ON",                    // required, must be in /api/regions
  "conditions": ["I10","E11","E78.5"],  // optional, codes must be in /api/conditions
  "seed": 12345                         // optional; random if omitted (deterministic for same seed)
}
```

**Response 201**
```json
{
  "id": 1, "name": "My cohort", "size": 50,
  "age_min": 40, "age_max": 80, "sex_ratio": 0.5,
  "conditions": ["I10","E11","E78.5"],
  "region": "CA-ON", "seed": 12345,
  "created_at": "2026-05-12 22:13:04"
}
```

**Errors**
- `400 size must be between 1 and 5000`
- `400 invalid age range (0..120, age_min < age_max)`
- `400 unknown region: ...`
- `400 unknown condition: ...`

**Example**
```bash
curl -X POST http://localhost:8080/api/cohorts \
  -H 'Content-Type: application/json' \
  -d '{"name":"Demo","size":25,"age_min":50,"age_max":80,
       "sex_ratio":0.5,"region":"CA-ON","conditions":["I10","E11"]}'
```

---

### 2. `GET /api/cohorts` — List cohorts

**Query params**
- `page` (int, default `0`) — page index
- `page_size` (int, default `50`, max `200`)

**Response 200**
```json
{
  "cohorts": [ { ...cohort }, ... ],
  "page": 0, "page_size": 50, "total": 3
}
```

---

### 3. `GET /api/cohorts/:id` — Cohort detail

Adds a `summary` block to the cohort:

```json
{
  "id": 1, "name": "Demo", ...,
  "summary": { "patient_count": 25, "male_count": 11, "female_count": 14 }
}
```

`404` if id doesn't exist.

---

### 4. `PUT /api/cohorts/:id` — Rename cohort

> Note: `PUT` not `PATCH`. FPC 3.2.2's `httproute` doesn't define `rmPatch`, so we use `PUT` for
> partial updates. Only `name` is updatable; other fields are immutable (use `clone` or `regenerate`).

**Request body**
```json
{ "name": "New name" }
```

**Response 200** — full cohort. `404` if missing. `400` if name is empty.

---

### 5. `DELETE /api/cohorts/:id` — Delete cohort

Deletes the cohort and all child rows (patients, conditions, observations, encounters, medications) in
dependency order inside one transaction.

**Response** — `204 No Content` on success. `404` if missing.

---

### 6. `POST /api/cohorts/:id/regenerate` — Re-roll patients

Deletes the cohort's existing patients (and their children), generates a fresh set with the same
parameters but a new seed (or one you supply). Returns the updated cohort.

**Optional body** — `{"seed": 12345}` to reproduce a previous roll.

**Response 200** — full cohort with new `seed`.

---

### 7. `POST /api/cohorts/:id/clone` — Duplicate cohort

Creates a new cohort row with the same parameters as the source, picks a new seed, and generates a
fresh set of patients into the new cohort.

**Optional body** — `{"name": "Custom name"}` (defaults to source name + " (copy)").

**Response 201** — the new cohort.

---

## Patients (read-only, nested under cohort)

### 8. `GET /api/cohorts/:id/patients` — Patient list

**Query params**
- `page` (default `0`), `page_size` (default `25`, max `200`)
- `sex` — filter to `M` or `F`
- `q` — substring match on given name, family name, or SYN ID

**Response 200**
```json
{
  "patients": [
    { "syn_id": "SYN-MUBO5G8L", "given_name": "Oliver", "family_name": "Lee",
      "birth_date": "1960-12-29", "sex": "M",
      "address_line": "443 Wilson Street", "city": "London",
      "region": "CA-ON", "postal_code": "C2Q 7N1" },
    ...
  ],
  "page": 0, "page_size": 25, "total": 50
}
```

---

### 9. `GET /api/cohorts/:id/patients/:syn_id` — Single patient

Full patient record plus the `conditions` array:

```json
{
  "syn_id": "SYN-MUBO5G8L", "given_name": "Oliver", ... ,
  "conditions": [
    { "code": "E78.5", "display": "Hyperlipidemia, unspecified", "onset_date": "2018-05-12" }
  ]
}
```

`404` if patient doesn't exist in that cohort.

---

### 10. `GET /api/cohorts/:id/patients/:syn_id/observations`

```json
{
  "observations": [
    { "code": "13457-7", "display": "LDL cholesterol (calculated)",
      "value": 200.13, "unit": "mg/dL", "observed_at": "2024-12-11" },
    ...
  ]
}
```

Codes are LOINC; units are UCUM.

---

### 11. `GET /api/cohorts/:id/patients/:syn_id/encounters`

```json
{
  "encounters": [
    { "encounter_type": "ambulatory", "reason": "Annual check-up",
      "start_date": "2025-03-16", "end_date": "2025-03-16" },
    ...
  ]
}
```

`encounter_type` is one of: `ambulatory`, `wellness`, `emergency`, `inpatient`.

---

### 12. `GET /api/cohorts/:id/patients/:syn_id/medications`

```json
{
  "medications": [
    { "code": "617312", "display": "Atorvastatin 20 MG Oral Tablet",
      "dosage": "20 mg PO daily", "start_date": "2018-08-01", "end_date": "" },
    ...
  ]
}
```

Codes are RxNorm; `end_date` is empty for active prescriptions.

---

## Stats (aggregations)

### 13. `GET /api/cohorts/:id/stats` — Overall stats

```json
{
  "patient_count": 25, "male_count": 11, "female_count": 14,
  "mean_age": 65.68,
  "oldest_birth_date": "1945-06-11",
  "youngest_birth_date": "1975-08-18",
  "observation_count": 461,
  "encounter_count": 79,
  "medication_count": 47
}
```

`mean_age` is computed via `julianday` math in SQL.

---

### 14. `GET /api/cohorts/:id/stats/age-distribution`

Returns 10-year buckets, only buckets with members:

```json
{
  "buckets": [
    { "bucket_start": 50, "bucket_end": 59, "count": 9 },
    { "bucket_start": 60, "bucket_end": 69, "count": 7 },
    { "bucket_start": 70, "bucket_end": 79, "count": 6 },
    { "bucket_start": 80, "bucket_end": 89, "count": 3 }
  ]
}
```

---

### 15. `GET /api/cohorts/:id/stats/condition-prevalence`

Per-condition counts plus observed prevalence (count / cohort_size):

```json
{
  "cohort_size": 25,
  "conditions": [
    { "code": "E78.5", "display": "Hyperlipidemia, unspecified",
      "count": 13, "prevalence": 0.52 },
    { "code": "I10", "display": "Essential (primary) hypertension",
      "count": 13, "prevalence": 0.52 },
    { "code": "E11", "display": "Type 2 diabetes mellitus",
      "count": 8, "prevalence": 0.32 }
  ]
}
```

Sorted by `count` desc. Observed prevalence will differ from the templates'
*baseline* prevalence — generation applies age modifiers and stochastic rolls.

---

## Export

### 16. `GET /api/cohorts/:id/export?format=...`

Three formats:

| `format=` | MIME | Content |
|---|---|---|
| `fhir-bundle` (default) | `application/fhir+json` | Single FHIR R4 `Bundle` of type `collection` with all resources for all patients |
| `ndjson` | `application/x-ndjson` | One FHIR resource per line, streamed |
| `csv` | `text/csv` | Flat patient demographics + pipe-joined condition codes |

Each response sets `Content-Disposition: attachment; filename="cohort_<id>.<ext>"`.

**CSV columns**
```
syn_id,given_name,family_name,sex,birth_date,city,region,postal_code,conditions
```

**Examples**
```bash
curl -o cohort1.json   'http://localhost:8080/api/cohorts/1/export?format=fhir-bundle'
curl -o cohort1.ndjson 'http://localhost:8080/api/cohorts/1/export?format=ndjson'
curl -o cohort1.csv    'http://localhost:8080/api/cohorts/1/export?format=csv'
```

---

### 17. `GET /api/cohorts/:id/patients/:syn_id/export`

FHIR R4 Bundle for a single patient (Patient + Conditions + Observations + Encounters + MedicationRequests).
Same FHIR shape as a slice of the cohort bundle.

`404` if patient not in cohort.

---

## Reference (configuration)

### 18. `GET /api/conditions` — Condition templates

Returns the 10 built-in ICD-10 condition templates, each with its associated observation specs and
medication specs:

```json
{
  "conditions": [
    {
      "code": "I10",
      "display": "Essential (primary) hypertension",
      "category": "Cardiovascular",
      "prevalence": 0.30,
      "onset_age_min": 35, "onset_age_max": 80,
      "observations": [
        { "code": "8480-6", "display": "Systolic blood pressure",
          "unit": "mm[Hg]", "min": 130.0, "max": 180.0 },
        ...
      ],
      "medications": [
        { "code": "314076", "display": "Lisinopril 10 MG Oral Tablet",
          "dosage": "10 mg PO daily" },
        ...
      ]
    },
    ...
  ]
}
```

`prevalence` is the **baseline** probability; the generator modulates it by patient age relative to
`onset_age_min`/`onset_age_max`.

---

### 19. `GET /api/regions` — Supported regions

```json
{
  "regions": [
    { "code": "CA-ON", "name": "Ontario", "country": "CA",
      "city_count": 6, "given_names_m": 10, "given_names_f": 10, "family_names": 10 },
    ...
  ]
}
```

Built-in regions: `CA-ON`, `CA-QC`, `US-NY`, `US-CA`, `UK-ENG`, `AU-NSW`.

---

### 20. `GET /api/health` — Health and version

```json
{
  "status": "ok",
  "service": "synthcohort",
  "version": "1.0.0",
  "uptime_seconds": 1247,
  "cohort_count": 3,
  "patient_count": 175,
  "phi_policy": "synthetic-only"
}
```

Used by the React UI's status bar and by Docker Compose's healthcheck.

---

## Status code summary

| Code | When |
|---|---|
| `200` | Successful read or update returning a body |
| `201` | Successful create (POST `/api/cohorts`, POST `/clone`) |
| `204` | Successful delete (no body) |
| `400` | Bad request body, validation failure, unknown region/condition |
| `404` | Cohort or patient not found |
| `500` | Unexpected server error (logged in container stdout) |

---

## CORS / preflight

The server registers a wildcard `OPTIONS` handler returning `204` with `Access-Control-Allow-*` headers
set to `*` / `GET,POST,PUT,DELETE,OPTIONS` / `Content-Type`. Same headers are echoed on every regular
response so browsers can hit the backend directly during local React dev (`vite dev` on `:5173`).
