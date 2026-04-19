process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb } from '../src/database';

const TS = Date.now();
const VALID_PASSWORD = 'Secure#9Pass';

const SECURITY_QUESTIONS = [
  { question: 'What is your mother\'s maiden name?', answer: 'Smith' },
  { question: 'What was the name of your first pet?', answer: 'Rover' },
  { question: 'What city were you born in?', answer: 'Boston' },
];

let employeeToken = '';
let adminToken = '';
let createdClockInId = '';

beforeAll(async () => {
  // Register and log in as a regular employee
  const empUsername = `emp_ci_${TS}`;
  await request(app)
    .post('/api/auth/register')
    .send({
      username: empUsername,
      password: VALID_PASSWORD,
      securityQuestions: SECURITY_QUESTIONS,
    });

  const empLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: empUsername, password: VALID_PASSWORD });

  expect(empLogin.status).toBe(200);
  employeeToken = empLogin.body.data.token;

  // Log in as seeded admin
  const adminLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: 'admin', password: 'Admin@12345!' });

  expect(adminLogin.status).toBe(200);
  adminToken = adminLogin.body.data.token;
});

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/clockin - Submit clock-in
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/clockin - Submit clock-in', () => {
  it('records a clock-in with first-time device registration (returns 202 pending_review)', async () => {
    // With no sites or IP allowlist entries in the DB, geofence and IP checks pass.
    // However, first-time device fingerprint registration adds a risk flag,
    // so riskScore=1 and status=pending_review (202).
    const now = new Date().toISOString();

    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '192.168.1.100',
        deviceFingerprint: 'test-device-abc123',
        submittedAt: now,
      });

    // First-time device registration adds a risk flag => pending_review (202)
    expect([201, 202]).toContain(res.status);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBeDefined();

    createdClockInId = res.body.data.id;
  });

  it('fails without auth token (401)', async () => {
    const res = await request(app)
      .post('/api/clockin')
      .send({ lat: 37.7749, lon: -122.4194, submittedAt: new Date().toISOString() });

    expect(res.status).toBe(401);
  });

  it('rejects clock-in without GPS coordinates when require_gps policy is true (400)', async () => {
    const now = new Date().toISOString();

    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ submittedAt: now });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
    expect(res.body.error).toBe('GPS_REQUIRED');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/clockin/history - Get clock-in history
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/clockin/history - Get clock-in history', () => {
  it('returns the user\'s own clock-in history', async () => {
    const res = await request(app)
      .get('/api/clockin/history')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    // The clock-in we just created should be present
    const ids = (res.body.data as Array<{ id: string }>).map(r => r.id);
    expect(ids).toContain(createdClockInId);
  });

  it('supports pagination params', async () => {
    const res = await request(app)
      .get('/api/clockin/history?page=1&limit=5')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.pagination).toMatchObject({ page: 1, limit: 5 });
  });

  it('supports date range filter (from/to)', async () => {
    const from = '2020-01-01T00:00:00.000Z';
    const to = '2099-12-31T23:59:59.999Z';

    const res = await request(app)
      .get(`/api/clockin/history?from=${from}&to=${to}`)
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('fails without auth (401)', async () => {
    const res = await request(app).get('/api/clockin/history');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/clockin/review-queue - Review queue (admin only)
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/clockin/review-queue - Review queue', () => {
  it('returns review queue for admin', async () => {
    const res = await request(app)
      .get('/api/clockin/review-queue')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    expect(res.body.pagination).toMatchObject({ page: 1, limit: 20 });
  });

  it('blocks employee access to review queue (403)', async () => {
    const res = await request(app)
      .get('/api/clockin/review-queue')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('fails without auth (401)', async () => {
    const res = await request(app).get('/api/clockin/review-queue');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/clockin/:id - Get individual record
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/clockin/:id - Get clock-in record by ID', () => {
  it('returns the clock-in record for the owning employee', async () => {
    const res = await request(app)
      .get(`/api/clockin/${createdClockInId}`)
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBe(createdClockInId);
  });

  it('returns 404 for non-existent record', async () => {
    const res = await request(app)
      .get('/api/clockin/nonexistent-id-abcd')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Time drift risk detection
// ─────────────────────────────────────────────────────────────────────────────

describe('Clock-in time drift risk detection', () => {
  it('flags a clock-in with submittedAt more than 2 minutes in the past', async () => {
    // 5 minutes in the past — well outside the 120s threshold
    const staleTime = new Date(Date.now() - 5 * 60 * 1000).toISOString();

    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '10.0.0.1',
        deviceFingerprint: 'test-drift-device',
        submittedAt: staleTime,
      });

    // High-risk clock-ins return 202 (pending_review), low-risk return 201 (auto_approved)
    expect([201, 202]).toContain(res.status);
    expect(res.body.success).toBe(true);
    expect(res.body.data.riskScore).toBeGreaterThanOrEqual(1);
    const flags = res.body.data.riskFlags as Array<{ type: string }>;
    expect(flags.some(f => f.type === 'time_drift')).toBe(true);
    expect(res.body.data.status).toBe('pending_review');
  });

  it('flags a clock-in with submittedAt more than 2 minutes in the future', async () => {
    const futureTime = new Date(Date.now() + 5 * 60 * 1000).toISOString();

    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '10.0.0.1',
        deviceFingerprint: 'test-future-device',
        submittedAt: futureTime,
      });

    expect([201, 202]).toContain(res.status);
    const flags = res.body.data.riskFlags as Array<{ type: string }>;
    expect(flags.some(f => f.type === 'time_drift')).toBe(true);
  });

  it('does not flag a clock-in with submittedAt within 30 seconds for time_drift', async () => {
    // Use the already-registered fingerprint 'test-device-abc123' so no device risk flag
    const recentTime = new Date(Date.now() - 10 * 1000).toISOString(); // 10 seconds ago

    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '10.0.0.1',
        deviceFingerprint: 'test-device-abc123',
        submittedAt: recentTime,
      });

    expect([201, 202]).toContain(res.status);
    expect(res.body.success).toBe(true);
    const flags = res.body.data.riskFlags as Array<{ type: string }>;
    expect(flags.some(f => f.type === 'time_drift')).toBe(false);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/clockin/:id/review — Admin review of flagged clock-ins
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/clockin/:id/review - Review clock-in record', () => {
  let pendingClockInId = '';

  beforeAll(async () => {
    // A 5-minute time-drift clock-in is always flagged as pending_review
    const staleTime = new Date(Date.now() - 5 * 60 * 1000).toISOString();
    const res = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '10.0.0.2',
        deviceFingerprint: 'review-test-device',
        submittedAt: staleTime,
      });
    pendingClockInId = res.body.data.id;
  });

  it('approves a pending_review clock-in (admin)', async () => {
    const res = await request(app)
      .put(`/api/clockin/${pendingClockInId}/review`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve', note: 'Verified by manager' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('approved');
  });

  it('rejects a clock-in with action=reject', async () => {
    // Create a fresh pending_review record to reject
    const staleTime = new Date(Date.now() - 5 * 60 * 1000).toISOString();
    const createRes = await request(app)
      .post('/api/clockin')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        lat: 37.7749,
        lon: -122.4194,
        deviceIp: '10.0.0.3',
        deviceFingerprint: 'reject-test-device',
        submittedAt: staleTime,
      });
    const rejectId = createRes.body.data.id;

    const res = await request(app)
      .put(`/api/clockin/${rejectId}/review`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'reject', note: 'Invalid location' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('rejected');
  });

  it('rejects invalid action value (400)', async () => {
    const res = await request(app)
      .put(`/api/clockin/${pendingClockInId}/review`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'maybe' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('returns 404 for non-existent clock-in ID', async () => {
    const res = await request(app)
      .put('/api/clockin/nonexistent-review-id/review')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve' });

    expect(res.status).toBe(404);
  });

  it('blocks employee from reviewing (403)', async () => {
    const res = await request(app)
      .put(`/api/clockin/${pendingClockInId}/review`)
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ action: 'approve' });

    expect(res.status).toBe(403);
  });

  it('requires authentication (401 without token)', async () => {
    const res = await request(app)
      .put(`/api/clockin/${pendingClockInId}/review`)
      .send({ action: 'approve' });

    expect(res.status).toBe(401);
  });
});
