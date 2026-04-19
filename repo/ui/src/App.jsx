import { useState, useEffect } from 'react';

const API = import.meta.env.VITE_API_URL || 'http://localhost:3001';

const s = {
  app: { fontFamily: 'sans-serif', maxWidth: 800, margin: '0 auto', padding: 24 },
  h1: { marginBottom: 8 },
  nav: { display: 'flex', gap: 8, marginBottom: 24 },
  btn: { padding: '8px 16px', cursor: 'pointer', border: '1px solid #ccc', borderRadius: 4, background: '#f5f5f5' },
  btnActive: { padding: '8px 16px', cursor: 'pointer', border: '1px solid #0070f3', borderRadius: 4, background: '#0070f3', color: '#fff' },
  btnDanger: { padding: '8px 16px', cursor: 'pointer', border: '1px solid #e00', borderRadius: 4, background: '#e00', color: '#fff' },
  card: { border: '1px solid #e0e0e0', borderRadius: 8, padding: 20, marginBottom: 16 },
  input: { display: 'block', width: '100%', padding: '8px 10px', marginBottom: 12, border: '1px solid #ccc', borderRadius: 4, boxSizing: 'border-box' },
  row: { display: 'flex', gap: 24, flexWrap: 'wrap' },
  stat: { flex: 1, minWidth: 160, border: '1px solid #e0e0e0', borderRadius: 8, padding: 20, textAlign: 'center' },
  statNum: { fontSize: 36, fontWeight: 700, margin: '8px 0' },
  ok: { color: 'green' },
  err: { color: 'red' },
  info: { color: '#555', marginTop: 8 },
};

function HealthTab() {
  const [status, setStatus] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    fetch(`${API}/health`)
      .then(r => r.json())
      .then(setStatus)
      .catch(e => setError(e.message));
  }, []);

  return (
    <div style={s.card}>
      <h2>Server Health</h2>
      {error && <p style={s.err}>Error: {error}</p>}
      {status && (
        <>
          <p style={status.status === 'ok' ? s.ok : s.err}>
            Status: <strong>{status.status}</strong>
          </p>
          <pre style={{ background: '#f5f5f5', padding: 12, borderRadius: 4, overflow: 'auto' }}>
            {JSON.stringify(status, null, 2)}
          </pre>
        </>
      )}
      {!status && !error && <p style={s.info}>Loading...</p>}
    </div>
  );
}

function LoginTab({ onLogin }) {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(false);

  const handleSubmit = async (e) => {
    e.preventDefault();
    setLoading(true);
    setError(null);
    try {
      const r = await fetch(`${API}/api/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ username, password }),
      });
      const data = await r.json();
      if (!r.ok) throw new Error(data.message || 'Login failed');
      const token = data.data?.token ?? data.token;
      localStorage.setItem('token', token);
      onLogin(token);
    } catch (e) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div style={s.card}>
      <h2>Login</h2>
      {error && <p style={s.err}>{error}</p>}
      <form onSubmit={handleSubmit}>
        <input style={s.input} placeholder="Username" value={username} onChange={e => setUsername(e.target.value)} required />
        <input style={s.input} type="password" placeholder="Password" value={password} onChange={e => setPassword(e.target.value)} required />
        <button style={s.btnActive} type="submit" disabled={loading}>
          {loading ? 'Logging in...' : 'Login'}
        </button>
      </form>
    </div>
  );
}

function DashboardTab({ token, onLogout }) {
  const [counts, setCounts] = useState({ courses: null, suppliers: null, clockins: null });
  const [error, setError] = useState(null);

  const headers = { Authorization: `Bearer ${token}` };

  useEffect(() => {
    const fetches = [
      fetch(`${API}/api/courses`, { headers }).then(r => r.json()),
      fetch(`${API}/api/suppliers`, { headers }).then(r => r.json()),
      fetch(`${API}/api/clockin/history`, { headers }).then(r => r.json()),
    ];
    Promise.all(fetches)
      .then(([courses, suppliers, clockins]) => {
        setCounts({
          courses: Array.isArray(courses) ? courses.length : (courses?.data?.length ?? '?'),
          suppliers: Array.isArray(suppliers) ? suppliers.length : (suppliers?.data?.length ?? '?'),
          clockins: Array.isArray(clockins) ? clockins.length : (clockins?.data?.length ?? '?'),
        });
      })
      .catch(e => setError(e.message));
  }, [token]);

  return (
    <div style={s.card}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 20 }}>
        <h2 style={{ margin: 0 }}>Dashboard</h2>
        <button style={s.btnDanger} onClick={onLogout}>Logout</button>
      </div>
      {error && <p style={s.err}>Error loading data: {error}</p>}
      <div style={s.row}>
        {[['Courses', counts.courses], ['Suppliers', counts.suppliers], ['Clock-ins', counts.clockins]].map(([label, val]) => (
          <div key={label} style={s.stat}>
            <div>{label}</div>
            <div style={s.statNum}>{val === null ? '...' : val}</div>
          </div>
        ))}
      </div>
    </div>
  );
}

export default function App() {
  const [tab, setTab] = useState('health');
  const [token, setToken] = useState(() => localStorage.getItem('token') || null);

  const handleLogin = (t) => { setToken(t); setTab('dashboard'); };
  const handleLogout = () => { localStorage.removeItem('token'); setToken(null); setTab('login'); };

  const tabs = ['health', 'login', 'dashboard'];

  return (
    <div style={s.app}>
      <h1 style={s.h1}>MeridianOps Admin</h1>
      <nav style={s.nav}>
        {tabs.map(t => (
          <button key={t} style={tab === t ? s.btnActive : s.btn} onClick={() => setTab(t)}>
            {t.charAt(0).toUpperCase() + t.slice(1)}
          </button>
        ))}
      </nav>
      {tab === 'health' && <HealthTab />}
      {tab === 'login' && <LoginTab onLogin={handleLogin} />}
      {tab === 'dashboard' && (
        token
          ? <DashboardTab token={token} onLogout={handleLogout} />
          : <div style={s.card}><p>Please <button style={s.btn} onClick={() => setTab('login')}>login</button> first.</p></div>
      )}
    </div>
  );
}
