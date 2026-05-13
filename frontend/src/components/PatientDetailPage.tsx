import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../api';
import type { Encounter, Medication, Observation, Patient } from '../types';

export function PatientDetailPage() {
  const { id, synId } = useParams();
  const cohortId = parseInt(id ?? '0', 10);

  const [patient, setPatient] = useState<Patient | null>(null);
  const [obs, setObs] = useState<Observation[]>([]);
  const [enc, setEnc] = useState<Encounter[]>([]);
  const [meds, setMeds] = useState<Medication[]>([]);
  const [err, setErr] = useState<string | null>(null);

  useEffect(() => {
    if (!synId) return;
    Promise.all([
      api.getPatient(cohortId, synId),
      api.getPatientObservations(cohortId, synId),
      api.getPatientEncounters(cohortId, synId),
      api.getPatientMedications(cohortId, synId),
    ])
      .then(([p, o, e, m]) => {
        setPatient(p);
        setObs(o.observations);
        setEnc(e.encounters);
        setMeds(m.medications);
      })
      .catch((e) => setErr(e.message));
  }, [cohortId, synId]);

  if (err) return <div className="error">{err}</div>;
  if (!patient || !synId) return <div className="muted">Loading…</div>;

  return (
    <>
      <Link to={`/cohorts/${cohortId}`} className="muted">← Back to cohort</Link>
      <div className="spread">
        <h1>{patient.given_name} {patient.family_name}</h1>
        <div className="actions">
          <span className="tag synth">synthetic</span>
          <a href={api.patientExportUrl(cohortId, synId)} target="_blank">
            <button className="secondary">Export FHIR Bundle</button>
          </a>
        </div>
      </div>
      <p className="muted">
        <code>{patient.syn_id}</code> · {patient.sex} · born {patient.birth_date} · {patient.city}, {patient.region} ·{' '}
        <code>{patient.postal_code}</code>
      </p>

      <div className="panel">
        <h2 style={{ marginTop: 0 }}>Conditions</h2>
        {!patient.conditions || patient.conditions.length === 0 ? (
          <div className="muted">No conditions.</div>
        ) : (
          <table>
            <thead><tr><th>Code</th><th>Display</th><th>Onset</th></tr></thead>
            <tbody>
              {patient.conditions.map((c) => (
                <tr key={c.code}><td><code>{c.code}</code></td><td>{c.display}</td><td>{c.onset_date}</td></tr>
              ))}
            </tbody>
          </table>
        )}
      </div>

      <div className="panel">
        <h2 style={{ marginTop: 0 }}>Observations ({obs.length})</h2>
        <table>
          <thead><tr><th>Date</th><th>Code</th><th>Display</th><th>Value</th><th>Unit</th></tr></thead>
          <tbody>
            {obs.map((o, i) => (
              <tr key={i}>
                <td>{o.observed_at}</td>
                <td><code>{o.code}</code></td>
                <td>{o.display}</td>
                <td className="right">{o.value.toFixed(2)}</td>
                <td><code>{o.unit}</code></td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="panel">
        <h2 style={{ marginTop: 0 }}>Encounters ({enc.length})</h2>
        <table>
          <thead><tr><th>Type</th><th>Reason</th><th>Start</th><th>End</th></tr></thead>
          <tbody>
            {enc.map((e, i) => (
              <tr key={i}>
                <td><span className="tag">{e.encounter_type}</span></td>
                <td>{e.reason}</td>
                <td>{e.start_date}</td>
                <td>{e.end_date || <span className="muted">—</span>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="panel">
        <h2 style={{ marginTop: 0 }}>Medications ({meds.length})</h2>
        <table>
          <thead><tr><th>Code</th><th>Display</th><th>Dosage</th><th>Start</th></tr></thead>
          <tbody>
            {meds.map((m, i) => (
              <tr key={i}>
                <td><code>{m.code}</code></td>
                <td>{m.display}</td>
                <td>{m.dosage}</td>
                <td>{m.start_date}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
