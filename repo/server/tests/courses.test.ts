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

let adminToken = '';
let createdCourseId = '';
let createdChapterId = '';

beforeAll(async () => {
  // Use seeded admin account (admin / Admin@12345!)
  const loginRes = await request(app)
    .post('/api/auth/login')
    .send({ username: 'admin', password: 'Admin@12345!' });

  expect(loginRes.status).toBe(200);
  adminToken = loginRes.body.data.token;
});

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// Create course
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses - Create course', () => {
  it('creates a new course successfully as admin', async () => {
    const res = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: `Test Course ${TS}`,
        description: 'A test course for Jest',
        category: 'compliance',
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe(`Test Course ${TS}`);
    expect(res.body.data.id).toBeDefined();

    createdCourseId = res.body.data.id;
  });

  it('fails without auth token (401)', async () => {
    const res = await request(app)
      .post('/api/courses')
      .send({ title: 'No Auth Course' });

    expect(res.status).toBe(401);
  });

  it('fails without title (400)', async () => {
    const res = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ description: 'Missing title' });

    expect(res.status).toBe(400);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// List courses
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/courses - List courses', () => {
  it('returns a paginated list of courses', async () => {
    const res = await request(app)
      .get('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    expect(res.body.pagination).toMatchObject({
      page: 1,
      limit: 20,
    });
  });

  it('supports category filter query param', async () => {
    const res = await request(app)
      .get('/api/courses?category=compliance')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    // All returned courses should be in the compliance category
    for (const course of res.body.data) {
      expect(course.category).toBe('compliance');
    }
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Get course detail
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/courses/:id - Get course detail', () => {
  it('returns the course with chapters array', async () => {
    const res = await request(app)
      .get(`/api/courses/${createdCourseId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBe(createdCourseId);
    expect(Array.isArray(res.body.data.chapters)).toBe(true);
  });

  it('returns 404 for non-existent course', async () => {
    const res = await request(app)
      .get('/api/courses/nonexistent-id-1234')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Update course
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/courses/:id - Update course', () => {
  it('updates the course title and description', async () => {
    const res = await request(app)
      .put(`/api/courses/${createdCourseId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: `Updated Course ${TS}`,
        description: 'Updated description',
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe(`Updated Course ${TS}`);
    expect(res.body.data.description).toBe('Updated description');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Add chapter
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses/:id/chapters - Add chapter', () => {
  it('adds a chapter to the course', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/chapters`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: 'Chapter 1: Introduction',
        content: 'Welcome to the course.',
        chapter_order: 1,
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe('Chapter 1: Introduction');
    expect(res.body.data.course_id).toBe(createdCourseId);

    createdChapterId = res.body.data.id;
  });

  it('fails without title (400)', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/chapters`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ content: 'No title provided' });

    expect(res.status).toBe(400);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Publish course
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses/:id/publish - Publish course', () => {
  it('publishes the course successfully', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/publish`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toMatch(/published/i);
    expect(res.body.data.courseId).toBe(createdCourseId);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Get version history
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/courses/:id/versions - Version history', () => {
  it('returns version history (array, possibly empty if table absent)', async () => {
    const res = await request(app)
      .get(`/api/courses/${createdCourseId}/versions`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Archive course
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses/:id/archive - Archive course', () => {
  it('archives the course successfully', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/archive`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toMatch(/archived/i);
  });

  it('archived course is no longer visible to non-admins (verifies via list endpoint)', async () => {
    // Register a plain employee
    const empUsername = `emp_${TS}`;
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

    const empToken = empLogin.body.data.token;

    // Employee lists courses — the archived course should not appear
    const res = await request(app)
      .get('/api/courses')
      .set('Authorization', `Bearer ${empToken}`);

    expect(res.status).toBe(200);
    const ids = (res.body.data as Array<{ id: string }>).map(c => c.id);
    expect(ids).not.toContain(createdCourseId);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Update chapter
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/courses/:id/chapters/:chapterId - Update chapter', () => {
  it('updates chapter title and content', async () => {
    const res = await request(app)
      .put(`/api/courses/${createdCourseId}/chapters/${createdChapterId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: 'Chapter 1: Updated Introduction',
        content: 'Updated content for chapter 1.',
        chapter_order: 1,
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe('Chapter 1: Updated Introduction');
    expect(res.body.data.content).toBe('Updated content for chapter 1.');
  });

  it('returns 404 for non-existent chapter', async () => {
    const res = await request(app)
      .put(`/api/courses/${createdCourseId}/chapters/nonexistent-chapter-id`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: 'Ghost Chapter' });

    expect(res.status).toBe(404);
  });

  it('returns 401 without auth', async () => {
    const res = await request(app)
      .put(`/api/courses/${createdCourseId}/chapters/${createdChapterId}`)
      .send({ title: 'Unauthorized Update' });

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Add resource to chapter
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses/:id/chapters/:chapterId/resources - Add resource', () => {
  it('adds a resource to the chapter', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/chapters/${createdChapterId}/resources`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: 'Intro Video',
        resource_type: 'video',
        url: 'https://example.com/intro.mp4',
        resource_order: 1,
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe('Intro Video');
    expect(res.body.data.chapter_id).toBe(createdChapterId);
    expect(res.body.data.resource_type).toBe('video');
  });

  it('fails without title or resource_type (400)', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/chapters/${createdChapterId}/resources`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ url: 'https://example.com/no-title.mp4' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('returns 404 for non-existent chapter', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/chapters/nonexistent-chapter-id/resources`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: 'Ghost Resource', resource_type: 'pdf' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Course progress
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses/:id/progress - Record progress', () => {
  it('records progress (falls back to analytics_events when course_progress table is absent)', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/progress`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ percent_complete: 50 });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    // Either the table-based path or fallback analytics path
    const hasData = res.body.data !== undefined || typeof res.body.message === 'string';
    expect(hasData).toBe(true);
  });

  it('records 100% completion', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/progress`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ percent_complete: 100 });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('fails with percent_complete above 100 (400)', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/progress`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ percent_complete: 150 });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('fails with percent_complete below 0 (400)', async () => {
    const res = await request(app)
      .post(`/api/courses/${createdCourseId}/progress`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ percent_complete: -1 });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('returns 404 for non-existent course', async () => {
    const res = await request(app)
      .post('/api/courses/no-such-course-progress/progress')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ percent_complete: 25 });

    expect(res.status).toBe(404);
  });
});

describe('GET /api/courses/:id/progress - Get progress', () => {
  it('returns progress data for the course (200)', async () => {
    const res = await request(app)
      .get(`/api/courses/${createdCourseId}/progress`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('returns 404 for non-existent course', async () => {
    const res = await request(app)
      .get('/api/courses/no-such-course-xyz/progress')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Course status field: new courses should have status='draft'
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/courses - Course creation sets status=draft', () => {
  it('newly created course has status="draft"', async () => {
    const res = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: `Draft Status Course ${TS}`, category: 'test' });

    expect(res.status).toBe(201);
    expect(res.body.data.status).toBe('draft');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Course object-level authorization
// ─────────────────────────────────────────────────────────────────────────────

describe('Course object-level authorization', () => {
  let editorToken = '';
  let editor2Token = '';
  let editorCourseId = '';

  beforeAll(async () => {
    // Create editor user 1 and get token
    const editorUser = `editor1_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({ username: editorUser, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });

    // Promote to editor via admin - find user in user list
    const usersRes = await request(app)
      .get('/api/users')
      .set('Authorization', `Bearer ${adminToken}`);
    const editorRecord = (usersRes.body.data as Array<{ id: string; username: string }>).find(u => u.username === editorUser);
    if (editorRecord) {
      await request(app)
        .put(`/api/users/${editorRecord.id}/role`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ role: 'editor' });
    }

    const loginRes1 = await request(app)
      .post('/api/auth/login')
      .send({ username: editorUser, password: VALID_PASSWORD });
    editorToken = loginRes1.body.data.token;

    // Create editor user 2 and get token
    const editor2User = `editor2_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({ username: editor2User, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });

    const users2Res = await request(app)
      .get('/api/users')
      .set('Authorization', `Bearer ${adminToken}`);
    const editor2Record = (users2Res.body.data as Array<{ id: string; username: string }>).find(u => u.username === editor2User);
    if (editor2Record) {
      await request(app)
        .put(`/api/users/${editor2Record.id}/role`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({ role: 'editor' });
    }

    const loginRes2 = await request(app)
      .post('/api/auth/login')
      .send({ username: editor2User, password: VALID_PASSWORD });
    editor2Token = loginRes2.body.data.token;

    // Editor1 creates a course
    const courseRes = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${editorToken}`)
      .send({ title: `Editor1 Course ${TS}`, category: 'test' });
    editorCourseId = courseRes.body.data.id;
  });

  it('returns 403 when non-author editor tries to edit a course', async () => {
    const res = await request(app)
      .put(`/api/courses/${editorCourseId}`)
      .set('Authorization', `Bearer ${editor2Token}`)
      .send({ title: 'Hijacked Title' });

    expect(res.status).toBe(403);
  });

  it('returns 403 when non-author editor tries to add a chapter', async () => {
    const res = await request(app)
      .post(`/api/courses/${editorCourseId}/chapters`)
      .set('Authorization', `Bearer ${editor2Token}`)
      .send({ title: 'Unauthorized Chapter' });

    expect(res.status).toBe(403);
  });

  it('returns 403 when non-author editor tries to publish a course', async () => {
    const res = await request(app)
      .post(`/api/courses/${editorCourseId}/publish`)
      .set('Authorization', `Bearer ${editor2Token}`);

    expect(res.status).toBe(403);
  });

  it('allows the author to edit their own course', async () => {
    const res = await request(app)
      .put(`/api/courses/${editorCourseId}`)
      .set('Authorization', `Bearer ${editorToken}`)
      .send({ title: `Editor1 Course Updated ${TS}` });

    expect(res.status).toBe(200);
    expect(res.body.data.title).toBe(`Editor1 Course Updated ${TS}`);
  });

  it('allows admin to edit any course regardless of authorship', async () => {
    const res = await request(app)
      .put(`/api/courses/${editorCourseId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: `Admin Overrides ${TS}` });

    expect(res.status).toBe(200);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Course read visibility (object-level authorization for GET /:id)
// ─────────────────────────────────────────────────────────────────────────────

describe('Course read-visibility object-level authorization', () => {
  let empReadToken = '';
  let adminVisibilityCourseId = '';

  beforeAll(async () => {
    // Create a plain employee for visibility tests
    const empUser = `emp_vis_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({ username: empUser, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });
    const empLogin = await request(app)
      .post('/api/auth/login')
      .send({ username: empUser, password: VALID_PASSWORD });
    empReadToken = empLogin.body.data.token;
  });

  it('employee cannot GET a draft course via detail endpoint (returns 404)', async () => {
    // Admin creates a draft course (default status is draft)
    const createRes = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: `Visibility Draft ${TS}`, category: 'test' });
    adminVisibilityCourseId = createRes.body.data.id;

    const res = await request(app)
      .get(`/api/courses/${adminVisibilityCourseId}`)
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(404);
  });

  it('admin can GET the same draft course (200)', async () => {
    const res = await request(app)
      .get(`/api/courses/${adminVisibilityCourseId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.data.id).toBe(adminVisibilityCourseId);
  });

  it('employee cannot GET a versions list for a draft course (returns 404)', async () => {
    const res = await request(app)
      .get(`/api/courses/${adminVisibilityCourseId}/versions`)
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(404);
  });

  it('employee cannot GET an archived course via detail endpoint (returns 404)', async () => {
    // Publish then archive a course so we have an archived one
    const createRes = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: `Visibility Archive ${TS}`, category: 'test' });
    const archiveCourseId = createRes.body.data.id;

    await request(app)
      .post(`/api/courses/${archiveCourseId}/publish`)
      .set('Authorization', `Bearer ${adminToken}`);

    await request(app)
      .post(`/api/courses/${archiveCourseId}/archive`)
      .set('Authorization', `Bearer ${adminToken}`);

    const res = await request(app)
      .get(`/api/courses/${archiveCourseId}`)
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(404);
  });

  it('employee can GET a published course with no role restriction (200)', async () => {
    const createRes = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ title: `Visibility Published ${TS}`, category: 'test' });
    const pubCourseId = createRes.body.data.id;

    await request(app)
      .post(`/api/courses/${pubCourseId}/publish`)
      .set('Authorization', `Bearer ${adminToken}`);

    const res = await request(app)
      .get(`/api/courses/${pubCourseId}`)
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(200);
    expect(res.body.data.id).toBe(pubCourseId);
  });

  it('employee cannot GET a published course targeting a different role (returns 404)', async () => {
    const createRes = await request(app)
      .post('/api/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: `Visibility RoleScoped ${TS}`,
        category: 'test',
        target_roles: ['manager'],
      });
    const scopedCourseId = createRes.body.data.id;

    await request(app)
      .post(`/api/courses/${scopedCourseId}/publish`)
      .set('Authorization', `Bearer ${adminToken}`);

    const res = await request(app)
      .get(`/api/courses/${scopedCourseId}`)
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(404);
  });

  it('employee cannot see draft/archived courses in the list endpoint', async () => {
    // The draft course created above should not appear in employee list
    const res = await request(app)
      .get('/api/courses')
      .set('Authorization', `Bearer ${empReadToken}`);

    expect(res.status).toBe(200);
    const ids = (res.body.data as Array<{ id: string }>).map(c => c.id);
    expect(ids).not.toContain(adminVisibilityCourseId);
  });
});
