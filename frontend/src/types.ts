export interface Cohort {
  id: number;
  name: string;
  size: number;
  age_min: number;
  age_max: number;
  sex_ratio: number;
  conditions: string[];
  region: string;
  seed: number;
  created_at: string;
  summary?: CohortSummary;
}

export interface CohortSummary {
  patient_count: number;
  male_count: number;
  female_count: number;
}

export interface CohortsListResponse {
  cohorts: Cohort[];
  page: number;
  page_size: number;
  total: number;
}

export interface Patient {
  syn_id: string;
  given_name: string;
  family_name: string;
  birth_date: string;
  sex: 'M' | 'F';
  address_line: string;
  city: string;
  region: string;
  postal_code: string;
  conditions?: PatientCondition[];
}

export interface PatientCondition {
  code: string;
  display: string;
  onset_date: string;
}

export interface PatientsListResponse {
  patients: Patient[];
  page: number;
  page_size: number;
  total: number;
}

export interface Observation {
  code: string;
  display: string;
  value: number;
  unit: string;
  observed_at: string;
}

export interface Encounter {
  encounter_type: string;
  reason: string;
  start_date: string;
  end_date: string;
}

export interface Medication {
  code: string;
  display: string;
  dosage: string;
  start_date: string;
  end_date: string;
}

export interface ConditionTemplate {
  code: string;
  display: string;
  category: string;
  prevalence: number;
  onset_age_min: number;
  onset_age_max: number;
  observations: { code: string; display: string; unit: string; min: number; max: number }[];
  medications: { code: string; display: string; dosage: string }[];
}

export interface Region {
  code: string;
  name: string;
  country: string;
  city_count: number;
  given_names_m: number;
  given_names_f: number;
  family_names: number;
}

export interface CohortStats {
  patient_count: number;
  male_count: number;
  female_count: number;
  mean_age: number;
  oldest_birth_date: string;
  youngest_birth_date: string;
  observation_count: number;
  encounter_count: number;
  medication_count: number;
}

export interface AgeBucket {
  bucket_start: number;
  bucket_end: number;
  count: number;
}

export interface ConditionPrevalenceRow {
  code: string;
  display: string;
  count: number;
  prevalence: number;
}

export interface HealthResponse {
  status: string;
  service: string;
  version: string;
  uptime_seconds: number;
  cohort_count: number;
  patient_count: number;
  phi_policy: string;
}

export interface NewCohortRequest {
  name: string;
  size: number;
  age_min: number;
  age_max: number;
  sex_ratio: number;
  conditions: string[];
  region: string;
  seed?: number;
}
