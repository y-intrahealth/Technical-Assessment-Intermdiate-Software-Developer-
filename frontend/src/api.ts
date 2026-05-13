import type {
  Cohort,
  CohortsListResponse,
  Patient,
  PatientsListResponse,
  Observation,
  Encounter,
  Medication,
  ConditionTemplate,
  Region,
  CohortStats,
  AgeBucket,
  ConditionPrevalenceRow,
  HealthResponse,
  NewCohortRequest,
} from './types';

const BASE = '';

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(BASE + path, {
    headers: { 'Content-Type': 'application/json', ...(init?.headers ?? {}) },
    ...init,
  });
  if (!res.ok) {
    let msg = `HTTP ${res.status}`;
    try {
      const body = await res.json();
      if (body?.error) msg = body.error;
    } catch {}
    throw new Error(msg);
  }
  if (res.status === 204) return undefined as T;
  return res.json() as Promise<T>;
}

export const api = {
  listCohorts: (page = 0, pageSize = 50) =>
    request<CohortsListResponse>(`/api/cohorts?page=${page}&page_size=${pageSize}`),

  getCohort: (id: number) => request<Cohort>(`/api/cohorts/${id}`),

  createCohort: (body: NewCohortRequest) =>
    request<Cohort>('/api/cohorts', { method: 'POST', body: JSON.stringify(body) }),

  updateCohort: (id: number, name: string) =>
    request<Cohort>(`/api/cohorts/${id}`, { method: 'PUT', body: JSON.stringify({ name }) }),

  deleteCohort: (id: number) =>
    request<void>(`/api/cohorts/${id}`, { method: 'DELETE' }),

  regenerateCohort: (id: number, seed?: number) =>
    request<Cohort>(`/api/cohorts/${id}/regenerate`, {
      method: 'POST',
      body: JSON.stringify(seed ? { seed } : {}),
    }),

  cloneCohort: (id: number, name?: string) =>
    request<Cohort>(`/api/cohorts/${id}/clone`, {
      method: 'POST',
      body: JSON.stringify(name ? { name } : {}),
    }),

  listPatients: (cohortId: number, opts: { page?: number; pageSize?: number; sex?: string; q?: string } = {}) => {
    const params = new URLSearchParams();
    if (opts.page !== undefined) params.set('page', String(opts.page));
    if (opts.pageSize !== undefined) params.set('page_size', String(opts.pageSize));
    if (opts.sex) params.set('sex', opts.sex);
    if (opts.q) params.set('q', opts.q);
    return request<PatientsListResponse>(`/api/cohorts/${cohortId}/patients?${params}`);
  },

  getPatient: (cohortId: number, synId: string) =>
    request<Patient>(`/api/cohorts/${cohortId}/patients/${synId}`),

  getPatientObservations: (cohortId: number, synId: string) =>
    request<{ observations: Observation[] }>(`/api/cohorts/${cohortId}/patients/${synId}/observations`),

  getPatientEncounters: (cohortId: number, synId: string) =>
    request<{ encounters: Encounter[] }>(`/api/cohorts/${cohortId}/patients/${synId}/encounters`),

  getPatientMedications: (cohortId: number, synId: string) =>
    request<{ medications: Medication[] }>(`/api/cohorts/${cohortId}/patients/${synId}/medications`),

  getStats: (cohortId: number) =>
    request<CohortStats>(`/api/cohorts/${cohortId}/stats`),

  getAgeDistribution: (cohortId: number) =>
    request<{ buckets: AgeBucket[] }>(`/api/cohorts/${cohortId}/stats/age-distribution`),

  getConditionPrevalence: (cohortId: number) =>
    request<{ cohort_size: number; conditions: ConditionPrevalenceRow[] }>(
      `/api/cohorts/${cohortId}/stats/condition-prevalence`,
    ),

  cohortExportUrl: (cohortId: number, format: 'fhir-bundle' | 'ndjson' | 'csv') =>
    `${BASE}/api/cohorts/${cohortId}/export?format=${format}`,

  patientExportUrl: (cohortId: number, synId: string) =>
    `${BASE}/api/cohorts/${cohortId}/patients/${synId}/export`,

  listConditions: () => request<{ conditions: ConditionTemplate[] }>('/api/conditions'),

  listRegions: () => request<{ regions: Region[] }>('/api/regions'),

  health: () => request<HealthResponse>('/api/health'),
};
