import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { api } from '../api';
import type { Cohort, ConditionTemplate, Region } from '../types';

export function CohortListPage() {
  const [cohorts, setCohorts] = useState<Cohort[]>([]);
  const [conditions, setConditions] = useState<ConditionTemplate[]>([]);
  const [regions, setRegions] = useState<Region[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const reload = () => {
    api.listCohorts().then((r) => setCohorts(r.cohorts)).catch((e) => setError(e.message));
  };

  useEffect(() => {
    Promise.all([api.listCohorts(), api.listConditions(), api.listRegions()])
      .then(([cohortRes, condRes, regRes]) => {
        setCohorts(cohortRes.cohorts);
        setConditions(condRes.conditions);
        setRegions(regRes.regions);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  if (loading) return <div className="muted">Loading…</div>;

  return (
    <>
      <h1>Cohorts</h1>
      {error && <div className="error">{error}</div>}

      <CreateCohortForm
        conditions={conditions}
        regions={regions}
        onCreated={(c) => {
          setCohorts((curr) => [c, ...curr]);
        }}
      />

      <div className="panel">
        <div className="spread">
          <h2 style={{ margin: 0 }}>Existing cohorts ({cohorts.length})</h2>
        </div>
        {cohorts.length === 0 ? (
          <div className="muted">No cohorts yet. Create one above to generate a synthetic population.</div>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Name</th>
                <th>Size</th>
                <th>Age</th>
                <th>Region</th>
                <th>Conditions</th>
                <th>Created</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {cohorts.map((c) => (
                <tr key={c.id}>
                  <td>
                    <Link to={`/cohorts/${c.id}`}>{c.name}</Link>
                  </td>
                  <td>{c.size}</td>
                  <td>
                    {c.age_min}–{c.age_max}
                  </td>
                  <td>{c.region}</td>
                  <td>
                    {c.conditions.length === 0 ? (
                      <span className="muted">—</span>
                    ) : (
                      c.conditions.map((cd) => <span key={cd} className="tag">{cd}</span>)
                    )}
                  </td>
                  <td className="muted">{c.created_at}</td>
                  <td className="right">
                    <button
                      className="danger"
                      onClick={async () => {
                        if (!confirm(`Delete cohort "${c.name}"?`)) return;
                        await api.deleteCohort(c.id);
                        reload();
                      }}
                    >
                      Delete
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </>
  );
}

function CreateCohortForm(props: {
  conditions: ConditionTemplate[];
  regions: Region[];
  onCreated: (c: Cohort) => void;
}) {
  const nav = useNavigate();
  const [name, setName] = useState('My cohort');
  const [size, setSize] = useState(50);
  const [ageMin, setAgeMin] = useState(40);
  const [ageMax, setAgeMax] = useState(80);
  const [sexRatio, setSexRatio] = useState(0.5);
  const [region, setRegion] = useState('CA-ON');
  const [selected, setSelected] = useState<Set<string>>(new Set(['I10', 'E11']));
  const [submitting, setSubmitting] = useState(false);
  const [err, setErr] = useState<string | null>(null);

  const toggle = (code: string) => {
    setSelected((curr) => {
      const next = new Set(curr);
      if (next.has(code)) next.delete(code);
      else next.add(code);
      return next;
    });
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setErr(null);
    try {
      const created = await api.createCohort({
        name,
        size,
        age_min: ageMin,
        age_max: ageMax,
        sex_ratio: sexRatio,
        conditions: [...selected],
        region,
      });
      props.onCreated(created);
      nav(`/cohorts/${created.id}`);
    } catch (e: any) {
      setErr(e.message);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <form className="panel" onSubmit={submit}>
      <h2 style={{ marginTop: 0 }}>New cohort</h2>
      {err && <div className="error" style={{ marginBottom: 12 }}>{err}</div>}
      <div className="row">
        <div>
          <label>Name</label>
          <input value={name} onChange={(e) => setName(e.target.value)} />
        </div>
        <div>
          <label>Size</label>
          <input
            type="number"
            value={size}
            min={1}
            max={5000}
            onChange={(e) => setSize(parseInt(e.target.value || '0', 10))}
          />
        </div>
        <div>
          <label>Region</label>
          <select value={region} onChange={(e) => setRegion(e.target.value)}>
            {props.regions.map((r) => (
              <option key={r.code} value={r.code}>
                {r.name} ({r.code})
              </option>
            ))}
          </select>
        </div>
      </div>
      <div className="row">
        <div>
          <label>Min age</label>
          <input
            type="number"
            value={ageMin}
            min={0}
            max={120}
            onChange={(e) => setAgeMin(parseInt(e.target.value || '0', 10))}
          />
        </div>
        <div>
          <label>Max age</label>
          <input
            type="number"
            value={ageMax}
            min={0}
            max={120}
            onChange={(e) => setAgeMax(parseInt(e.target.value || '0', 10))}
          />
        </div>
        <div>
          <label>Sex ratio (M proportion, 0–1)</label>
          <input
            type="number"
            value={sexRatio}
            step={0.05}
            min={0}
            max={1}
            onChange={(e) => setSexRatio(parseFloat(e.target.value || '0'))}
          />
        </div>
      </div>
      <h3>Condition templates ({selected.size} selected)</h3>
      <div className="checkbox-grid">
        {props.conditions.map((c) => (
          <label key={c.code} className={selected.has(c.code) ? 'checked' : ''}>
            <input type="checkbox" checked={selected.has(c.code)} onChange={() => toggle(c.code)} />
            <span>
              <strong>{c.code}</strong> — {c.display}
              <span className="cond-meta">
                {c.category} · base prevalence {(c.prevalence * 100).toFixed(0)}% · onset {c.onset_age_min}–
                {c.onset_age_max}
              </span>
            </span>
          </label>
        ))}
      </div>
      <div style={{ marginTop: 16 }}>
        <button type="submit" disabled={submitting}>
          {submitting ? 'Generating…' : 'Create & generate'}
        </button>
      </div>
    </form>
  );
}
