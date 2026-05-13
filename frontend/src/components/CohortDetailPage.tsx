import { useEffect, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Legend,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { api } from '../api';
import type { AgeBucket, Cohort, ConditionPrevalenceRow, CohortStats, Patient } from '../types';

const SEX_COLORS = ['#4ea1ff', '#f0883e'];
const COND_COLORS = ['#4ea1ff', '#7ee787', '#f0883e', '#d2a8ff', '#79c0ff', '#ff7b72', '#ffa657', '#a5d6ff', '#56d364', '#ffdfb6'];

export function CohortDetailPage() {
  const { id } = useParams();
  const nav = useNavigate();
  const cohortId = parseInt(id ?? '0', 10);

  const [cohort, setCohort] = useState<Cohort | null>(null);
  const [stats, setStats] = useState<CohortStats | null>(null);
  const [ages, setAges] = useState<AgeBucket[]>([]);
  const [prevalence, setPrevalence] = useState<ConditionPrevalenceRow[]>([]);
  const [patients, setPatients] = useState<Patient[]>([]);
  const [patientTotal, setPatientTotal] = useState(0);
  const [page, setPage] = useState(0);
  const [sex, setSex] = useState<string>('');
  const [q, setQ] = useState('');
  const [err, setErr] = useState<string | null>(null);

  const loadAll = () =>
    Promise.all([
      api.getCohort(cohortId),
      api.getStats(cohortId),
      api.getAgeDistribution(cohortId),
      api.getConditionPrevalence(cohortId),
    ])
      .then(([c, s, a, p]) => {
        setCohort(c);
        setStats(s);
        setAges(a.buckets);
        setPrevalence(p.conditions);
      })
      .catch((e) => setErr(e.message));

  useEffect(() => { loadAll(); }, [cohortId]);

  useEffect(() => {
    api.listPatients(cohortId, { page, pageSize: 25, sex, q })
      .then((r) => { setPatients(r.patients); setPatientTotal(r.total); })
      .catch((e) => setErr(e.message));
  }, [cohortId, page, sex, q]);

  if (!cohort || !stats) return <div className="muted">Loading…</div>;

  return (
    <>
      <Link to="/" className="muted">← All cohorts</Link>
      <div className="spread">
        <h1 style={{ marginBottom: 0 }}>{cohort.name}</h1>
        <div className="actions">
          <button className="secondary" onClick={async () => {
            const newName = prompt('Rename to:', cohort.name);
            if (newName) { await api.updateCohort(cohortId, newName); loadAll(); }
          }}>Rename</button>
          <button className="secondary" onClick={async () => {
            if (!confirm('Re-roll all patients with a new seed?')) return;
            await api.regenerateCohort(cohortId);
            loadAll();
          }}>Regenerate</button>
          <button className="secondary" onClick={async () => {
            const newName = prompt('Clone name:', cohort.name + ' (copy)') ?? undefined;
            const cloned = await api.cloneCohort(cohortId, newName);
            nav(`/cohorts/${cloned.id}`);
          }}>Clone</button>
          <a className="secondary" href={api.cohortExportUrl(cohortId, 'fhir-bundle')} target="_blank">
            <button className="secondary">FHIR Bundle</button>
          </a>
          <a className="secondary" href={api.cohortExportUrl(cohortId, 'ndjson')} target="_blank">
            <button className="secondary">NDJSON</button>
          </a>
          <a className="secondary" href={api.cohortExportUrl(cohortId, 'csv')} target="_blank">
            <button className="secondary">CSV</button>
          </a>
        </div>
      </div>
      <p className="muted">
        <span className="tag synth">synthetic</span>
        seed: <code>{cohort.seed}</code> · region: {cohort.region} · age {cohort.age_min}–{cohort.age_max} · sex ratio (M):{' '}
        {cohort.sex_ratio.toFixed(2)} · conditions: {cohort.conditions.length === 0 ? '—' : cohort.conditions.join(', ')}
      </p>
      {err && <div className="error">{err}</div>}

      <h2>Summary</h2>
      <div className="stat-grid">
        <Stat lbl="Patients" num={stats.patient_count} />
        <Stat lbl="Male / Female" num={`${stats.male_count} / ${stats.female_count}`} />
        <Stat lbl="Mean age" num={stats.mean_age.toFixed(1)} />
        <Stat lbl="Observations" num={stats.observation_count} />
        <Stat lbl="Encounters" num={stats.encounter_count} />
        <Stat lbl="Medications" num={stats.medication_count} />
      </div>

      <div className="row" style={{ marginTop: 24 }}>
        <div className="panel">
          <h2 style={{ marginTop: 0 }}>Age distribution</h2>
          <div className="chart-wrap">
            <ResponsiveContainer>
              <BarChart data={ages.map((b) => ({ bucket: `${b.bucket_start}–${b.bucket_end}`, count: b.count }))}>
                <CartesianGrid strokeDasharray="3 3" stroke="#262b36" />
                <XAxis dataKey="bucket" stroke="#8b95a7" />
                <YAxis stroke="#8b95a7" allowDecimals={false} />
                <Tooltip contentStyle={{ background: '#161a22', border: '1px solid #262b36' }} />
                <Bar dataKey="count" fill="#4ea1ff" />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
        <div className="panel">
          <h2 style={{ marginTop: 0 }}>Sex distribution</h2>
          <div className="chart-wrap">
            <ResponsiveContainer>
              <PieChart>
                <Pie
                  data={[
                    { name: 'Male', value: stats.male_count },
                    { name: 'Female', value: stats.female_count },
                  ]}
                  dataKey="value"
                  nameKey="name"
                  outerRadius={90}
                  label
                >
                  {SEX_COLORS.map((c) => <Cell key={c} fill={c} />)}
                </Pie>
                <Tooltip contentStyle={{ background: '#161a22', border: '1px solid #262b36' }} />
                <Legend />
              </PieChart>
            </ResponsiveContainer>
          </div>
        </div>
      </div>

      <div className="panel">
        <h2 style={{ marginTop: 0 }}>Condition prevalence (observed in cohort)</h2>
        {prevalence.length === 0 ? (
          <div className="muted">No conditions assigned. Add condition templates to the cohort definition.</div>
        ) : (
          <div className="chart-wrap" style={{ height: Math.max(220, prevalence.length * 36) }}>
            <ResponsiveContainer>
              <BarChart
                layout="vertical"
                data={prevalence.map((p) => ({ ...p, pct: +(p.prevalence * 100).toFixed(1) }))}
                margin={{ left: 80 }}
              >
                <CartesianGrid strokeDasharray="3 3" stroke="#262b36" />
                <XAxis type="number" stroke="#8b95a7" unit="%" />
                <YAxis type="category" dataKey="code" stroke="#8b95a7" width={70} />
                <Tooltip contentStyle={{ background: '#161a22', border: '1px solid #262b36' }} />
                <Bar dataKey="pct" name="prevalence (%)">
                  {prevalence.map((_, i) => <Cell key={i} fill={COND_COLORS[i % COND_COLORS.length]} />)}
                </Bar>
              </BarChart>
            </ResponsiveContainer>
          </div>
        )}
      </div>

      <div className="panel">
        <div className="spread">
          <h2 style={{ margin: 0 }}>Patients ({patientTotal})</h2>
          <div className="row" style={{ flex: 0 }}>
            <select value={sex} onChange={(e) => { setPage(0); setSex(e.target.value); }} style={{ width: 'auto' }}>
              <option value="">All sexes</option>
              <option value="M">Male only</option>
              <option value="F">Female only</option>
            </select>
            <input
              placeholder="search name / SYN-…"
              value={q}
              onChange={(e) => { setPage(0); setQ(e.target.value); }}
              style={{ width: 240 }}
            />
          </div>
        </div>
        <table>
          <thead>
            <tr>
              <th>SYN ID</th><th>Name</th><th>Sex</th><th>Birth date</th><th>City</th><th>Postal</th>
            </tr>
          </thead>
          <tbody>
            {patients.map((p) => (
              <tr key={p.syn_id}>
                <td><Link to={`/cohorts/${cohortId}/patients/${p.syn_id}`}><code>{p.syn_id}</code></Link></td>
                <td>{p.given_name} {p.family_name}</td>
                <td>{p.sex}</td>
                <td>{p.birth_date}</td>
                <td>{p.city}</td>
                <td><code>{p.postal_code}</code></td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="pagination">
          <button disabled={page === 0} onClick={() => setPage((p) => p - 1)}>← Prev</button>
          <span className="muted">Page {page + 1} / {Math.max(1, Math.ceil(patientTotal / 25))}</span>
          <button disabled={(page + 1) * 25 >= patientTotal} onClick={() => setPage((p) => p + 1)}>Next →</button>
        </div>
      </div>
    </>
  );
}

function Stat(props: { lbl: string; num: string | number }) {
  return (
    <div className="stat">
      <div className="num">{props.num}</div>
      <div className="lbl">{props.lbl}</div>
    </div>
  );
}
