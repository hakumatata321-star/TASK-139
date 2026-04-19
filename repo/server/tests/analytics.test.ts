process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-analytics-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb } from '../src/database';

const TS = Date.now();
const VALID_PASSWORD = 'Secure#9Pass';
const SECURITY_QUESTIONS = [
  { question: "What is your mother's maiden name?", answer: 'Smith' },
  { question: 'What was the name of your first pet?', answer: 'Rover' },
  { question: 'What city were you born in?', answer: 'Boston' },
];

let adminToken = '';
let employeeToken = '';
let createdCourseId = '';

beforeAll(async () => {
  const adminLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: 'admin', password: 'Admin@12345!' });
  expect(adminLogin.status).toBe(200);
  adminToken = adminLogin.body.data.token;

  const empUsername = `emp_analytics_${TS}`;
  await request(app)
    .post('/api/auth/register')
    .send({ username: empUsername, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });
  const empLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: empUsername, password: VALID_PASSWORD });
  expect(empLogin.status).toBe(200);
  employeeToken = empLogin.body.data.token;

  // Create a course so per-course metrics endpoint has something to work with
  const courseRes = await request(app)
    .post('/api/courses')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({ title: `Analytics Course ${TS}`, category: 'compliance' });
  expect(courseRes.status).toBe(201);
  createdCourseId = courseRes.body.data.id;

  // Post a page-read event so course metrics show > 0 reads
  await request(app)
    .post('/api/analytics/event')
    .set('Authorization', `Bearer ${employeeToken}`)
    .send({
      event_name: 'course.page_read',
      properties: { course_id: createdCourseId, page: 1 },
      session_id: `sess-${TS}`,
    });
});

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/analytics/event
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/analytics/event - Track analytics event', () => {
  it('records a custom event and returns 201 with event data', async () => {
    const res = await request(app)
      .post('/api/analytics/event')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({
        event_name: 'course.opened',
        properties: { course_id: createdCourseId },
        session_id: `sess-open-${TS}`,
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBeDefined();
    expect(res.body.data.event_name).toBe('course.opened');
  });

  it('allows any authenticated user to post an event', async () => {
    const res = await request(app)
      .post('/api/analytics/event')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ event_name: 'admin.action', properties: { detail: 'test' } });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
  });

  it('fails without event_name (400)', async () => {
    const res = await request(app)
      .post('/api/analytics/event')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ properties: { course_id: createdCourseId } });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('requires authentication (401 without token)', async () => {
    const res = await request(app)
      .post('/api/analytics/event')
      .send({ event_name: 'course.opened' });

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/analytics/dashboard
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/analytics/dashboard - Dashboard metrics', () => {
  it('returns full dashboard metrics structure for admin', async () => {
    const res = await request(app)
      .get('/api/analytics/dashboard')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toMatchObject({
      period: expect.objectContaining({ from: expect.any(String), to: expect.any(String) }),
      userGrowth: expect.objectContaining({
        totalUsers: expect.any(Number),
        newUsersThisPeriod: expect.any(Number),
        activeUsersThisPeriod: expect.any(Number),
      }),
      courseMetrics: expect.objectContaining({
        totalCourses: expect.any(Number),
        activeCourses: expect.any(Number),
        totalPageReads: expect.any(Number),
      }),
      clockInVolume: expect.objectContaining({
        totalClockIns: expect.any(Number),
      }),
      topCourses: expect.any(Array),
    });
  });

  it('supports from/to date range query params', async () => {
    const res = await request(app)
      .get('/api/analytics/dashboard?from=2020-01-01&to=2099-12-31')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.data.period).toEqual({ from: '2020-01-01', to: '2099-12-31' });
    // The employee registered in beforeAll should be counted in a wide date range
    expect(res.body.data.userGrowth.totalUsers).toBeGreaterThanOrEqual(1);
  });

  it('counts course page reads accumulated from event postings', async () => {
    const res = await request(app)
      .get('/api/analytics/dashboard?from=2020-01-01&to=2099-12-31')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    // We posted at least one page read event in beforeAll
    expect(res.body.data.courseMetrics.totalPageReads).toBeGreaterThanOrEqual(1);
  });

  it('blocks employee access (403)', async () => {
    const res = await request(app)
      .get('/api/analytics/dashboard')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401 without token)', async () => {
    const res = await request(app).get('/api/analytics/dashboard');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/analytics/courses/:id/metrics
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/analytics/courses/:id/metrics - Per-course metrics', () => {
  it('returns metrics including the page_read event posted in beforeAll', async () => {
    const res = await request(app)
      .get(`/api/analytics/courses/${createdCourseId}/metrics?from=2020-01-01&to=2099-12-31`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toMatchObject({
      courseId: createdCourseId,
      title: expect.any(String),
      totalReads: expect.any(Number),
      uniqueReaders: expect.any(Number),
      completions: expect.any(Number),
      eventBreakdown: expect.any(Object),
    });
    // At least the page_read event posted in beforeAll
    expect(res.body.data.totalReads).toBeGreaterThanOrEqual(1);
  });

  it('is accessible by any authenticated user (not admin-only)', async () => {
    const res = await request(app)
      .get(`/api/analytics/courses/${createdCourseId}/metrics`)
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('returns 404 for non-existent course', async () => {
    const res = await request(app)
      .get('/api/analytics/courses/no-such-course-xyz/metrics')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app)
      .get(`/api/analytics/courses/${createdCourseId}/metrics`);

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/analytics/engagement-funnel
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/analytics/engagement-funnel - Engagement funnel', () => {
  it('returns all expected funnel stages for admin', async () => {
    const res = await request(app)
      .get('/api/analytics/engagement-funnel')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toMatchObject({
      period: expect.objectContaining({ from: expect.any(String), to: expect.any(String) }),
      stages: expect.any(Array),
    });

    const stageNames = (res.body.data.stages as Array<{ stage: string }>).map(s => s.stage);
    expect(stageNames).toContain('registered');
    expect(stageNames).toContain('logged_in');
    expect(stageNames).toContain('course_opened');
    expect(stageNames).toContain('course_page_read');
    expect(stageNames).toContain('course_completed');
  });

  it('supports from/to date range', async () => {
    const res = await request(app)
      .get('/api/analytics/engagement-funnel?from=2020-01-01&to=2099-12-31')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.data.period).toEqual({ from: '2020-01-01', to: '2099-12-31' });
  });

  it('blocks employee access (403)', async () => {
    const res = await request(app)
      .get('/api/analytics/engagement-funnel')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/analytics/engagement-funnel');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/analytics/export — CSV export
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/analytics/export - Analytics CSV export', () => {
  it('returns text/csv with Content-Disposition attachment header', async () => {
    const res = await request(app)
      .get('/api/analytics/export')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/csv/);
    expect(res.headers['content-disposition']).toMatch(/attachment/);
    expect(typeof res.text).toBe('string');
  });

  it('CSV body contains column headers', async () => {
    const res = await request(app)
      .get('/api/analytics/export')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    // Header row should include these column names
    expect(res.text).toMatch(/event_name/);
    expect(res.text).toMatch(/occurred_at/);
  });

  it('includes the events we posted earlier when using a wide date range', async () => {
    const res = await request(app)
      .get('/api/analytics/export?from=2020-01-01&to=2099-12-31')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    // At minimum the header row plus at least one data row for the event from beforeAll
    const lines = res.text.trim().split('\n');
    expect(lines.length).toBeGreaterThanOrEqual(2);
  });

  it('supports event_type filter', async () => {
    const res = await request(app)
      .get('/api/analytics/export?event_type=course.page_read')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/csv/);
  });

  it('blocks employee access (403)', async () => {
    const res = await request(app)
      .get('/api/analytics/export')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/analytics/export');
    expect(res.status).toBe(401);
  });
});
