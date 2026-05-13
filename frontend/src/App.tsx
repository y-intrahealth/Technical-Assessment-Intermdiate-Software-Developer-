import { NavLink, Route, Routes } from 'react-router-dom';
import { useEffect, useState } from 'react';
import { api } from './api';
import type { HealthResponse } from './types';
import { CohortListPage } from './components/CohortListPage';
import { CohortDetailPage } from './components/CohortDetailPage';
import { PatientDetailPage } from './components/PatientDetailPage';

export default function App() {
  const [health, setHealth] = useState<HealthResponse | null>(null);

  useEffect(() => {
    api.health().then(setHealth).catch(() => setHealth(null));
    const t = setInterval(() => api.health().then(setHealth).catch(() => {}), 15000);
    return () => clearInterval(t);
  }, []);

  return (
    <div className="app">
      <header className="topbar">
        <div className="brand">
          <NavLink to="/" end>
            <span className="brand-name">SynthCohort</span>
            <span className="brand-tag">synthetic patient fixtures</span>
          </NavLink>
        </div>
        <div className="status">
          {health ? (
            <>
              <span className="dot ok" /> v{health.version} · {health.cohort_count} cohorts ·{' '}
              {health.patient_count} patients · {health.phi_policy}
            </>
          ) : (
            <>
              <span className="dot bad" /> backend unreachable
            </>
          )}
        </div>
      </header>

      <main>
        <Routes>
          <Route path="/" element={<CohortListPage />} />
          <Route path="/cohorts/:id" element={<CohortDetailPage />} />
          <Route path="/cohorts/:id/patients/:synId" element={<PatientDetailPage />} />
        </Routes>
      </main>

      <footer>
        <small>
          All generated records are synthetic. <code>SYN-</code> prefix on every ID;{' '}
          <code>meta.tag.code = synthetic</code> on every FHIR resource.
        </small>
      </footer>
    </div>
  );
}
